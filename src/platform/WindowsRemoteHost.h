#pragma once

#include <QByteArray>
#include <QObject>
#include <QRect>
#include <QSize>
#include <QString>

#include <atomic>

class QThread;

namespace landrop {

/// High-FPS DXGI streamer for Windows controlled host.
/// Uses hardware H.264 (NVENC/QSV/AMF/MF) when negotiated with peer, falling back to dirty-rect JPEG.
class WindowsRemoteHost : public QObject
{
    Q_OBJECT

public:
    explicit WindowsRemoteHost(QObject *parent = nullptr);
    ~WindowsRemoteHost() override;

    bool start(int targetFps = 60, int maxWidth = 1280,
               bool peerSupportsPng = false, bool peerSupportsH264 = false);
    void stop();
    void updateQuality(int targetFps, int maxWidth);
    void requestKeyFrame();
    /// Called on the GUI thread after each emitted frame is written (or dropped) to the socket.
    void notifyFrameDispatched(bool congested);

    bool isRunning() const { return m_running.load(); }
    QRect screenPhysicalRect() const { return m_screenRect; }
    QSize streamResolution() const { return m_streamSize; }
    QString activeCodecName() const { return m_activeCodec; }

signals:
    void frameEncoded(const QByteArray &packet);

private:
    void captureLoop();

    QThread *m_worker = nullptr;
    std::atomic_bool m_running{false};
    std::atomic_bool m_forceKeyFrame{true};
    std::atomic_bool m_peerSupportsPng{false};
    std::atomic_bool m_useH264{false};
    std::atomic_bool m_congested{false};
    std::atomic_int m_inFlightFrames{0};
    std::atomic_int m_targetFps{60};
    std::atomic_int m_maxWidth{1280};
    QRect m_screenRect;
    QSize m_streamSize;
    QString m_activeCodec = QStringLiteral("JPEG");
};

} // namespace landrop
