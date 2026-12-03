#pragma once

#include <QByteArray>
#include <QImage>
#include <QObject>
#include <QProcess>
#include <QString>

#ifdef LANDROP_HAS_MULTIMEDIA
#include <QAudioDevice>
#include <QAudioFormat>
#include <QAudioSource>
#include <QFile>
#include <QIODevice>
#endif

namespace landrop {

/// Pipes BGRA frames into ffmpeg.exe (libx264 yuv444p) for razor-sharp desktop text,
/// with optional QAudioSource PCM capture muxed cleanly on stop.
class FfmpegPipeEncoder : public QObject
{
    Q_OBJECT

public:
    explicit FfmpegPipeEncoder(QObject *parent = nullptr);
    ~FfmpegPipeEncoder() override;

    static QString findFfmpegExecutable();

    bool start(const QString &outputMp4Path,
               int width,
               int height,
               int fps,
               bool withMic,
               bool micMuted,
               const QString &pixelFormat = QStringLiteral("yuv420p"));
    void pushVideoFrame(const QImage &bgraFrame, qint64 activeElapsedMs);
    void setPaused(bool paused);
    void setMicMuted(bool muted);
    void stopAsync(bool discard);
    bool isRunning() const { return m_running; }

signals:
    void finished(bool ok, const QString &outputPath, const QString &error);

private:
    void drainAudioInput();
    void finalizeWithMuxOrEmit();
    void cleanupResources();

    QString m_ffmpegPath;
    QString m_outputMp4Path;
    QString m_videoOnlyPath;
    QString m_pcmTempPath;
    int m_width = 0;
    int m_height = 0;
    int m_fps = 30;
    qint64 m_pushedFrames = 0;
    bool m_running = false;
    bool m_paused = false;
    bool m_micMuted = false;
    bool m_discard = false;

    QProcess *m_videoProc = nullptr;
    QProcess *m_muxProc = nullptr;

#ifdef LANDROP_HAS_MULTIMEDIA
    QAudioSource *m_audioSource = nullptr;
    QIODevice *m_audioDevice = nullptr;
    QFile m_pcmFile;
    QAudioFormat m_audioFormat;
    qint64 m_pcmBytesWritten = 0;
#endif
};

} // namespace landrop
