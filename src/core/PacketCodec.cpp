#include "core/PacketCodec.h"

#include <QJsonDocument>
#include <QtEndian>

#include <cstring>

namespace landrop {

PacketCodec::PacketCodec(QObject *parent)
    : QObject(parent)
{
}

void PacketCodec::writeHeader(char *frameData, MsgType type, quint64 payloadSize)
{
    qToBigEndian<quint32>(kProtocolMagic, frameData);
    frameData[4] = static_cast<char>(static_cast<quint8>(type));
    qToBigEndian<quint64>(payloadSize, frameData + 5);
}

QByteArray PacketCodec::encode(MsgType type, const QByteArray &payload)
{
    QByteArray frame;
    frame.resize(kHeaderSize + payload.size());

    char *raw = frame.data();
    writeHeader(raw, type, static_cast<quint64>(payload.size()));

    if (!payload.isEmpty()) {
        std::memcpy(raw + kHeaderSize, payload.constData(), static_cast<size_t>(payload.size()));
    }
    return frame;
}

QByteArray PacketCodec::encodeJson(MsgType type, const QJsonObject &object)
{
    return encode(type, QJsonDocument(object).toJson(QJsonDocument::Compact));
}

void PacketCodec::reset()
{
    m_state = ParseState::ReadingHeader;
    m_buffer.clear();
    m_readPos = 0;
    m_expectedPayloadLength = 0;
}

void PacketCodec::feed(const QByteArray &data)
{
    if (data.isEmpty()) {
        return;
    }

    if (m_readPos == m_buffer.size()) {
        m_buffer.clear();
        m_readPos = 0;
    }
    m_buffer.append(data);

    while (true) {
        const qsizetype available = m_buffer.size() - m_readPos;
        if (m_state == ParseState::ReadingHeader) {
            if (available < kHeaderSize) {
                break;
            }

            const char *raw = m_buffer.constData() + m_readPos;
            const quint32 magic = qFromBigEndian<quint32>(raw);
            if (magic != kProtocolMagic) {
                reset();
                emit protocolError(QStringLiteral("Invalid protocol magic header"));
                return;
            }

            const auto typeVal = static_cast<quint8>(raw[4]);
            const quint64 payloadLen = qFromBigEndian<quint64>(raw + 5);
            if (payloadLen > kMaxFramePayload) {
                reset();
                emit protocolError(QStringLiteral("Frame payload exceeds maximum allowed size"));
                return;
            }

            m_currentType = static_cast<MsgType>(typeVal);
            m_expectedPayloadLength = payloadLen;
            m_readPos += kHeaderSize;
            m_state = ParseState::ReadingPayload;
        }

        if (m_state == ParseState::ReadingPayload) {
            const qsizetype payloadAvail = m_buffer.size() - m_readPos;
            if (static_cast<quint64>(payloadAvail) < m_expectedPayloadLength) {
                break;
            }

            const auto len = static_cast<qsizetype>(m_expectedPayloadLength);
            const QByteArray payload(m_buffer.constData() + m_readPos, len);
            m_readPos += len;
            m_state = ParseState::ReadingHeader;
            m_expectedPayloadLength = 0;

            emit packetReceived(m_currentType, payload);
        }
    }

    if (m_readPos == m_buffer.size()) {
        m_buffer.clear();
        m_readPos = 0;
    } else if (m_readPos >= 65536 && m_readPos * 2 >= m_buffer.size()) {
        m_buffer.remove(0, m_readPos);
        m_readPos = 0;
    }
}

} // namespace landrop
