#pragma once

#include <QImage>
#include <QRect>
#include <QString>

class QObject;
#ifdef LANDROP_HAS_MULTIMEDIA
class QAudioInput;
class QMediaCaptureSession;
class QMediaRecorder;
class QVideoFrameInput;
#endif

namespace landrop {
class DxgiScreenGrabber;
}

namespace landrop::record_utils {

QString recordingTempDir();
QString defaultRecordingSaveDir();
QString formatDurationMs(qint64 ms);
QString formatFileSize(qint64 bytes);
void drawCursorOverlay(QImage &frame, const QRect &logicalRect, int screenX, int screenY, qreal dpr);
QString ensureUniqueFilePath(const QString &dirPath, const QString &fileName);
QString moveRecordingToDest(const QString &tempPath, const QString &destDir, const QString &fileName);
QSize computeTargetPixelSize(qreal width, qreal height, qreal dpr, const QString &preset);
QImage grabPreparedFrame(int screenX, int screenY, const QRect &logicalRect,
                         qreal dpr, int targetW, int targetH,
                         landrop::DxgiScreenGrabber *dxgiGrabber = nullptr);

#ifdef LANDROP_HAS_MULTIMEDIA
bool pushQtVideoFrame(QVideoFrameInput *videoInput, const QImage &img,
                      qint64 activeElapsedMs, int fps, qint64 &lastFramePtsUs);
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
                          bool &micAttachedOut);
#endif

} // namespace landrop::record_utils
