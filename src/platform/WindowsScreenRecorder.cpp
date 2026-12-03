#include "platform/WindowsScreenRecorder.h"
#include "platform/DxgiScreenGrabber.h"
#include "platform/FfmpegPipeEncoder.h"
#include "platform/ScreenRecordUtils.h"
#include "platform/WindowsScreenCapture.h"

#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QImage>
#include <QSettings>
#include <QUuid>

#ifdef LANDROP_HAS_MULTIMEDIA
#include <QMediaDevices>
#endif

namespace landrop {

WindowsScreenRecorder::WindowsScreenRecorder(QObject *parent)
    : QObject(parent)
{
    QSettings settings;
    const int savedFps = settings.value(QStringLiteral("recording/fps"), 30).toInt();
    m_fps = (savedFps == 24 || savedFps == 60) ? savedFps : 30;
    const QString savedPreset = settings.value(QStringLiteral("recording/resolutionPreset"), QStringLiteral("native")).toString();
    m_resolutionPreset = (savedPreset == QLatin1String("1080p") || savedPreset == QLatin1String("720p"))
        ? savedPreset : QStringLiteral("native");
    const QString savedColor = settings.value(QStringLiteral("recording/colorFormat"), QStringLiteral("yuv420p")).toString();
    m_colorFormat = (savedColor == QLatin1String("yuv444p")) ? QStringLiteral("yuv444p") : QStringLiteral("yuv420p");
    m_micEnabled = settings.value(QStringLiteral("recording/micEnabled"), false).toBool();

    m_frameTimer.setTimerType(Qt::PreciseTimer);
    connect(&m_frameTimer, &QTimer::timeout, this, &WindowsScreenRecorder::captureAndPushFrame);
    m_clockTimer.setInterval(250);
    connect(&m_clockTimer, &QTimer::timeout, this, &WindowsScreenRecorder::updateElapsedClock);
}

WindowsScreenRecorder::~WindowsScreenRecorder() { cleanupSession(); }

bool WindowsScreenRecorder::isSupported()
{
#if defined(Q_OS_WIN) && defined(LANDROP_HAS_MULTIMEDIA)
    return true;
#else
    return false;
#endif
}

bool WindowsScreenRecorder::hasMicrophone()
{
#ifdef LANDROP_HAS_MULTIMEDIA
    return !QMediaDevices::defaultAudioInput().isNull();
#else
    return false;
#endif
}

QString WindowsScreenRecorder::elapsedText() const { return record_utils::formatDurationMs(m_elapsedMs); }

QString WindowsScreenRecorder::defaultSaveDir() const { return record_utils::defaultRecordingSaveDir(); }

void WindowsScreenRecorder::setMicEnabled(bool enabled)
{
    if (m_micEnabled == enabled) return;
    m_micEnabled = enabled;
    QSettings().setValue(QStringLiteral("recording/micEnabled"), m_micEnabled);
    if (m_pipeEncoder) m_pipeEncoder->setMicMuted(!m_micEnabled);
#ifdef LANDROP_HAS_MULTIMEDIA
    if (m_audioInput) m_audioInput->setMuted(!m_micEnabled);
#endif
    emit micEnabledChanged();
}

void WindowsScreenRecorder::setFps(int fps)
{
    const int normalized = (fps >= 60) ? 60 : ((fps >= 30) ? 30 : 24);
    if (m_fps == normalized) return;
    m_fps = normalized;
    QSettings().setValue(QStringLiteral("recording/fps"), m_fps);
    emit fpsChanged();
}

void WindowsScreenRecorder::setResolutionPreset(const QString &preset)
{
    const QString normalized = (preset == QLatin1String("1080p") || preset == QLatin1String("720p"))
        ? preset : QStringLiteral("native");
    if (m_resolutionPreset == normalized) return;
    m_resolutionPreset = normalized;
    QSettings().setValue(QStringLiteral("recording/resolutionPreset"), m_resolutionPreset);
    emit resolutionPresetChanged();
}

void WindowsScreenRecorder::setColorFormat(const QString &format)
{
    const QString normalized = (format == QLatin1String("yuv444p")) ? QStringLiteral("yuv444p") : QStringLiteral("yuv420p");
    if (m_colorFormat == normalized) return;
    m_colorFormat = normalized;
    QSettings().setValue(QStringLiteral("recording/colorFormat"), m_colorFormat);
    emit colorFormatChanged();
}

void WindowsScreenRecorder::setDefaultSaveDir(const QString &dir)
{
    const QString trimmed = dir.trimmed();
    if (trimmed.isEmpty() || trimmed == defaultSaveDir()) return;
    QSettings().setValue(QStringLiteral("recording/saveDir"), trimmed);
    emit defaultSaveDirChanged();
}

bool WindowsScreenRecorder::startRegionRecording(int screenX, int screenY,
                                                 qreal x, qreal y, qreal width, qreal height,
                                                 qreal dpr)
{
#if defined(Q_OS_WIN) && defined(LANDROP_HAS_MULTIMEDIA)
    if (m_recording || width < 16.0 || height < 16.0) return false;
    cleanupSession();

    m_screenX = screenX;
    m_screenY = screenY;
    m_dpr = dpr > 0.0 ? dpr : 1.0;
    m_captureLogicalRect = QRect(static_cast<int>(std::round(x)), static_cast<int>(std::round(y)),
                                 static_cast<int>(std::round(width)), static_cast<int>(std::round(height)));

    const QSize targetPx = record_utils::computeTargetPixelSize(width, height, m_dpr, m_resolutionPreset);
    m_pixelWidth = targetPx.width();
    m_pixelHeight = targetPx.height();

    m_tempFilePath = QDir(record_utils::recordingTempDir()).filePath(
        QStringLiteral("rec_%1_%2.mp4")
            .arg(QDateTime::currentDateTime().toString(QStringLiteral("yyyyMMdd_HHmmss")),
                 QUuid::createUuid().toString(QUuid::Id128).left(6)));

    m_discardOnStop = false;
    m_accumulatedMs = 0;
    m_elapsedMs = 0;
    m_lastFramePtsUs = -1;

    // Prefer DXGI Desktop Duplication (zero cursor flicker); fall back to QScreen::grabWindow if unavailable.
    m_dxgiGrabber = new DxgiScreenGrabber();
    if (!m_dxgiGrabber->initForScreen(m_screenX + 1, m_screenY + 1)) {
        delete m_dxgiGrabber;
        m_dxgiGrabber = nullptr;
    }

    // Prefer FFmpeg YUV 4:4:4 pipe for sharp ClearType text; fall back to Qt Multimedia if unavailable.
    m_usingPipeEncoder = startPipeEncoder();
    if (!m_usingPipeEncoder && !startQtRecorder()) {
        cleanupSession();
        return false;
    }

    qInfo().noquote() << QStringLiteral("[ScreenRecord] started backend=%1 grabber=%2 size=%3x%4 fps=%5 micAttached=%6")
        .arg(m_usingPipeEncoder ? (QStringLiteral("ffmpeg_") + m_colorFormat) : QStringLiteral("qt_mediarecorder"))
        .arg(m_dxgiGrabber ? QStringLiteral("dxgi") : QStringLiteral("qscreen"))
        .arg(m_pixelWidth).arg(m_pixelHeight).arg(m_fps).arg(m_micAttached);

    m_recording = true;
    m_paused = false;
    m_segmentTimer.start();
    m_frameTimer.start(qMax(15, 1000 / m_fps));
    m_clockTimer.start();
    captureAndPushFrame();

    emit elapsedChanged();
    emit stateChanged();
    return true;
#else
    Q_UNUSED(screenX) Q_UNUSED(screenY) Q_UNUSED(x) Q_UNUSED(y)
    Q_UNUSED(width) Q_UNUSED(height) Q_UNUSED(dpr)
    emit recordingError(QStringLiteral("当前平台不支持录屏功能"));
    return false;
#endif
}

bool WindowsScreenRecorder::startPipeEncoder()
{
    if (FfmpegPipeEncoder::findFfmpegExecutable().isEmpty()) return false;

    m_pipeEncoder = new FfmpegPipeEncoder(this);
    m_micAttached = m_micEnabled && hasMicrophone();
    connect(m_pipeEncoder, &FfmpegPipeEncoder::finished, this,
            [this](bool ok, const QString &outPath, const QString &err) {
        finishRecording(m_discardOnStop, outPath, ok ? QString() : err);
    });
    if (m_pipeEncoder->start(m_tempFilePath, m_pixelWidth, m_pixelHeight, m_fps,
                             m_micAttached, !m_micEnabled, m_colorFormat)) {
        return true;
    }
    m_pipeEncoder->deleteLater();
    m_pipeEncoder = nullptr;
    m_micAttached = false;
    return false;
}

bool WindowsScreenRecorder::startQtRecorder()
{
#ifdef LANDROP_HAS_MULTIMEDIA
    record_utils::setupQtMediaRecorder(this, m_pixelWidth, m_pixelHeight, m_fps, m_micEnabled,
                                       m_tempFilePath, m_session, m_videoInput, m_audioInput,
                                       m_recorder, m_micAttached);
    connect(m_recorder, &QMediaRecorder::recorderStateChanged, this, [this](QMediaRecorder::RecorderState st) {
        if (st == QMediaRecorder::StoppedState) finishRecording(m_discardOnStop, m_tempFilePath);
    });
    connect(m_recorder, &QMediaRecorder::errorOccurred, this, [this](QMediaRecorder::Error, const QString &errStr) {
        finishRecording(false, m_tempFilePath, errStr.isEmpty() ? QStringLiteral("录屏编码出错") : errStr);
    });
    m_recorder->record();
    return true;
#else
    return false;
#endif
}

void WindowsScreenRecorder::finishRecording(bool shouldDiscard, const QString &tempPath, const QString &errorMsg)
{
    m_recording = false;
    m_paused = false;
    m_discardOnStop = false;
    m_frameTimer.stop();
    m_clockTimer.stop();
    emit stateChanged();

    if (shouldDiscard) {
        if (!tempPath.isEmpty()) QFile::remove(tempPath);
        return;
    }
    if (!errorMsg.isEmpty()) {
        emit recordingError(errorMsg);
        return;
    }
    const QFileInfo fi(tempPath);
    if (!fi.exists() || fi.size() <= 0) {
        emit recordingError(QStringLiteral("录屏文件生成失败"));
        return;
    }
    const QString suggested = QStringLiteral("LanDrop_录屏_%1.mp4")
        .arg(QDateTime::currentDateTime().toString(QStringLiteral("yyyyMMdd_HHmmss")));
    emit recordingCompleted(tempPath, suggested, defaultSaveDir(),
                            record_utils::formatDurationMs(m_elapsedMs),
                            record_utils::formatFileSize(fi.size()),
                            m_pixelWidth, m_pixelHeight);
}

void WindowsScreenRecorder::pauseRecording()
{
    if (!m_recording || m_paused) return;
    m_frameTimer.stop();
    m_clockTimer.stop();
    m_accumulatedMs += m_segmentTimer.elapsed();
    m_elapsedMs = m_accumulatedMs;
    m_paused = true;
    if (m_usingPipeEncoder && m_pipeEncoder) m_pipeEncoder->setPaused(true);
#ifdef LANDROP_HAS_MULTIMEDIA
    else if (m_recorder) m_recorder->pause();
#endif
    emit elapsedChanged();
    emit stateChanged();
}

void WindowsScreenRecorder::resumeRecording()
{
    if (!m_recording || !m_paused) return;
    m_paused = false;
    if (m_usingPipeEncoder && m_pipeEncoder) m_pipeEncoder->setPaused(false);
#ifdef LANDROP_HAS_MULTIMEDIA
    else if (m_recorder) m_recorder->record();
#endif
    m_segmentTimer.restart();
    m_frameTimer.start(qMax(15, 1000 / m_fps));
    m_clockTimer.start();
    captureAndPushFrame();
    emit stateChanged();
}

void WindowsScreenRecorder::stopRecording()
{
    if (!m_recording) return;
    m_frameTimer.stop();
    m_clockTimer.stop();
    if (!m_paused) {
        m_accumulatedMs += m_segmentTimer.elapsed();
        m_elapsedMs = m_accumulatedMs;
    }
    m_discardOnStop = false;
    if (m_usingPipeEncoder && m_pipeEncoder) m_pipeEncoder->stopAsync(false);
#ifdef LANDROP_HAS_MULTIMEDIA
    else if (m_recorder) m_recorder->stop();
#endif
    emit elapsedChanged();
}

void WindowsScreenRecorder::discardRecording()
{
    if (!m_recording) {
        if (!m_tempFilePath.isEmpty()) QFile::remove(m_tempFilePath);
        return;
    }
    m_frameTimer.stop();
    m_clockTimer.stop();
    m_discardOnStop = true;
    if (m_usingPipeEncoder && m_pipeEncoder) m_pipeEncoder->stopAsync(true);
#ifdef LANDROP_HAS_MULTIMEDIA
    else if (m_recorder) m_recorder->stop();
#endif
}

QString WindowsScreenRecorder::saveRecording(const QString &tempPath, const QString &targetDir, const QString &fileName)
{
    const QString destDir = targetDir.trimmed().isEmpty() ? defaultSaveDir() : targetDir.trimmed();
    const QString destPath = record_utils::moveRecordingToDest(tempPath, destDir, fileName);
    if (destPath.isEmpty()) return {};
    QSettings().setValue(QStringLiteral("recording/saveDir"), destDir);
    emit defaultSaveDirChanged();
    return destPath;
}

void WindowsScreenRecorder::discardTempFile(const QString &tempPath)
{
    if (!tempPath.isEmpty() && QFileInfo::exists(tempPath)) QFile::remove(tempPath);
}

QString WindowsScreenRecorder::localPathFromUrl(const QUrl &url)
{
    return url.isLocalFile() ? QDir::toNativeSeparators(url.toLocalFile()) : url.toString();
}

QVariantList WindowsScreenRecorder::listVisibleWindows(int screenX, int screenY, int screenW, int screenH, qreal dpr)
{
    return WindowsScreenCapture::listVisibleWindows(screenX, screenY, screenW, screenH, dpr);
}

void WindowsScreenRecorder::captureAndPushFrame()
{
#if defined(Q_OS_WIN) && defined(LANDROP_HAS_MULTIMEDIA)
    if (!m_recording || m_paused) return;

    const QImage img = record_utils::grabPreparedFrame(
        m_screenX, m_screenY, m_captureLogicalRect, m_dpr, m_pixelWidth, m_pixelHeight, m_dxgiGrabber);
    if (img.isNull()) return;

    const qint64 elapsedActiveMs = m_accumulatedMs + m_segmentTimer.elapsed();
    if (m_usingPipeEncoder && m_pipeEncoder) {
        m_pipeEncoder->pushVideoFrame(img, elapsedActiveMs);
    } else {
        record_utils::pushQtVideoFrame(m_videoInput, img, elapsedActiveMs, m_fps, m_lastFramePtsUs);
    }
#endif
}

void WindowsScreenRecorder::updateElapsedClock()
{
    if (!m_recording || m_paused) return;
    m_elapsedMs = m_accumulatedMs + m_segmentTimer.elapsed();
    emit elapsedChanged();
}

void WindowsScreenRecorder::cleanupSession()
{
    m_frameTimer.stop();
    m_clockTimer.stop();
    m_usingPipeEncoder = false;
    if (m_dxgiGrabber) { delete m_dxgiGrabber; m_dxgiGrabber = nullptr; }
    if (m_pipeEncoder) { m_pipeEncoder->deleteLater(); m_pipeEncoder = nullptr; }
#ifdef LANDROP_HAS_MULTIMEDIA
    if (m_recorder) { m_recorder->deleteLater(); m_recorder = nullptr; }
    if (m_videoInput) { m_videoInput->deleteLater(); m_videoInput = nullptr; }
    if (m_audioInput) { m_audioInput->deleteLater(); m_audioInput = nullptr; }
    if (m_session) { m_session->deleteLater(); m_session = nullptr; }
#endif
}

} // namespace landrop
