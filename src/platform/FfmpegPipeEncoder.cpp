#include "platform/FfmpegPipeEncoder.h"

#include <QCoreApplication>
#include <QDir>
#include <QDirIterator>
#include <QFileInfo>
#include <QStandardPaths>

#ifdef LANDROP_HAS_MULTIMEDIA
#include <QMediaDevices>
#endif

namespace landrop {

FfmpegPipeEncoder::FfmpegPipeEncoder(QObject *parent)
    : QObject(parent)
{
}

FfmpegPipeEncoder::~FfmpegPipeEncoder()
{
    cleanupResources();
}

QString FfmpegPipeEncoder::findFfmpegExecutable()
{
    const QString inPath = QStandardPaths::findExecutable(QStringLiteral("ffmpeg"));
    if (!inPath.isEmpty()) return inPath;

    const QString bundled = QDir(QCoreApplication::applicationDirPath()).filePath(QStringLiteral("ffmpeg.exe"));
    if (QFileInfo::exists(bundled)) return bundled;

#ifdef Q_OS_WIN
    const QString localApp = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation);
    const QString wingetRoot = QDir(localApp).filePath(QStringLiteral("Microsoft/WinGet/Packages"));
    if (QDir(wingetRoot).exists()) {
        QDirIterator it(wingetRoot, {QStringLiteral("ffmpeg.exe")}, QDir::Files, QDirIterator::Subdirectories);
        if (it.hasNext()) return it.next();
    }
#endif
    return {};
}

bool FfmpegPipeEncoder::start(const QString &outputMp4Path,
                              int width,
                              int height,
                              int fps,
                              bool withMic,
                              bool micMuted,
                              const QString &pixelFormat)
{
    if (m_running) return false;
    m_ffmpegPath = findFfmpegExecutable();
    if (m_ffmpegPath.isEmpty()) return false;

    cleanupResources();

    m_outputMp4Path = outputMp4Path;
    m_width = width;
    m_height = height;
    m_fps = qMax(1, fps);
    m_pushedFrames = 0;
    m_paused = false;
    m_micMuted = micMuted;
    m_discard = false;

    const QFileInfo outInfo(outputMp4Path);
    const QString baseDir = outInfo.absolutePath();
    const QString stem = outInfo.completeBaseName();

    bool audioActive = false;
#ifdef LANDROP_HAS_MULTIMEDIA
    if (withMic) {
        const QAudioDevice mic = QMediaDevices::defaultAudioInput();
        if (!mic.isNull()) {
            m_audioFormat.setSampleRate(48000);
            m_audioFormat.setChannelCount(1);
            m_audioFormat.setSampleFormat(QAudioFormat::Int16);
            if (!mic.isFormatSupported(m_audioFormat)) {
                m_audioFormat = mic.preferredFormat();
                m_audioFormat.setSampleFormat(QAudioFormat::Int16);
            }
            m_pcmTempPath = QDir(baseDir).filePath(stem + QStringLiteral("_audio.pcm"));
            m_pcmFile.setFileName(m_pcmTempPath);
            if (m_pcmFile.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
                m_pcmBytesWritten = 0;
                m_audioSource = new QAudioSource(mic, m_audioFormat, this);
                m_audioDevice = m_audioSource->start();
                if (m_audioDevice) {
                    connect(m_audioDevice, &QIODevice::readyRead, this, &FfmpegPipeEncoder::drainAudioInput);
                    audioActive = true;
                } else {
                    m_pcmFile.close();
                    QFile::remove(m_pcmTempPath);
                    m_pcmTempPath.clear();
                    m_audioSource->deleteLater();
                    m_audioSource = nullptr;
                }
            }
        }
    }
#else
    Q_UNUSED(withMic)
#endif

    m_videoOnlyPath = audioActive
        ? QDir(baseDir).filePath(stem + QStringLiteral("_vid.mp4"))
        : outputMp4Path;

    m_videoProc = new QProcess(this);
    m_videoProc->setProcessChannelMode(QProcess::MergedChannels);

    const bool use444 = (pixelFormat == QLatin1String("yuv444p"));
    QStringList args{
        QStringLiteral("-y"),
        QStringLiteral("-f"), QStringLiteral("rawvideo"),
        QStringLiteral("-pixel_format"), QStringLiteral("bgra"),
        QStringLiteral("-video_size"), QStringLiteral("%1x%2").arg(m_width).arg(m_height),
        QStringLiteral("-framerate"), QString::number(m_fps),
        QStringLiteral("-i"), QStringLiteral("pipe:0"),
        QStringLiteral("-c:v"), QStringLiteral("libx264"),
        QStringLiteral("-pix_fmt"), use444 ? QStringLiteral("yuv444p") : QStringLiteral("yuv420p"),
    };
    if (!use444) {
        args << QStringLiteral("-profile:v") << QStringLiteral("high")
             << QStringLiteral("-level:v") << QStringLiteral("4.1");
    }
    args << QStringLiteral("-crf") << QStringLiteral("15")
         << QStringLiteral("-preset") << QStringLiteral("ultrafast")
         << QStringLiteral("-tune") << QStringLiteral("zerolatency")
         << QStringLiteral("-movflags") << QStringLiteral("+faststart")
         << m_videoOnlyPath;

    connect(m_videoProc, &QProcess::finished, this, [this](int exitCode, QProcess::ExitStatus status) {
        const QString logTail = m_videoProc ? QString::fromUtf8(m_videoProc->readAll()).right(400) : QString();
        if (m_videoProc) {
            m_videoProc->deleteLater();
            m_videoProc = nullptr;
        }

        if (m_discard) {
            cleanupResources();
            emit finished(false, QString(), QString());
            return;
        }

        if (status != QProcess::NormalExit || exitCode != 0 || !QFileInfo::exists(m_videoOnlyPath)) {
            cleanupResources();
            emit finished(false, QString(), logTail.isEmpty() ? QStringLiteral("FFmpeg 视频编码失败") : logTail);
            return;
        }

        finalizeWithMuxOrEmit();
    });

    m_videoProc->start(m_ffmpegPath, args);
    if (!m_videoProc->waitForStarted(3000)) {
        cleanupResources();
        return false;
    }

    m_running = true;
    return true;
}

void FfmpegPipeEncoder::pushVideoFrame(const QImage &bgraFrame, qint64 activeElapsedMs)
{
    if (!m_running || m_paused || !m_videoProc || m_videoProc->state() != QProcess::Running) return;
    if (bgraFrame.width() != m_width || bgraFrame.height() != m_height) return;

    const qint64 targetFrames = qMax<qint64>(1, (activeElapsedMs * m_fps) / 1000LL + 1);
    const qint64 framesToWrite = qBound(qint64(1), targetFrames - m_pushedFrames, static_cast<qint64>(m_fps * 2));

    // Ensure tightly packed BGRA rows without padding bytes.
    const int expectedStride = m_width * 4;
    QByteArray packed;
    const char *rawPtr = nullptr;
    if (bgraFrame.bytesPerLine() == expectedStride) {
        rawPtr = reinterpret_cast<const char *>(bgraFrame.constBits());
    } else {
        packed.resize(expectedStride * m_height);
        for (int row = 0; row < m_height; ++row) {
            std::memcpy(packed.data() + row * expectedStride, bgraFrame.constScanLine(row), expectedStride);
        }
        rawPtr = packed.constData();
    }

    const qint64 frameBytes = static_cast<qint64>(expectedStride) * m_height;
    for (qint64 i = 0; i < framesToWrite; ++i) {
        while (m_videoProc->bytesToWrite() > frameBytes * 8) {
            if (!m_videoProc->waitForBytesWritten(30)) break;
        }
        m_videoProc->write(rawPtr, frameBytes);
        ++m_pushedFrames;
    }
}

void FfmpegPipeEncoder::setPaused(bool paused)
{
    m_paused = paused;
}

void FfmpegPipeEncoder::setMicMuted(bool muted)
{
    m_micMuted = muted;
}

void FfmpegPipeEncoder::stopAsync(bool discard)
{
    m_discard = discard;
    m_running = false;

#ifdef LANDROP_HAS_MULTIMEDIA
    if (m_audioSource) {
        drainAudioInput();
        m_audioSource->stop();
        m_audioSource->deleteLater();
        m_audioSource = nullptr;
        m_audioDevice = nullptr;
    }
    if (m_pcmFile.isOpen()) {
        m_pcmFile.close();
    }
#endif

    if (m_videoProc) {
        m_videoProc->closeWriteChannel();
    } else {
        cleanupResources();
        emit finished(false, QString(), QString());
    }
}

void FfmpegPipeEncoder::drainAudioInput()
{
#ifdef LANDROP_HAS_MULTIMEDIA
    if (!m_audioDevice || !m_pcmFile.isOpen()) return;
    QByteArray data = m_audioDevice->readAll();
    if (data.isEmpty() || m_paused) return;
    if (m_micMuted) {
        data.fill(0);
    }
    m_pcmFile.write(data);
    m_pcmBytesWritten += data.size();
#endif
}

void FfmpegPipeEncoder::finalizeWithMuxOrEmit()
{
#ifdef LANDROP_HAS_MULTIMEDIA
    if (!m_pcmTempPath.isEmpty() && QFileInfo::exists(m_pcmTempPath) && m_pcmBytesWritten > 0) {
        m_muxProc = new QProcess(this);
        m_muxProc->setProcessChannelMode(QProcess::MergedChannels);
        const QStringList muxArgs{
            QStringLiteral("-y"),
            QStringLiteral("-i"), m_videoOnlyPath,
            QStringLiteral("-f"), QStringLiteral("s16le"),
            QStringLiteral("-ar"), QString::number(m_audioFormat.sampleRate()),
            QStringLiteral("-ac"), QString::number(m_audioFormat.channelCount()),
            QStringLiteral("-i"), m_pcmTempPath,
            QStringLiteral("-c:v"), QStringLiteral("copy"),
            QStringLiteral("-c:a"), QStringLiteral("aac"),
            QStringLiteral("-b:a"), QStringLiteral("128k"),
            QStringLiteral("-shortest"),
            QStringLiteral("-movflags"), QStringLiteral("+faststart"),
            m_outputMp4Path
        };
        connect(m_muxProc, &QProcess::finished, this, [this](int exitCode, QProcess::ExitStatus status) {
            if (m_muxProc) {
                m_muxProc->deleteLater();
                m_muxProc = nullptr;
            }
            QFile::remove(m_videoOnlyPath);
            QFile::remove(m_pcmTempPath);
            m_videoOnlyPath.clear();
            m_pcmTempPath.clear();

            if (status == QProcess::NormalExit && exitCode == 0 && QFileInfo::exists(m_outputMp4Path)) {
                emit finished(true, m_outputMp4Path, QString());
            } else {
                emit finished(false, QString(), QStringLiteral("音视频合成失败"));
            }
        });
        m_muxProc->start(m_ffmpegPath, muxArgs);
        return;
    }
#endif
    const QString out = m_outputMp4Path;
    cleanupResources();
    emit finished(true, out, QString());
}

void FfmpegPipeEncoder::cleanupResources()
{
    m_running = false;
#ifdef LANDROP_HAS_MULTIMEDIA
    if (m_audioSource) {
        m_audioSource->stop();
        m_audioSource->deleteLater();
        m_audioSource = nullptr;
        m_audioDevice = nullptr;
    }
    if (m_pcmFile.isOpen()) m_pcmFile.close();
    if (!m_pcmTempPath.isEmpty()) {
        QFile::remove(m_pcmTempPath);
        m_pcmTempPath.clear();
    }
#endif
    if (m_videoProc) {
        if (m_videoProc->state() != QProcess::NotRunning) m_videoProc->kill();
        m_videoProc->deleteLater();
        m_videoProc = nullptr;
    }
    if (m_muxProc) {
        if (m_muxProc->state() != QProcess::NotRunning) m_muxProc->kill();
        m_muxProc->deleteLater();
        m_muxProc = nullptr;
    }
    if (!m_videoOnlyPath.isEmpty() && m_videoOnlyPath != m_outputMp4Path) {
        QFile::remove(m_videoOnlyPath);
    }
    m_videoOnlyPath.clear();
}

} // namespace landrop
