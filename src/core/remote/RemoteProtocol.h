#pragma once

#include <QByteArray>
#include <QString>
#include <QtEndian>
#include <QtGlobal>

namespace landrop {

enum class RemoteInputKind : quint8 {
    MouseMove  = 0,
    MouseDown  = 1,
    MouseUp    = 2,
    MouseWheel = 3,
    KeyDown    = 4,
    KeyUp      = 5,
    TextInput  = 6
};

struct RemoteVideoFrameData {
    quint32 seq = 0;
    quint16 screenW = 0;
    quint16 screenH = 0;
    quint16 rectX = 0;
    quint16 rectY = 0;
    quint16 rectW = 0;
    quint16 rectH = 0;
    bool keyFrame = false;
    bool losslessPng = false;
    bool endOfFrame = true;
    bool isH264 = false;
    QByteArray jpegBytes;
};

struct RemoteInputEventData {
    RemoteInputKind kind = RemoteInputKind::MouseMove;
    float nx = 0.0f;
    float ny = 0.0f;
    qint32 param1 = 0; // mouse button (1=L,2=R,3=M) or Qt::Key
    qint32 param2 = 0; // wheel delta or Qt::KeyboardModifiers
    QString text;
};

namespace RemoteProtocol {

inline constexpr int kVideoHeaderSize = 17; // 1B flags + 4B seq + 6*2B geometry
inline constexpr int kInputHeaderSize = 17; // 1B kind + 2*4B float + 2*4B int32

inline QByteArray encodeVideoFrame(const RemoteVideoFrameData &f)
{
    QByteArray out;
    out.resize(kVideoHeaderSize + f.jpegBytes.size());
    uchar *p = reinterpret_cast<uchar *>(out.data());
    uchar flags = 0x08; // v2 tile/codec flags present
    if (f.keyFrame) flags |= 0x01;
    if (f.losslessPng) flags |= 0x02;
    if (f.endOfFrame) flags |= 0x04;
    if (f.isH264) flags |= 0x10;
    p[0] = flags;
    qToBigEndian(f.seq, p + 1);
    qToBigEndian(f.screenW, p + 5);
    qToBigEndian(f.screenH, p + 7);
    qToBigEndian(f.rectX, p + 9);
    qToBigEndian(f.rectY, p + 11);
    qToBigEndian(f.rectW, p + 13);
    qToBigEndian(f.rectH, p + 15);
    if (!f.jpegBytes.isEmpty()) {
        memcpy(p + kVideoHeaderSize, f.jpegBytes.constData(), static_cast<size_t>(f.jpegBytes.size()));
    }
    return out;
}

inline bool decodeVideoFrame(const QByteArray &raw, RemoteVideoFrameData &out)
{
    if (raw.size() <= kVideoHeaderSize) return false;
    const auto *p = reinterpret_cast<const uchar *>(raw.constData());
    const uchar flags = p[0];
    out.keyFrame = (flags & 0x01) != 0;
    out.losslessPng = (flags & 0x02) != 0;
    out.endOfFrame = (flags & 0x08) ? ((flags & 0x04) != 0) : true;
    out.isH264 = (flags & 0x10) != 0;
    out.seq = qFromBigEndian<quint32>(p + 1);
    out.screenW = qFromBigEndian<quint16>(p + 5);
    out.screenH = qFromBigEndian<quint16>(p + 7);
    out.rectX = qFromBigEndian<quint16>(p + 9);
    out.rectY = qFromBigEndian<quint16>(p + 11);
    out.rectW = qFromBigEndian<quint16>(p + 13);
    out.rectH = qFromBigEndian<quint16>(p + 15);
    out.jpegBytes = raw.mid(kVideoHeaderSize);
    return out.screenW > 0 && out.screenH > 0 && out.rectW > 0 && out.rectH > 0 && !out.jpegBytes.isEmpty();
}

inline QByteArray encodeInputEvent(const RemoteInputEventData &ev)
{
    const QByteArray utf8 = ev.text.toUtf8();
    QByteArray out;
    out.resize(kInputHeaderSize + utf8.size());
    uchar *p = reinterpret_cast<uchar *>(out.data());
    p[0] = static_cast<uchar>(ev.kind);
    qToBigEndian(ev.nx, p + 1);
    qToBigEndian(ev.ny, p + 5);
    qToBigEndian(ev.param1, p + 9);
    qToBigEndian(ev.param2, p + 13);
    if (!utf8.isEmpty()) {
        memcpy(p + kInputHeaderSize, utf8.constData(), static_cast<size_t>(utf8.size()));
    }
    return out;
}

inline bool decodeInputEvent(const QByteArray &raw, RemoteInputEventData &out)
{
    if (raw.size() < kInputHeaderSize) return false;
    const auto *p = reinterpret_cast<const uchar *>(raw.constData());
    out.kind = static_cast<RemoteInputKind>(p[0]);
    out.nx = qFromBigEndian<float>(p + 1);
    out.ny = qFromBigEndian<float>(p + 5);
    out.param1 = qFromBigEndian<qint32>(p + 9);
    out.param2 = qFromBigEndian<qint32>(p + 13);
    out.text = (raw.size() > kInputHeaderSize) ? QString::fromUtf8(raw.mid(kInputHeaderSize)) : QString();
    return true;
}

} // namespace RemoteProtocol

} // namespace landrop
