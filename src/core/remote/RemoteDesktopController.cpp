#include "core/remote/RemoteDesktopController.h"
#include "core/remote/RemoteProtocol.h"
#include "core/remote/RemoteVideoDecoder.h"
#include "core/session/TransferManager.h"
#include "platform/AndroidH264Decoder.h"
#include "platform/AndroidHelper.h"
#include "platform/WindowsH264Decoder.h"
#include "platform/WindowsInputInjector.h"
#include "platform/WindowsRemoteHost.h"

#include <QClipboard>
#include <QDebug>
#include <QGuiApplication>
#include <QJsonDocument>
#include <QJsonObject>
#include <QVideoFrame>
#include <QVideoSink>

namespace landrop {

RemoteDesktopController::RemoteDesktopController(TransferManager *transferManager, QObject *parent)
    : QObject(parent)
    , m_tm(transferManager)
    , m_host(new WindowsRemoteHost(this))
    , m_decoder(new RemoteVideoDecoder(this))
{
    m_qualityPreset = AndroidHelper::isAndroid() ? QStringLiteral("1080p") : QStringLiteral("native");
    m_statTimer.start();
    m_requestTimeoutTimer.setSingleShot(true);
    m_requestTimeoutTimer.setInterval(30000);
    connect(&m_requestTimeoutTimer, &QTimer::timeout, this, [this]() {
        if (m_requesting) {
            stopControl();
            emit remoteError(QStringLiteral("远程控制请求超时，对方未响应"));
        }
    });
    if (m_tm) {
        connect(m_tm, &TransferManager::remotePacketReceived,
                this, &RemoteDesktopController::onRemotePacketReceived);
        connect(m_tm, &TransferManager::peerStatusUpdated,
                this, &RemoteDesktopController::onPeerStatusUpdated);
    }
    connect(m_host, &WindowsRemoteHost::frameEncoded,
            this, &RemoteDesktopController::onHostFrameEncoded, Qt::QueuedConnection);
    connect(m_decoder, &RemoteVideoDecoder::frameReady,
            this, &RemoteDesktopController::onDecodedFrameReady, Qt::QueuedConnection);
}

RemoteDesktopController::~RemoteDesktopController()
{
    stopHosting();
    stopControl();
}

int RemoteDesktopController::targetMaxWidth() const
{
    if (m_qualityPreset == QLatin1String("native")) return 2560;
    if (m_qualityPreset == QLatin1String("1080p")) return 1920;
    return 1280;
}

void RemoteDesktopController::setQualityPreset(const QString &preset)
{
    QString norm = QStringLiteral("1080p");
    if (preset == QLatin1String("native")) norm = QStringLiteral("native");
    else if (preset == QLatin1String("720p")) norm = QStringLiteral("720p");
    if (norm == m_qualityPreset) return;
    m_qualityPreset = norm;
    emit qualityChanged();
    if (m_viewing && !m_remotePeerId.isEmpty()) {
        sendControlReqJson(m_remotePeerId, QStringLiteral("quality"));
    }
}

void RemoteDesktopController::setVideoSink(QVideoSink *sink)
{
    if (m_videoSink == sink) return;
    m_videoSink = sink;
    emit videoSinkChanged();
}

void RemoteDesktopController::requestControl(const QString &peerId, const QString &peerName)
{
    if (peerId.isEmpty() || !m_tm) return;
    if (m_viewing || m_requesting) stopControl();

    m_remotePeerId = peerId;
    m_remotePeerName = peerName.isEmpty() ? peerId : peerName;
    m_requesting = true;
    m_viewing = false;
    m_codecName.clear();
    m_decoder->resetCanvas();
    m_fps = 0;
    m_kbps = 0;
    m_requestTimeoutTimer.start();
    emit stateChanged();
    emit statsChanged();

    sendControlReqJson(peerId, QStringLiteral("start"));
}

void RemoteDesktopController::stopControl()
{
    m_requestTimeoutTimer.stop();
    qInfo() << "[RemoteCtrl] stopControl viewing=" << m_viewing << "requesting=" << m_requesting << "peer=" << m_remotePeerId;
    const bool wasActive = m_viewing || m_requesting;
    const QString pid = m_remotePeerId;
    m_viewing = false;
    m_requesting = false;
    m_remotePeerId.clear();
    m_remotePeerName.clear();
    m_codecName.clear();
    m_remoteWidth = 0;
    m_remoteHeight = 0;
    m_decoder->stop();
    m_fps = 0;
    m_kbps = 0;
    if (wasActive && !pid.isEmpty() && m_tm) {
        sendControlReqJson(pid, QStringLiteral("stop"));
    }
    if (wasActive) {
        emit stateChanged();
        emit statsChanged();
    }
}

void RemoteDesktopController::acceptIncomingControl()
{
    if (m_pendingHostPeerId.isEmpty()) return;
    if (m_hosting) stopHosting();

    m_remotePeerId = m_pendingHostPeerId;
    m_remotePeerName = m_pendingHostPeerName;
    m_pendingHostPeerId.clear();
    m_pendingHostPeerName.clear();

    if (!m_host->start(m_pendingReqFps, m_pendingReqMaxWidth, m_pendingReqSupportsPng, m_pendingReqSupportsH264)) {
        sendControlAckJson(m_remotePeerId, false, QStringLiteral("启动屏幕采集失败"));
        m_remotePeerId.clear();
        m_remotePeerName.clear();
        return;
    }
    m_hosting = true;
    m_codecName = m_host->activeCodecName();
    m_remoteWidth = m_host->streamResolution().width();
    m_remoteHeight = m_host->streamResolution().height();
    sendControlAckJson(m_remotePeerId, true, {});
    emit stateChanged();
}

void RemoteDesktopController::rejectIncomingControl()
{
    if (m_pendingHostPeerId.isEmpty()) return;
    sendControlAckJson(m_pendingHostPeerId, false, QStringLiteral("对方拒绝了远程控制请求"));
    m_pendingHostPeerId.clear();
    m_pendingHostPeerName.clear();
}

void RemoteDesktopController::stopHosting()
{
    qInfo() << "[RemoteCtrl] stopHosting hosting=" << m_hosting << "peer=" << m_remotePeerId;
    const bool wasHosting = m_hosting;
    const QString pid = m_remotePeerId;
    m_host->stop();
    m_hosting = false;
    if (wasHosting && !m_viewing) {
        m_remotePeerId.clear();
        m_remotePeerName.clear();
        if (!pid.isEmpty() && m_tm) {
            sendControlReqJson(pid, QStringLiteral("stop"));
        }
        emit stateChanged();
    }
}

void RemoteDesktopController::onHostFrameEncoded(const QByteArray &packet)
{
    if (!m_hosting || m_remotePeerId.isEmpty() || !m_tm) {
        m_host->notifyFrameDispatched(false);
        return;
    }
    const uchar flags = packet.isEmpty() ? 0 : static_cast<uchar>(packet.at(0));
    const bool isKey = (flags & 0x01) != 0;
    const bool isH264 = (flags & 0x10) != 0;
    // Never drop H.264 frames arbitrarily (breaks P-frame references); backpressure throttles capture instead.
    const bool ok = m_tm->sendRemotePacket(m_remotePeerId, MsgType::RemoteVideoFrame, packet, !isKey && !isH264);
    m_host->notifyFrameDispatched(!ok);
}

void RemoteDesktopController::onRemotePacketReceived(const QString &peerId, MsgType type, const QByteArray &payload)
{
    switch (type) {
    case MsgType::RemoteControlReq: handleControlReq(peerId, payload); break;
    case MsgType::RemoteControlAck: handleControlAck(peerId, payload); break;
    case MsgType::RemoteVideoFrame: handleVideoFrame(peerId, payload); break;
    case MsgType::RemoteInputEvent: handleInputEvent(peerId, payload); break;
    default: break;
    }
}

void RemoteDesktopController::onPeerStatusUpdated(const QString &peerId, int connectionState, int)
{
    if (connectionState == static_cast<int>(SessionState::Connected)) return;
    if (peerId == m_remotePeerId && (m_hosting || m_viewing || m_requesting)) {
        if (m_hosting) stopHosting();
        if (m_viewing || m_requesting) {
            stopControl();
            emit sessionEnded(QStringLiteral("设备连接已断开"));
        }
    }
}

void RemoteDesktopController::handleControlReq(const QString &peerId, const QByteArray &payload)
{
    const QJsonObject obj = QJsonDocument::fromJson(payload).object();
    const QString action = obj.value(QStringLiteral("action")).toString();

    if (action == QLatin1String("stop")) {
        if (m_hosting && peerId == m_remotePeerId) {
            m_host->stop();
            m_hosting = false;
            m_remotePeerId.clear();
            m_remotePeerName.clear();
            emit stateChanged();
            emit sessionEnded(QStringLiteral("对方已结束远程控制"));
        } else if ((m_viewing || m_requesting) && peerId == m_remotePeerId) {
            m_viewing = false;
            m_requesting = false;
            m_remotePeerId.clear();
            m_remotePeerName.clear();
            m_decoder->stop();
            emit stateChanged();
            emit sessionEnded(QStringLiteral("被控端已停止屏幕共享"));
        }
        return;
    }

    if (action == QLatin1String("quality")) {
        if (m_hosting && peerId == m_remotePeerId) {
            m_host->updateQuality(obj.value(QStringLiteral("fps")).toInt(60),
                                  obj.value(QStringLiteral("maxWidth")).toInt(1920));
        }
        return;
    }

    if (action == QLatin1String("start")) {
        if (!AndroidHelper::isWindows()) {
            sendControlAckJson(peerId, false, QStringLiteral("仅支持控制 Windows 电脑"));
            return;
        }
        if (m_hosting) {
            sendControlAckJson(peerId, false, QStringLiteral("当前正在被其他设备远程控制"));
            return;
        }
        PeerSession *s = m_tm ? m_tm->sessionForPeer(peerId) : nullptr;
        m_pendingHostPeerId = peerId;
        m_pendingHostPeerName = s ? s->peerName() : peerId;
        m_pendingReqFps = obj.value(QStringLiteral("fps")).toInt(60);
        m_pendingReqMaxWidth = obj.value(QStringLiteral("maxWidth")).toInt(1280);
        m_pendingReqSupportsPng = obj.value(QStringLiteral("supportsPng")).toBool(false);
        m_pendingReqSupportsH264 = obj.value(QStringLiteral("supportsH264")).toBool(false);
        emit incomingControlRequest(m_pendingHostPeerId, m_pendingHostPeerName);
    }
}

void RemoteDesktopController::handleControlAck(const QString &peerId, const QByteArray &payload)
{
    if (!m_requesting || peerId != m_remotePeerId) return;
    m_requestTimeoutTimer.stop();
    const QJsonObject obj = QJsonDocument::fromJson(payload).object();
    m_requesting = false;
    if (!obj.value(QStringLiteral("accepted")).toBool(false)) {
        const QString reason = obj.value(QStringLiteral("reason")).toString(QStringLiteral("远程控制请求被拒绝"));
        m_remotePeerId.clear();
        m_remotePeerName.clear();
        emit stateChanged();
        emit remoteError(reason);
        return;
    }
    m_viewing = true;
    m_remoteWidth = obj.value(QStringLiteral("width")).toInt();
    m_remoteHeight = obj.value(QStringLiteral("height")).toInt();
    m_codecName = obj.value(QStringLiteral("codec")).toString(QStringLiteral("JPEG"));
    m_decoder->start();
    m_statTimer.restart();
    m_statFrames = 0;
    m_statBytes = 0;
    emit stateChanged();
}

void RemoteDesktopController::handleVideoFrame(const QString &peerId, const QByteArray &payload)
{
    if (!m_viewing || peerId != m_remotePeerId) return;
    m_decoder->enqueuePacket(payload);
}

void RemoteDesktopController::onDecodedFrameReady(const QVideoFrame &frame, int width, int height, int payloadBytes)
{
    if (!m_viewing) return;

    if (m_remoteWidth != width || m_remoteHeight != height) {
        m_remoteWidth = width;
        m_remoteHeight = height;
        emit stateChanged();
    }

    if (m_videoSink) {
        m_videoSink->setVideoFrame(frame);
    }

    ++m_statFrames;
    m_statBytes += payloadBytes;
    if (m_statTimer.elapsed() >= 1000) {
        m_fps = qRound(static_cast<double>(m_statFrames) * 1000.0 / qMax<qint64>(1, m_statTimer.elapsed()));
        m_kbps = qRound(static_cast<double>(m_statBytes) * 8.0 / qMax<qint64>(1, m_statTimer.elapsed()));
        qInfo() << "[RemoteView] stats fps=" << m_fps << "kbps=" << m_kbps
                << "res=" << width << "x" << height;
        m_statFrames = 0;
        m_statBytes = 0;
        m_statTimer.restart();
        emit statsChanged();
    }
}

void RemoteDesktopController::handleInputEvent(const QString &peerId, const QByteArray &payload)
{
    if (!m_hosting || peerId != m_remotePeerId) return;
    RemoteInputEventData ev;
    if (RemoteProtocol::decodeInputEvent(payload, ev)) {
        WindowsInputInjector::inject(ev, m_host->screenPhysicalRect());
    }
}

void RemoteDesktopController::sendControlReqJson(const QString &peerId, const QString &action)
{
    if (!m_tm) return;
    const bool canH264 = WindowsH264Decoder::isSupported() || AndroidH264Decoder::isSupported();
    QJsonObject obj{
        {QStringLiteral("action"), action},
        {QStringLiteral("fps"), 60},
        {QStringLiteral("maxWidth"), targetMaxWidth()},
        {QStringLiteral("supportsPng"), true},
        {QStringLiteral("supportsH264"), canH264}
    };
    m_tm->sendRemotePacket(peerId, MsgType::RemoteControlReq, QJsonDocument(obj).toJson(QJsonDocument::Compact));
}

void RemoteDesktopController::sendControlAckJson(const QString &peerId, bool accepted, const QString &reason)
{
    if (!m_tm) return;
    QJsonObject obj{
        {QStringLiteral("accepted"), accepted},
        {QStringLiteral("width"), m_remoteWidth},
        {QStringLiteral("height"), m_remoteHeight},
        {QStringLiteral("codec"), m_codecName.isEmpty() ? QStringLiteral("JPEG") : m_codecName},
        {QStringLiteral("reason"), reason}
    };
    m_tm->sendRemotePacket(peerId, MsgType::RemoteControlAck, QJsonDocument(obj).toJson(QJsonDocument::Compact));
}

void RemoteDesktopController::sendMouseMove(double nx, double ny)
{
    if (!m_viewing || m_remotePeerId.isEmpty() || !m_tm) return;
    RemoteInputEventData ev;
    ev.kind = RemoteInputKind::MouseMove;
    ev.nx = static_cast<float>(nx);
    ev.ny = static_cast<float>(ny);
    m_tm->sendRemotePacket(m_remotePeerId, MsgType::RemoteInputEvent, RemoteProtocol::encodeInputEvent(ev), true);
}

void RemoteDesktopController::sendMouseButton(bool down, int button, double nx, double ny)
{
    if (!m_viewing || m_remotePeerId.isEmpty() || !m_tm) return;
    RemoteInputEventData ev;
    ev.kind = down ? RemoteInputKind::MouseDown : RemoteInputKind::MouseUp;
    ev.nx = static_cast<float>(nx);
    ev.ny = static_cast<float>(ny);
    ev.param1 = button;
    m_tm->sendRemotePacket(m_remotePeerId, MsgType::RemoteInputEvent, RemoteProtocol::encodeInputEvent(ev));
}

void RemoteDesktopController::sendMouseWheel(int delta, double nx, double ny)
{
    if (!m_viewing || m_remotePeerId.isEmpty() || !m_tm) return;
    RemoteInputEventData ev;
    ev.kind = RemoteInputKind::MouseWheel;
    ev.nx = static_cast<float>(nx);
    ev.ny = static_cast<float>(ny);
    ev.param2 = delta;
    m_tm->sendRemotePacket(m_remotePeerId, MsgType::RemoteInputEvent, RemoteProtocol::encodeInputEvent(ev), true);
}

void RemoteDesktopController::sendKey(bool down, int qtKey, const QString &text)
{
    if (!m_viewing || m_remotePeerId.isEmpty() || !m_tm) return;
    RemoteInputEventData ev;
    ev.kind = down ? RemoteInputKind::KeyDown : RemoteInputKind::KeyUp;
    ev.param1 = qtKey;
    ev.text = text;
    m_tm->sendRemotePacket(m_remotePeerId, MsgType::RemoteInputEvent, RemoteProtocol::encodeInputEvent(ev));
}

void RemoteDesktopController::sendKeyCombo(const QVariantList &qtKeys)
{
    if (!m_viewing || m_remotePeerId.isEmpty() || !m_tm || qtKeys.isEmpty()) return;
    QList<int> keys;
    keys.reserve(qtKeys.size());
    for (const QVariant &v : qtKeys) {
        const int k = v.toInt();
        if (k != 0) keys.append(k);
    }
    if (keys.isEmpty()) return;
    for (int k : keys) sendKey(true, k);
    for (int i = keys.size() - 1; i >= 0; --i) sendKey(false, keys.at(i));
}

void RemoteDesktopController::sendText(const QString &text)
{
    if (!m_viewing || m_remotePeerId.isEmpty() || !m_tm || text.isEmpty()) return;
    RemoteInputEventData ev;
    ev.kind = RemoteInputKind::TextInput;
    ev.text = text;
    m_tm->sendRemotePacket(m_remotePeerId, MsgType::RemoteInputEvent, RemoteProtocol::encodeInputEvent(ev));
}

bool RemoteDesktopController::sendClipboardText()
{
    if (!m_viewing || m_remotePeerId.isEmpty() || !m_tm) return false;
    QClipboard *cb = QGuiApplication::clipboard();
    if (!cb) return false;
    const QString text = cb->text();
    if (text.isEmpty()) return false;
    sendText(text);
    return true;
}

} // namespace landrop
