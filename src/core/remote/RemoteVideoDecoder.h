#pragma once

#include <QByteArray>
#include <QImage>
#include <QMutex>
#include <QObject>
#include <QThread>
#include <QVideoFrame>
#include <QWaitCondition>

#include <deque>

namespace landrop {

/// Background JPEG decoder and dirty-rect compositor for LAN remote desktop viewing.
/// Keeps all JPEG decoding and canvas blitting off the GUI thread for smooth 60 FPS playback.
class RemoteVideoDecoder : public QObject
{
    Q_OBJECT

public:
    explicit RemoteVideoDecoder(QObject *parent = nullptr);
    ~RemoteVideoDecoder() override;

    void start();
    void stop();
    void resetCanvas();
    void enqueuePacket(const QByteArray &payload);

signals:
    void frameReady(const QVideoFrame &frame, int width, int height, int payloadBytes);

private:
    void workerLoop();

    QThread *m_thread = nullptr;
    QMutex m_mutex;
    QWaitCondition m_cond;
    std::deque<QByteArray> m_queue;
    bool m_running = false;
    bool m_resetPending = false;
};

} // namespace landrop
