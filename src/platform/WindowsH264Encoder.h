#pragma once

#include <QByteArray>
#include <QString>

#include <atomic>
#include <functional>
#include <thread>

namespace landrop {

/// Low-latency zero-B-frame Annex-B H.264 encoder for Windows remote desktop host.
/// Auto-probes GPU hardware encoders (NVENC -> QSV -> AMF -> MediaFoundation -> ultrafast libx264).
class WindowsH264Encoder
{
public:
    using FrameCallback = std::function<void(const QByteArray &annexB, bool isKeyFrame)>;

    WindowsH264Encoder() = default;
    ~WindowsH264Encoder();

    WindowsH264Encoder(const WindowsH264Encoder &) = delete;
    WindowsH264Encoder &operator=(const WindowsH264Encoder &) = delete;

    static bool isAvailable();
    bool start(int width, int height, int fps, int bitrateKbps, FrameCallback callback);
    bool pushBgraFrame(const uchar *bgraData, int strideBytes, int width, int height);
    void stop();

    bool isRunning() const { return m_running.load(); }
    int emittedFrameCount() const { return m_emittedFrames.load(); }
    QString activeEncoderName() const { return m_encoderName; }
    int width() const { return m_width; }
    int height() const { return m_height; }

private:
    static QStringList buildCodecArgs(const QString &enc, int fps, int maxRateKbps);
    static QString detectBestEncoder(const QString &ffmpegExe);
    void readerLoop();
    void processAnnexBBuffer(QByteArray &buf, QByteArray &spsPps);

    std::atomic_bool m_running{false};
    std::atomic_int m_emittedFrames{0};
    int m_width = 0;
    int m_height = 0;
    QString m_encoderName;
    FrameCallback m_callback;

    void *m_processHandle = nullptr;
    void *m_stdinWrite = nullptr;
    void *m_stdoutRead = nullptr;
    std::thread m_readerThread;
};

} // namespace landrop
