#include "platform/ScreenRecordUtils.h"
#include "platform/DxgiScreenGrabber.h"

#include <QCursor>
#include <QDateTime>
#include <QDir>
#include <QFileInfo>
#include <QGuiApplication>
#include <QPainter>
#include <QPainterPath>
#include <QPixmap>
#include <QScreen>
#include <QSettings>
#include <QStandardPaths>
#include <QUrl>
#include <QUuid>
#include <cmath>

#ifdef LANDROP_HAS_MULTIMEDIA
#include <QAudioDevice>
#include <QAudioInput>
#include <QMediaCaptureSession>
#include <QMediaDevices>
#include <QMediaFormat>
#include <QMediaRecorder>
#include <QVideoFrame>
#include <QVideoFrameFormat>
#include <QVideoFrameInput>
#endif

namespace landrop::record_utils {

QString recordingTempDir()
{
    QString base = QStandardPaths::writableLocation(QStandardPaths::CacheLocation);
    if (base.isEmpty()) base = QDir::tempPath();
    QDir dir(QDir(base).filePath(QStringLiteral("recording_tmp")));
    if (!dir.exists()) dir.mkpath(QStringLiteral("."));
    return dir.absolutePath();
}

QString defaultRecordingSaveDir()
{
    const QString saved = QSettings().value(QStringLiteral("recording/saveDir")).toString().trimmed();
    if (!saved.isEmpty()) return saved;
    QString movies = QStandardPaths::writableLocation(QStandardPaths::MoviesLocation);
    if (movies.isEmpty()) movies = QStandardPaths::writableLocation(QStandardPaths::DownloadLocation);
    if (movies.isEmpty()) movies = QDir::homePath();
    return QDir(movies).filePath(QStringLiteral("LanDrop"));
}

QString formatDurationMs(qint64 ms)
{
    const qint64 totalSec = qMax<qint64>(0, ms / 1000);
    return QStringLiteral("%1:%2")
        .arg(totalSec / 60, 2, 10, QLatin1Char('0'))
        .arg(totalSec % 60, 2, 10, QLatin1Char('0'));
}

QString formatFileSize(qint64 bytes)
{
    if (bytes < 1024) return QStringLiteral("%1 B").arg(bytes);
    if (bytes < 1024 * 1024) return QStringLiteral("%1 KB").arg(bytes / 1024.0, 0, 'f', 1);
    return QStringLiteral("%1 MB").arg(bytes / (1024.0 * 1024.0), 0, 'f', 2);
}

void drawCursorOverlay(QImage &frame, const QRect &logicalRect, int screenX, int screenY, qreal dpr)
{
    const QPoint globalPos = QCursor::pos();
    const int relX = globalPos.x() - screenX - logicalRect.x();
    const int relY = globalPos.y() - screenY - logicalRect.y();
    if (relX < 0 || relY < 0 || relX >= logicalRect.width() || relY >= logicalRect.height()) return;

    const qreal cx = relX * dpr;
    const qreal cy = relY * dpr;
    const qreal s = qMax(1.0, dpr);
    QPainterPath arrow;
    arrow.moveTo(cx, cy);
    arrow.lineTo(cx, cy + 16.0 * s);
    arrow.lineTo(cx + 4.5 * s, cy + 12.0 * s);
    arrow.lineTo(cx + 8.0 * s, cy + 19.0 * s);
    arrow.lineTo(cx + 10.5 * s, cy + 17.8 * s);
    arrow.lineTo(cx + 7.2 * s, cy + 11.0 * s);
    arrow.lineTo(cx + 12.2 * s, cy + 11.0 * s);
    arrow.closeSubpath();

    QPainter p(&frame);
    p.setRenderHint(QPainter::Antialiasing, true);
    p.setPen(QPen(Qt::white, 1.4 * s, Qt::SolidLine, Qt::RoundCap, Qt::RoundJoin));
    p.setBrush(QColor(24, 32, 50));
    p.drawPath(arrow);
}

QString ensureUniqueFilePath(const QString &dirPath, const QString &fileName)
{
    QString clean = fileName.trimmed();
    if (clean.isEmpty()) {
        clean = QStringLiteral("LanDrop_录屏_%1.mp4")
            .arg(QDateTime::currentDateTime().toString(QStringLiteral("yyyyMMdd_HHmmss")));
    }
    if (!clean.endsWith(QLatin1String(".mp4"), Qt::CaseInsensitive)) clean += QStringLiteral(".mp4");

    QDir dir(dirPath);
    if (!dir.exists()) dir.mkpath(QStringLiteral("."));
    QString candidate = dir.filePath(clean);
    if (!QFileInfo::exists(candidate)) return candidate;

    const QString base = QFileInfo(clean).completeBaseName();
    for (int i = 1; i < 1000; ++i) {
        candidate = dir.filePath(QStringLiteral("%1 (%2).mp4").arg(base).arg(i));
        if (!QFileInfo::exists(candidate)) return candidate;
    }
    return dir.filePath(QStringLiteral("%1_%2.mp4").arg(base, QUuid::createUuid().toString(QUuid::Id128).left(6)));
}

QString moveRecordingToDest(const QString &tempPath, const QString &destDir, const QString &fileName)
{
    if (tempPath.isEmpty() || !QFileInfo::exists(tempPath)) return {};
    const QString destPath = ensureUniqueFilePath(destDir, fileName);
    bool ok = QFile::rename(tempPath, destPath);
    if (!ok) {
        ok = QFile::copy(tempPath, destPath);
        if (ok) QFile::remove(tempPath);
    }
    return ok ? destPath : QString();
}

QSize computeTargetPixelSize(qreal width, qreal height, qreal dpr, const QString &preset)
{
    int targetW = qMax(16, static_cast<int>(std::round(width * dpr)));
    int targetH = qMax(16, static_cast<int>(std::round(height * dpr)));
    const int maxW = (preset == QLatin1String("720p")) ? 1280
                   : ((preset == QLatin1String("1080p")) ? 1920 : 0);
    const int maxH = (preset == QLatin1String("720p")) ? 720
                   : ((preset == QLatin1String("1080p")) ? 1080 : 0);
    if (maxW > 0 && (targetW > maxW || targetH > maxH)) {
        const qreal scale = qMin(static_cast<qreal>(maxW) / targetW, static_cast<qreal>(maxH) / targetH);
        targetW = qMax(16, static_cast<int>(std::floor(targetW * scale)));
        targetH = qMax(16, static_cast<int>(std::floor(targetH * scale)));
    }
    return QSize(qMax(16, targetW & ~1), qMax(16, targetH & ~1));
}

QImage grabPreparedFrame(int screenX, int screenY, const QRect &logicalRect,
                         qreal dpr, int targetW, int targetH,
                         landrop::DxgiScreenGrabber *dxgiGrabber)
{
    QImage img;
    if (dxgiGrabber) {
        const QRect physRect(
            static_cast<int>(std::round(logicalRect.x() * dpr)),
            static_cast<int>(std::round(logicalRect.y() * dpr)),
            static_cast<int>(std::round(logicalRect.width() * dpr)),
            static_cast<int>(std::round(logicalRect.height() * dpr)));
        dxgiGrabber->grabPhysicalRect(physRect, img);
    }

    if (img.isNull()) {
        QScreen *screen = QGuiApplication::screenAt(QPoint(screenX + 1, screenY + 1));
        if (!screen) screen = QGuiApplication::primaryScreen();
        if (!screen) return {};

        const QPixmap shot = screen->grabWindow(0, logicalRect.x(), logicalRect.y(),
                                                logicalRect.width(), logicalRect.height());
        if (shot.isNull()) return {};

        img = shot.toImage();
        if (img.format() != QImage::Format_ARGB32 && img.format() != QImage::Format_RGB32) {
            img = img.convertToFormat(QImage::Format_ARGB32);
        }
    }

    drawCursorOverlay(img, logicalRect, screenX, screenY, dpr);
    if (img.width() != targetW || img.height() != targetH) {
        img = img.scaled(targetW, targetH, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
    }
    return img;
}

#ifdef LANDROP_HAS_MULTIMEDIA
bool pushQtVideoFrame(QVideoFrameInput *videoInput, const QImage &img,
                      qint64 activeElapsedMs, int fps, qint64 &lastFramePtsUs)
{
    if (!videoInput) return false;
    const qint64 nowUs = activeElapsedMs * 1000LL;
    const qint64 startUs = (lastFramePtsUs < 0) ? 0 : qMax(lastFramePtsUs + 1000LL, nowUs);
    QVideoFrame frame(img);
    frame.setStartTime(startUs);
    frame.setEndTime(startUs + 1000000LL / qMax(1, fps));
    if (!videoInput->sendVideoFrame(frame)) return false;
    lastFramePtsUs = startUs;
    return true;
}

void setupQtMediaRecorder(QObject *parent,
                          int pixelWidth,
                          int pixelHeight,
                          int fps,
                          bool micEnabled,
                          const QString &outputPath,
                          QMediaCaptureSession *&sessionOut,
                          QVideoFrameInput *&videoInputOut,
                          QAudioInput *&audioInputOut,
                          QMediaRecorder *&recorderOut,
                          bool &micAttachedOut)
{
    sessionOut = new QMediaCaptureSession(parent);
    QVideoFrameFormat vfFormat(QSize(pixelWidth, pixelHeight),
                               QVideoFrameFormat::pixelFormatFromImageFormat(QImage::Format_ARGB32));
    vfFormat.setStreamFrameRate(fps);
    videoInputOut = new QVideoFrameInput(vfFormat, parent);
    sessionOut->setVideoFrameInput(videoInputOut);

    micAttachedOut = false;
    if (micEnabled) {
        const QAudioDevice defaultMic = QMediaDevices::defaultAudioInput();
        if (!defaultMic.isNull()) {
            audioInputOut = new QAudioInput(defaultMic, parent);
            audioInputOut->setMuted(false);
            sessionOut->setAudioInput(audioInputOut);
            micAttachedOut = true;
        }
    }

    recorderOut = new QMediaRecorder(parent);
    QMediaFormat mediaFmt(QMediaFormat::MPEG4);
    mediaFmt.setVideoCodec(QMediaFormat::VideoCodec::H264);
    if (micAttachedOut) mediaFmt.setAudioCodec(QMediaFormat::AudioCodec::AAC);
    recorderOut->setMediaFormat(mediaFmt);
    recorderOut->setVideoResolution(QSize(pixelWidth, pixelHeight));
    recorderOut->setVideoFrameRate(fps);
    const qint64 pixels = static_cast<qint64>(pixelWidth) * pixelHeight;
    const int bitrate = (pixels > 1920LL * 1080LL) ? 28000000 : ((pixels > 1280LL * 720LL) ? 16000000 : 8000000);
    recorderOut->setEncodingMode(QMediaRecorder::AverageBitRateEncoding);
    recorderOut->setVideoBitRate(bitrate);
    if (micAttachedOut) recorderOut->setAudioBitRate(128000);
    recorderOut->setQuality(QMediaRecorder::VeryHighQuality);
    recorderOut->setOutputLocation(QUrl::fromLocalFile(outputPath));
    sessionOut->setRecorder(recorderOut);
}
#endif

} // namespace landrop::record_utils
