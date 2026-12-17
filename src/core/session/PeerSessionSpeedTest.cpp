#include "core/session/PeerSession.h"
#include "core/PacketCodec.h"

#include <QDateTime>
#include <QJsonObject>
#include <QUuid>

namespace landrop {

namespace {

constexpr qint64 kSpeedTestTotalBytes = 32LL * 1024LL * 1024LL; // 32 MB pure memory burst per direction

const QByteArray &sharedSpeedTestFrame()
{
    static const QByteArray kFrame = []() {
        QByteArray payload(static_cast<qsizetype>(kStreamChunkSize), 0x5A);
        return PacketCodec::encode(MsgType::SpeedTestChunk, payload);
    }();
    return kFrame;
}

QString speedNowTime()
{
    return QDateTime::currentDateTime().toString(QStringLiteral("HH:mm"));
}

} // namespace

void PeerSession::resetSpeedTest()
{
    const bool wasActive = m_speedTestActive;
    m_speedTestActive = false;
    m_speedTestSending = false;
    m_speedSendPhase.clear();
    m_speedSendRemaining = 0;
    m_speedRecvActive = false;
    m_speedRecvPhase.clear();
    m_speedRecvExpected = 0;
    m_speedRecvBytes = 0;
    m_speedRecvPingTs = 0;
    m_speedLastUploadMBs = 0.0;
    m_speedLastRttMs = 0;
    if (wasActive) {
        emit speedTestStateChanged(m_peerId, false);
    }
}

bool PeerSession::startSpeedTest()
{
    if (m_state != SessionState::Connected || !m_socket || m_speedTestActive || m_speedTestSending || m_speedRecvActive) {
        return false;
    }
    m_speedTestActive = true;
    m_speedLastUploadMBs = 0.0;
    m_speedLastRttMs = 0;
    emit speedTestStateChanged(m_peerId, true);

    const qint64 nowMs = QDateTime::currentMSecsSinceEpoch();
    QJsonObject req{
        {QStringLiteral("phase"), QStringLiteral("upload")},
        {QStringLiteral("totalBytes"), kSpeedTestTotalBytes},
        {QStringLiteral("pingTs"), nowMs}
    };
    m_socket->write(PacketCodec::encodeJson(MsgType::SpeedTestStart, req));

    m_speedTestSending = true;
    m_speedSendPhase = QStringLiteral("upload");
    m_speedSendRemaining = kSpeedTestTotalBytes;
    pumpSpeedTestOutgoing();
    return true;
}

void PeerSession::pumpSpeedTestOutgoing()
{
    if (!m_speedTestSending || !m_socket || m_state != SessionState::Connected) return;

    const QByteArray &fullFrame = sharedSpeedTestFrame();
    while (m_speedSendRemaining > 0 && m_socket->bytesToWrite() < kSocketWriteHighWater) {
        if (m_speedSendRemaining >= kStreamChunkSize) {
            m_socket->write(fullFrame);
            m_speedSendRemaining -= kStreamChunkSize;
        } else {
            QByteArray tail(static_cast<qsizetype>(m_speedSendRemaining), 0x5A);
            m_socket->write(PacketCodec::encode(MsgType::SpeedTestChunk, tail));
            m_speedSendRemaining = 0;
        }
    }
    if (m_speedSendRemaining <= 0) {
        m_speedTestSending = false;
    }
}

void PeerSession::handleSpeedTestStart(const QJsonObject &obj)
{
    if (!m_socket || m_state != SessionState::Connected) return;
    const QString phase = obj.value(QStringLiteral("phase")).toString();
    const qint64 totalBytes = static_cast<qint64>(obj.value(QStringLiteral("totalBytes")).toDouble(0));
    if (totalBytes <= 0 || totalBytes > 128LL * 1024LL * 1024LL) return;

    m_speedRecvActive = true;
    m_speedRecvPhase = phase;
    m_speedRecvExpected = totalBytes;
    m_speedRecvBytes = 0;
    m_speedRecvPingTs = static_cast<qint64>(obj.value(QStringLiteral("pingTs")).toDouble(0));
    m_speedRecvTimer.restart();
}

void PeerSession::handleSpeedTestChunk(const QByteArray &payload)
{
    if (!m_speedRecvActive || !m_socket) return;
    m_speedRecvBytes += payload.size();
    if (m_speedRecvBytes < m_speedRecvExpected) return;

    const qint64 elapsedMs = qMax<qint64>(1, m_speedRecvTimer.elapsed());
    const double mbPerSec = (static_cast<double>(m_speedRecvBytes) / (1024.0 * 1024.0)) * 1000.0 / static_cast<double>(elapsedMs);
    const QString finishedPhase = m_speedRecvPhase;
    const qint64 pingTs = m_speedRecvPingTs;
    m_speedRecvActive = false;

    if (finishedPhase == QLatin1String("upload")) {
        // Responder received initiator's upload burst: report upload speed and immediately push download burst back.
        QJsonObject res{
            {QStringLiteral("phase"), QStringLiteral("upload")},
            {QStringLiteral("bytes"), m_speedRecvBytes},
            {QStringLiteral("elapsedMs"), elapsedMs},
            {QStringLiteral("mbs"), mbPerSec},
            {QStringLiteral("pingTs"), pingTs}
        };
        m_socket->write(PacketCodec::encodeJson(MsgType::SpeedTestResult, res));

        QJsonObject dlStart{
            {QStringLiteral("phase"), QStringLiteral("download")},
            {QStringLiteral("totalBytes"), kSpeedTestTotalBytes},
            {QStringLiteral("pingTs"), QDateTime::currentMSecsSinceEpoch()}
        };
        m_socket->write(PacketCodec::encodeJson(MsgType::SpeedTestStart, dlStart));
        m_speedTestSending = true;
        m_speedSendPhase = QStringLiteral("download");
        m_speedSendRemaining = kSpeedTestTotalBytes;
        pumpSpeedTestOutgoing();
    } else if (finishedPhase == QLatin1String("download")) {
        // Initiator finished receiving responder's download burst -> produce final bidirectional report!
        const double upMBs = m_speedLastUploadMBs;
        const double downMBs = mbPerSec;
        const double upMbps = upMBs * 8.0;
        const double downMbps = downMBs * 8.0;
        const QString summary = QStringLiteral("测速完成 · 上行 %1 MB/s (%2 Mbps) · 下行 %3 MB/s (%4 Mbps) · 往返 %5 ms")
            .arg(upMBs, 0, 'f', 1).arg(qRound(upMbps))
            .arg(downMBs, 0, 'f', 1).arg(qRound(downMbps))
            .arg(m_speedLastRttMs);

        ChatMessage notice;
        notice.msgId = QUuid::createUuid().toString(QUuid::WithoutBraces);
        notice.kind = QStringLiteral("system");
        notice.text = summary;
        notice.status = QStringLiteral("completed");
        notice.timestampText = speedNowTime();
        m_messages.appendMessage(std::move(notice));

        m_speedTestActive = false;
        emit speedTestStateChanged(m_peerId, false);
        emit speedTestCompleted(m_peerId, summary);
    }
}

void PeerSession::handleSpeedTestResult(const QJsonObject &obj)
{
    const QString phase = obj.value(QStringLiteral("phase")).toString();
    if (phase == QLatin1String("upload")) {
        m_speedLastUploadMBs = obj.value(QStringLiteral("mbs")).toDouble(0.0);
        const qint64 pingTs = static_cast<qint64>(obj.value(QStringLiteral("pingTs")).toDouble(0));
        const qint64 elapsedMs = static_cast<qint64>(obj.value(QStringLiteral("elapsedMs")).toDouble(0));
        if (pingTs > 0) {
            const qint64 totalMs = QDateTime::currentMSecsSinceEpoch() - pingTs;
            m_speedLastRttMs = static_cast<int>(qMax<qint64>(1, totalMs - elapsedMs));
        }
    }
}

} // namespace landrop
