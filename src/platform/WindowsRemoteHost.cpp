#include "platform/WindowsRemoteHost.h"
#include "core/remote/RemoteProtocol.h"
#include "platform/DxgiScreenGrabber.h"
#include "platform/WindowsH264Encoder.h"

#include <QBuffer>
#include <QDebug>
#include <QElapsedTimer>
#include <QGuiApplication>
#include <QImage>
#include <QPainter>
#include <QScreen>
#include <QThread>

#include <cstring>

#ifdef Q_OS_WIN
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <windows.h>
#include <timeapi.h>
#endif

namespace landrop {

namespace {

void drawCursorOnImage(QImage &img, const QPoint &cursorPt)
{
    if (cursorPt.x() < 0 || cursorPt.y() < 0) return;
    QPainter p(&img);
    p.setRenderHint(QPainter::Antialiasing, true);
    QPolygon poly;
    poly << QPoint(cursorPt.x(), cursorPt.y())
         << QPoint(cursorPt.x(), cursorPt.y() + 14)
         << QPoint(cursorPt.x() + 4, cursorPt.y() + 10)
         << QPoint(cursorPt.x() + 10, cursorPt.y() + 10);
    p.setPen(QPen(Qt::black, 1.5));
    p.setBrush(Qt::white);
    p.drawPolygon(poly);
}

QByteArray encodeSlice(const QImage &img, const QRect &rect, bool losslessPng, int jpegQuality, const QPoint &cursorInScaled)
{
    QImage slice = (rect == img.rect()) ? img.copy() : img.copy(rect);
    if (cursorInScaled.x() >= 0 && cursorInScaled.y() >= 0) {
        const QRect cursorBox(cursorInScaled.x() - 2, cursorInScaled.y() - 2, 16, 20);
        if (rect.intersects(cursorBox)) {
            drawCursorOnImage(slice, QPoint(cursorInScaled.x() - rect.x(), cursorInScaled.y() - rect.y()));
        }
    }
    QByteArray out;
    out.reserve(losslessPng ? 96 * 1024 : 48 * 1024);
    QBuffer buf(&out);
    buf.open(QIODevice::WriteOnly);
    if (losslessPng) {
        slice.save(&buf, "PNG", 90);
    } else {
        slice.save(&buf, "JPEG", jpegQuality);
    }
    return out;
}

#ifdef Q_OS_WIN
QPoint currentCursorInScaled(const QRect &screenRect, const QSize &scaledSize)
{
    CURSORINFO ci{};
    ci.cbSize = sizeof(CURSORINFO);
    if (!GetCursorInfo(&ci) || !(ci.flags & CURSOR_SHOWING)) return QPoint(-1, -1);
    if (!screenRect.contains(ci.ptScreenPos.x, ci.ptScreenPos.y)) return QPoint(-1, -1);
    const int cx = qRound(static_cast<double>(ci.ptScreenPos.x - screenRect.x()) * scaledSize.width() / qMax(1, screenRect.width()));
    const int cy = qRound(static_cast<double>(ci.ptScreenPos.y - screenRect.y()) * scaledSize.height() / qMax(1, screenRect.height()));
    return QPoint(cx, cy);
}

QRect cursorBoundsRect(const QPoint &pt, const QRect &frameRect)
{
    if (pt.x() < 0 || pt.y() < 0) return {};
    return QRect(pt.x() - 4, pt.y() - 4, 22, 26).intersected(frameRect);
}

QRect mapRectToScaled(const QRect &r, const QSize &srcSize, const QSize &dstSize)
{
    if (r.isEmpty()) return {};
    if (srcSize == dstSize) return r.adjusted(-4, -4, 4, 4).intersected(QRect(QPoint(0, 0), dstSize));
    const double sx = static_cast<double>(dstSize.width()) / qMax(1, srcSize.width());
    const double sy = static_cast<double>(dstSize.height()) / qMax(1, srcSize.height());
    const int x1 = qMax(0, static_cast<int>(r.left() * sx) - 4);
    const int y1 = qMax(0, static_cast<int>(r.top() * sy) - 4);
    const int x2 = qMin(dstSize.width() - 1, static_cast<int>((r.right() + 1) * sx) + 4);
    const int y2 = qMin(dstSize.height() - 1, static_cast<int>((r.bottom() + 1) * sy) + 4);
    return QRect(QPoint(x1, y1), QPoint(x2, y2));
}
#endif

} // namespace

WindowsRemoteHost::WindowsRemoteHost(QObject *parent)
    : QObject(parent)
{
}

WindowsRemoteHost::~WindowsRemoteHost()
{
    stop();
}

bool WindowsRemoteHost::start(int targetFps, int maxWidth, bool peerSupportsPng, bool peerSupportsH264)
{
    stop();
#ifdef Q_OS_WIN
    QScreen *screen = QGuiApplication::primaryScreen();
    if (!screen) return false;

    const QRect logical = screen->geometry();
    const qreal dpr = screen->devicePixelRatio();
    const int physW = qMax(2, qRound(logical.width() * dpr));
    const int physH = qMax(2, qRound(logical.height() * dpr));
    m_screenRect = QRect(qRound(logical.x() * dpr), qRound(logical.y() * dpr), physW, physH);

    const int cappedMaxW = qBound(640, maxWidth, 2560);
    int outW = physW;
    int outH = physH;
    if (outW > cappedMaxW) {
        outH = qMax(2, qRound(static_cast<double>(physH) * cappedMaxW / outW));
        outW = cappedMaxW;
    }
    m_streamSize = QSize(outW & ~1, outH & ~1);
    m_targetFps.store(qBound(10, targetFps, 60));
    m_maxWidth.store(cappedMaxW);
    m_peerSupportsPng.store(peerSupportsPng);
    const bool wantH264 = peerSupportsH264 && WindowsH264Encoder::isAvailable();
    m_useH264.store(wantH264);
    m_activeCodec = wantH264 ? QStringLiteral("H264") : QStringLiteral("JPEG");
    m_inFlightFrames.store(0);
    m_congested.store(false);
    m_forceKeyFrame.store(true);
    m_running.store(true);

    m_worker = QThread::create([this]() { captureLoop(); });
    m_worker->start(QThread::HighPriority);
    return true;
#else
    Q_UNUSED(targetFps) Q_UNUSED(maxWidth) Q_UNUSED(peerSupportsPng) Q_UNUSED(peerSupportsH264)
    return false;
#endif
}

void WindowsRemoteHost::stop()
{
    m_running.store(false);
    if (m_worker) {
        qInfo() << "[RemoteHost] stopping capture thread...";
        const bool finished = m_worker->wait(2500);
        qInfo() << "[RemoteHost] capture thread stopped finished=" << finished;
        delete m_worker;
        m_worker = nullptr;
    }
    m_inFlightFrames.store(0);
    m_congested.store(false);
}

void WindowsRemoteHost::updateQuality(int targetFps, int maxWidth)
{
    m_targetFps.store(qBound(10, targetFps, 60));
    m_maxWidth.store(qBound(640, maxWidth, 2560));
    m_forceKeyFrame.store(true);
}

void WindowsRemoteHost::requestKeyFrame()
{
    m_forceKeyFrame.store(true);
}

void WindowsRemoteHost::notifyFrameDispatched(bool congested)
{
    m_congested.store(congested);
    if (m_inFlightFrames.fetch_sub(1) <= 0) {
        m_inFlightFrames.store(0);
    }
}

void WindowsRemoteHost::captureLoop()
{
#ifdef Q_OS_WIN
    timeBeginPeriod(1);
    DxgiScreenGrabber grabber;
    bool dxgiReady = grabber.initForScreen(m_screenRect.x(), m_screenRect.y());

    WindowsH264Encoder h264Enc;
    bool h264Active = false;
    std::atomic<quint32> seq{0};
    std::atomic<int> encoderPending{0};

    QImage cachedClean;
    QImage h264Scratch;
    QPoint lastCursorScaled(-1, -1);
    QRect accumulatedDirty;
    QRect pendingCrispRect;
    QElapsedTimer idleTimer;
    QElapsedTimer h264KeepAliveTimer;
    QElapsedTimer h264StartTimer;
    QElapsedTimer paceClock;
    idleTimer.start();
    h264KeepAliveTimer.start();
    h264StartTimer.start();
    paceClock.start();
    qint64 nextFrameNs = 0;

    auto ensureH264 = [&](int dstW, int dstH, int fps) -> bool {
        if (!m_useH264.load()) return false;
        if (h264Active && h264Enc.width() == dstW && h264Enc.height() == dstH && h264Enc.isRunning()) {
            // Health watchdog: if encoder emitted 0 frames after 1.5s, fall back to JPEG so peer never sees black screen.
            if (h264Enc.emittedFrameCount() == 0 && h264StartTimer.elapsed() > 1500) {
                qInfo() << "[RemoteHost] H.264 encoder stalled with 0 frames; falling back to JPEG";
                h264Enc.stop();
                h264Active = false;
                m_useH264.store(false);
                m_activeCodec = QStringLiteral("JPEG");
                m_forceKeyFrame.store(true);
                return false;
            }
            return true;
        }
        h264Enc.stop();
        encoderPending.store(0);
        h264StartTimer.restart();
        const int bitrate = (dstW >= 2560) ? 12000 : ((dstW >= 1920) ? 8000 : 4000);
        h264Active = h264Enc.start(dstW, dstH, fps, bitrate,
            [this, &seq, &encoderPending, dstW, dstH](const QByteArray &annexB, bool isKey) {
                if (encoderPending.fetch_sub(1) <= 0) encoderPending.store(0);
                if (!m_running.load() || annexB.isEmpty()) return;
                RemoteVideoFrameData frame;
                frame.seq = ++seq;
                frame.screenW = static_cast<quint16>(dstW);
                frame.screenH = static_cast<quint16>(dstH);
                frame.rectX = 0;
                frame.rectY = 0;
                frame.rectW = static_cast<quint16>(dstW);
                frame.rectH = static_cast<quint16>(dstH);
                frame.keyFrame = isKey;
                frame.isH264 = true;
                frame.endOfFrame = true;
                frame.jpegBytes = annexB;

                m_inFlightFrames.fetch_add(1);
                emit frameEncoded(RemoteProtocol::encodeVideoFrame(frame));
            });
        if (!h264Active) {
            m_useH264.store(false);
            m_activeCodec = QStringLiteral("JPEG");
        }
        return h264Active;
    };

    while (m_running.load()) {
        // Hard backpressure: never flood the GUI thread event queue or TCP write buffer.
        if (m_inFlightFrames.load() >= 5) {
            QThread::msleep(2);
            continue;
        }

        const int maxW = m_maxWidth.load();
        const int targetFps = m_targetFps.load();
        const bool nativeOrHigh = (maxW >= 1920);
        int dstW = m_screenRect.width();
        int dstH = m_screenRect.height();
        if (dstW > maxW) {
            dstH = qMax(2, qRound(static_cast<double>(dstH) * maxW / dstW));
            dstW = maxW;
        }
        dstW &= ~1;
        dstH &= ~1;
        const QSize dstSize(dstW, dstH);

        QImage raw;
        QRect hwDirty;
        bool frameChanged = false;
        const QRect localPhys(0, 0, m_screenRect.width(), m_screenRect.height());
        if (!dxgiReady || !grabber.grabPhysicalRect(localPhys, raw, &frameChanged, &hwDirty)) {
            dxgiReady = grabber.initForScreen(m_screenRect.x(), m_screenRect.y());
            if (dxgiReady) grabber.grabPhysicalRect(localPhys, raw, &frameChanged, &hwDirty);
        }

        const QPoint cursorScaled = currentCursorInScaled(m_screenRect, dstSize);
        const bool needKey = m_forceKeyFrame.exchange(false) || cachedClean.size() != dstSize;
        const bool cursorMoved = (cursorScaled != lastCursorScaled);

        if (frameChanged && !raw.isNull()) {
            if (raw.width() == dstW && raw.height() == dstH) {
                cachedClean = raw;
                if (cachedClean.format() == QImage::Format_ARGB32) {
                    cachedClean.reinterpretAsFormat(QImage::Format_RGB32);
                } else if (cachedClean.format() != QImage::Format_RGB32) {
                    cachedClean = cachedClean.convertToFormat(QImage::Format_RGB32);
                }
            } else {
                cachedClean = raw.scaled(dstW, dstH, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
                if (cachedClean.format() == QImage::Format_ARGB32) {
                    cachedClean.reinterpretAsFormat(QImage::Format_RGB32);
                }
            }
            const QRect mapped = needKey ? cachedClean.rect()
                                         : mapRectToScaled(hwDirty, m_screenRect.size(), dstSize);
            if (!mapped.isEmpty()) {
                accumulatedDirty = accumulatedDirty.isEmpty() ? mapped : accumulatedDirty.united(mapped);
            }
        } else if (!cachedClean.isNull() && cachedClean.size() == dstSize && needKey) {
            accumulatedDirty = cachedClean.rect();
        }

        if (!cachedClean.isNull()) {
            if (ensureH264(dstW, dstH, targetFps)) {
                // Keep at most 1 frame in flight inside the encoder pipe to guarantee sub-30ms latency.
                const bool shouldPush = (encoderPending.load() < 2)
                    && (frameChanged || cursorMoved || needKey || h264KeepAliveTimer.elapsed() >= 400);
                if (shouldPush) {
                    // Reuse a persistent scratch buffer instead of malloc/freeing 14.7 MB every frame.
                    if (h264Scratch.size() != cachedClean.size() || h264Scratch.format() != cachedClean.format()) {
                        h264Scratch = QImage(cachedClean.size(), cachedClean.format());
                    }
                    std::memcpy(h264Scratch.bits(), cachedClean.constBits(),
                                static_cast<size_t>(cachedClean.sizeInBytes()));
                    drawCursorOnImage(h264Scratch, cursorScaled);
                    encoderPending.fetch_add(1);
                    if (!h264Enc.pushBgraFrame(h264Scratch.constBits(), h264Scratch.bytesPerLine(), dstW, dstH)) {
                        encoderPending.store(0);
                        h264Enc.stop();
                        h264Active = false;
                        m_useH264.store(false);
                        m_activeCodec = QStringLiteral("JPEG");
                    } else {
                        lastCursorScaled = cursorScaled;
                        h264KeepAliveTimer.restart();
                    }
                }
            } else {
                // Fallback JPEG + crisp refinement pipeline
                if (cursorMoved && !needKey) {
                    const QRect oldCur = cursorBoundsRect(lastCursorScaled, cachedClean.rect());
                    const QRect newCur = cursorBoundsRect(cursorScaled, cachedClean.rect());
                    if (!oldCur.isEmpty()) accumulatedDirty = accumulatedDirty.isEmpty() ? oldCur : accumulatedDirty.united(oldCur);
                    if (!newCur.isEmpty()) accumulatedDirty = accumulatedDirty.isEmpty() ? newCur : accumulatedDirty.united(newCur);
                }

                if (!accumulatedDirty.isEmpty()) {
                    const QRect dirty = accumulatedDirty.intersected(cachedClean.rect());
                    const bool useFull = needKey || (dirty.width() * dirty.height() * 10 > cachedClean.width() * cachedClean.height() * 7);
                    const QRect sendRect = useFull ? cachedClean.rect() : dirty;
                    const bool congested = m_congested.load();
                    const int jpegQ = congested
                        ? (nativeOrHigh ? 62 : 55)
                        : (nativeOrHigh ? (useFull ? 76 : 85) : (useFull ? 70 : 80));

                    QByteArray bytes = encodeSlice(cachedClean, sendRect, false, jpegQ, cursorScaled);
                    if (!bytes.isEmpty()) {
                        RemoteVideoFrameData frame;
                        frame.seq = ++seq;
                        frame.screenW = static_cast<quint16>(cachedClean.width());
                        frame.screenH = static_cast<quint16>(cachedClean.height());
                        frame.rectX = static_cast<quint16>(sendRect.x());
                        frame.rectY = static_cast<quint16>(sendRect.y());
                        frame.rectW = static_cast<quint16>(sendRect.width());
                        frame.rectH = static_cast<quint16>(sendRect.height());
                        frame.keyFrame = useFull;
                        frame.losslessPng = false;
                        frame.endOfFrame = true;
                        frame.jpegBytes = std::move(bytes);

                        m_inFlightFrames.fetch_add(1);
                        emit frameEncoded(RemoteProtocol::encodeVideoFrame(frame));
                        accumulatedDirty = QRect();
                        lastCursorScaled = cursorScaled;

                        if (nativeOrHigh) {
                            pendingCrispRect = pendingCrispRect.isEmpty() ? sendRect : pendingCrispRect.united(sendRect);
                            idleTimer.restart();
                        }
                    }
                } else if (nativeOrHigh && !pendingCrispRect.isEmpty() && idleTimer.elapsed() >= 180 && !m_congested.load()) {
                    const QRect crispRect = pendingCrispRect.intersected(cachedClean.rect());
                    pendingCrispRect = QRect();
                    if (!crispRect.isEmpty()) {
                        const bool usePng = m_peerSupportsPng.load() && (crispRect.width() * crispRect.height() <= 900000);
                        QByteArray bytes = encodeSlice(cachedClean, crispRect, usePng, 94, cursorScaled);
                        if (!bytes.isEmpty()) {
                            RemoteVideoFrameData frame;
                            frame.seq = ++seq;
                            frame.screenW = static_cast<quint16>(cachedClean.width());
                            frame.screenH = static_cast<quint16>(cachedClean.height());
                            frame.rectX = static_cast<quint16>(crispRect.x());
                            frame.rectY = static_cast<quint16>(crispRect.y());
                            frame.rectW = static_cast<quint16>(crispRect.width());
                            frame.rectH = static_cast<quint16>(crispRect.height());
                            frame.keyFrame = false;
                            frame.losslessPng = usePng;
                            frame.endOfFrame = true;
                            frame.jpegBytes = std::move(bytes);

                            m_inFlightFrames.fetch_add(1);
                            emit frameEncoded(RemoteProtocol::encodeVideoFrame(frame));
                        }
                    }
                }
            }
        }

        const qint64 intervalNs = 1000000000LL / qMax(10, targetFps);
        const qint64 nowNs = paceClock.nsecsElapsed();
        if (nextFrameNs == 0 || nowNs > nextFrameNs + intervalNs * 2) {
            nextFrameNs = nowNs + intervalNs;
        } else {
            nextFrameNs += intervalNs;
        }
        const qint64 waitNs = nextFrameNs - nowNs;
        if (waitNs >= 1000000LL && m_running.load()) {
            QThread::msleep(static_cast<unsigned long>(waitNs / 1000000LL));
        }
    }
    h264Enc.stop();
    timeEndPeriod(1);
#endif
}

} // namespace landrop
