#pragma once

#include "core/Protocol.h"

#include <QElapsedTimer>
#include <QImage>
#include <QObject>
#include <QPointer>
#include <QString>
#include <QTimer>
#include <QVariantList>
#include <QVideoSink>

namespace landrop {

class TransferManager;
class WindowsRemoteHost;
class RemoteVideoDecoder;

/// Coordinates LAN remote desktop hosting (Windows) and viewing/control (Windows & Android).
class RemoteDesktopController : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool hosting READ isHosting NOTIFY stateChanged)
    Q_PROPERTY(bool viewing READ isViewing NOTIFY stateChanged)
    Q_PROPERTY(bool requesting READ isRequesting NOTIFY stateChanged)
    Q_PROPERTY(QString remotePeerId READ remotePeerId NOTIFY stateChanged)
    Q_PROPERTY(QString remotePeerName READ remotePeerName NOTIFY stateChanged)
    Q_PROPERTY(int remoteWidth READ remoteWidth NOTIFY stateChanged)
    Q_PROPERTY(int remoteHeight READ remoteHeight NOTIFY stateChanged)
    Q_PROPERTY(int fps READ fps NOTIFY statsChanged)
    Q_PROPERTY(int kbps READ kbps NOTIFY statsChanged)
    Q_PROPERTY(QString codecName READ codecName NOTIFY stateChanged)
    Q_PROPERTY(QString qualityPreset READ qualityPreset WRITE setQualityPreset NOTIFY qualityChanged)
    Q_PROPERTY(QVideoSink *videoSink READ videoSink WRITE setVideoSink NOTIFY videoSinkChanged)

public:
    explicit RemoteDesktopController(TransferManager *transferManager, QObject *parent = nullptr);
    ~RemoteDesktopController() override;

    bool isHosting() const { return m_hosting; }
    bool isViewing() const { return m_viewing; }
    bool isRequesting() const { return m_requesting; }
    QString remotePeerId() const { return m_remotePeerId; }
    QString remotePeerName() const { return m_remotePeerName; }
    int remoteWidth() const { return m_remoteWidth; }
    int remoteHeight() const { return m_remoteHeight; }
    int fps() const { return m_fps; }
    int kbps() const { return m_kbps; }
    QString codecName() const { return m_codecName; }
    QString qualityPreset() const { return m_qualityPreset; }
    QVideoSink *videoSink() const { return m_videoSink; }

    void setQualityPreset(const QString &preset);
    void setVideoSink(QVideoSink *sink);

    Q_INVOKABLE void requestControl(const QString &peerId, const QString &peerName);
    Q_INVOKABLE void stopControl();
    Q_INVOKABLE void acceptIncomingControl();
    Q_INVOKABLE void rejectIncomingControl();
    Q_INVOKABLE void stopHosting();

    Q_INVOKABLE void sendMouseMove(double nx, double ny);
    Q_INVOKABLE void sendMouseButton(bool down, int button, double nx, double ny);
    Q_INVOKABLE void sendMouseWheel(int delta, double nx, double ny);
    Q_INVOKABLE void sendKey(bool down, int qtKey, const QString &text = {});
    Q_INVOKABLE void sendKeyCombo(const QVariantList &qtKeys);
    Q_INVOKABLE void sendText(const QString &text);
    Q_INVOKABLE bool sendClipboardText();

signals:
    void stateChanged();
    void statsChanged();
    void qualityChanged();
    void videoSinkChanged();
    void incomingControlRequest(const QString &peerId, const QString &peerName);
    void sessionEnded(const QString &reason);
    void remoteError(const QString &message);

private slots:
    void onRemotePacketReceived(const QString &peerId, landrop::MsgType type, const QByteArray &payload);
    void onPeerStatusUpdated(const QString &peerId, int connectionState, int unreadCount);
    void onHostFrameEncoded(const QByteArray &packet);
    void onDecodedFrameReady(const QVideoFrame &frame, int width, int height, int payloadBytes);

private:
    void handleControlReq(const QString &peerId, const QByteArray &payload);
    void handleControlAck(const QString &peerId, const QByteArray &payload);
    void handleVideoFrame(const QString &peerId, const QByteArray &payload);
    void handleInputEvent(const QString &peerId, const QByteArray &payload);
    void sendControlReqJson(const QString &peerId, const QString &action);
    void sendControlAckJson(const QString &peerId, bool accepted, const QString &reason);
    int targetMaxWidth() const;

    TransferManager *m_tm = nullptr;
    WindowsRemoteHost *m_host = nullptr;
    RemoteVideoDecoder *m_decoder = nullptr;
    QPointer<QVideoSink> m_videoSink;

    bool m_hosting = false;
    bool m_viewing = false;
    bool m_requesting = false;
    QString m_remotePeerId;
    QString m_remotePeerName;
    QString m_pendingHostPeerId;
    QString m_pendingHostPeerName;
    int m_pendingReqFps = 60;
    int m_pendingReqMaxWidth = 1280;
    bool m_pendingReqSupportsPng = false;
    bool m_pendingReqSupportsH264 = false;

    int m_remoteWidth = 0;
    int m_remoteHeight = 0;
    QString m_codecName;
    QString m_qualityPreset = QStringLiteral("1080p");

    QTimer m_requestTimeoutTimer;
    QElapsedTimer m_statTimer;
    int m_statFrames = 0;
    qint64 m_statBytes = 0;
    int m_fps = 0;
    int m_kbps = 0;
};

} // namespace landrop
