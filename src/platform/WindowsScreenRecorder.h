#pragma once

#include <QElapsedTimer>
#include <QObject>
#include <QRect>
#include <QString>
#include <QTimer>
#include <QUrl>
#include <QVariantList>

#ifdef LANDROP_HAS_MULTIMEDIA
#include <QAudioInput>
#include <QMediaCaptureSession>
#include <QMediaRecorder>
#include <QVideoFrameInput>
#endif

namespace landrop {

class DxgiScreenGrabber;
class FfmpegPipeEncoder;

/// Windows region/fullscreen screen recorder using FFmpeg YUV 4:4:4 pipe (with Qt Multimedia fallback).
class WindowsScreenRecorder : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool supported READ isSupported CONSTANT)
    Q_PROPERTY(bool recording READ isRecording NOTIFY stateChanged)
    Q_PROPERTY(bool paused READ isPaused NOTIFY stateChanged)
    Q_PROPERTY(bool micEnabled READ isMicEnabled WRITE setMicEnabled NOTIFY micEnabledChanged)
    Q_PROPERTY(bool micAttached READ isMicAttached NOTIFY stateChanged)
    Q_PROPERTY(bool hasMicrophone READ hasMicrophone CONSTANT)
    Q_PROPERTY(int fps READ fps WRITE setFps NOTIFY fpsChanged)
    Q_PROPERTY(QString resolutionPreset READ resolutionPreset WRITE setResolutionPreset NOTIFY resolutionPresetChanged)
    Q_PROPERTY(QString colorFormat READ colorFormat WRITE setColorFormat NOTIFY colorFormatChanged)
    Q_PROPERTY(qint64 elapsedMs READ elapsedMs NOTIFY elapsedChanged)
    Q_PROPERTY(QString elapsedText READ elapsedText NOTIFY elapsedChanged)
    Q_PROPERTY(QString defaultSaveDir READ defaultSaveDir WRITE setDefaultSaveDir NOTIFY defaultSaveDirChanged)

public:
    explicit WindowsScreenRecorder(QObject *parent = nullptr);
    ~WindowsScreenRecorder() override;

    static bool isSupported();
    bool isRecording() const { return m_recording; }
    bool isPaused() const { return m_paused; }
    bool isMicEnabled() const { return m_micEnabled; }
    bool isMicAttached() const { return m_micAttached; }
    static bool hasMicrophone();
    int fps() const { return m_fps; }
    QString resolutionPreset() const { return m_resolutionPreset; }
    QString colorFormat() const { return m_colorFormat; }
    qint64 elapsedMs() const { return m_elapsedMs; }
    QString elapsedText() const;
    QString defaultSaveDir() const;

    Q_INVOKABLE void setMicEnabled(bool enabled);
    Q_INVOKABLE void setFps(int fps);
    Q_INVOKABLE void setResolutionPreset(const QString &preset);
    Q_INVOKABLE void setColorFormat(const QString &format);
    Q_INVOKABLE void setDefaultSaveDir(const QString &dir);
    Q_INVOKABLE bool startRegionRecording(int screenX, int screenY,
                                          qreal x, qreal y, qreal width, qreal height,
                                          qreal dpr);
    Q_INVOKABLE void pauseRecording();
    Q_INVOKABLE void resumeRecording();
    Q_INVOKABLE void stopRecording();
    Q_INVOKABLE void discardRecording();

    Q_INVOKABLE QString saveRecording(const QString &tempPath,
                                      const QString &targetDir,
                                      const QString &fileName);
    Q_INVOKABLE void discardTempFile(const QString &tempPath);
    Q_INVOKABLE static QString localPathFromUrl(const QUrl &url);
    Q_INVOKABLE static QVariantList listVisibleWindows(int screenX, int screenY,
                                                       int screenW, int screenH, qreal dpr);

signals:
    void stateChanged();
    void micEnabledChanged();
    void fpsChanged();
    void resolutionPresetChanged();
    void colorFormatChanged();
    void elapsedChanged();
    void defaultSaveDirChanged();
    void recordingCompleted(const QString &tempPath,
                            const QString &suggestedName,
                            const QString &saveDir,
                            const QString &durationText,
                            const QString &fileSizeText,
                            int pixelWidth,
                            int pixelHeight);
    void recordingError(const QString &message);

private:
    bool startPipeEncoder();
    bool startQtRecorder();
    void finishRecording(bool shouldDiscard, const QString &tempPath, const QString &errorMsg = {});
    void captureAndPushFrame();
    void updateElapsedClock();
    void cleanupSession();

    bool m_recording = false;
    bool m_paused = false;
    bool m_micEnabled = false;
    bool m_micAttached = false;
    bool m_discardOnStop = false;
    bool m_usingPipeEncoder = false;
    int m_fps = 30;
    QString m_resolutionPreset = QStringLiteral("native");
    QString m_colorFormat = QStringLiteral("yuv420p");

    QRect m_captureLogicalRect;
    int m_screenX = 0;
    int m_screenY = 0;
    int m_pixelWidth = 0;
    int m_pixelHeight = 0;
    qreal m_dpr = 1.0;

    QString m_tempFilePath;
    qint64 m_accumulatedMs = 0;
    qint64 m_elapsedMs = 0;
    qint64 m_lastFramePtsUs = -1;
    QElapsedTimer m_segmentTimer;
    QTimer m_frameTimer;
    QTimer m_clockTimer;

    DxgiScreenGrabber *m_dxgiGrabber = nullptr;
    FfmpegPipeEncoder *m_pipeEncoder = nullptr;

#ifdef LANDROP_HAS_MULTIMEDIA
    QMediaCaptureSession *m_session = nullptr;
    QVideoFrameInput *m_videoInput = nullptr;
    QAudioInput *m_audioInput = nullptr;
    QMediaRecorder *m_recorder = nullptr;
#endif
};

} // namespace landrop
