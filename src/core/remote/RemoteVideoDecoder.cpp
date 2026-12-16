#include "core/remote/RemoteVideoDecoder.h"
#include "core/remote/RemoteProtocol.h"
#include "platform/AndroidH264Decoder.h"
#include "platform/WindowsH264Decoder.h"

#include <QPainter>
#include <QVideoFrameFormat>

#include <cstring>

namespace landrop {

RemoteVideoDecoder::RemoteVideoDecoder(QObject *parent)
    : QObject(parent)
{
}

RemoteVideoDecoder::~RemoteVideoDecoder()
{
    stop();
}

void RemoteVideoDecoder::start()
{
    QMutexLocker lk(&m_mutex);
    if (m_running) return;
    m_running = true;
    m_resetPending = true;
    m_queue.clear();
    m_thread = QThread::create([this]() { workerLoop(); });
    m_thread->start(QThread::HighPriority);
}

void RemoteVideoDecoder::stop()
{
    QThread *t = nullptr;
    {
        QMutexLocker lk(&m_mutex);
        m_running = false;
        m_queue.clear();
        t = m_thread;
        m_thread = nullptr;
        m_cond.wakeAll();
    }
    if (t) {
        t->wait(2000);
        delete t;
    }
}

void RemoteVideoDecoder::resetCanvas()
{
    QMutexLocker lk(&m_mutex);
    m_queue.clear();
    m_resetPending = true;
}

void RemoteVideoDecoder::enqueuePacket(const QByteArray &payload)
{
    if (payload.isEmpty()) return;
    const uchar flags = static_cast<uchar>(payload.at(0));
    const bool isKey = (flags & 0x01) != 0;
    const bool isH264 = (flags & 0x10) != 0;

    QMutexLocker lk(&m_mutex);
    if (!m_running) return;
    // Skip stale backlog only when a fresh keyframe arrives (never drop intermediate H.264 P-frames).
    if (isKey) {
        m_queue.clear();
    } else if (!isH264 && m_queue.size() >= 4) {
        m_queue.pop_front();
    } else if (isH264 && m_queue.size() >= 30) {
        m_queue.clear();
    }
    m_queue.push_back(payload);
    m_cond.wakeOne();
}

void RemoteVideoDecoder::workerLoop()
{
    QImage canvas;
    WindowsH264Decoder winH264;
    AndroidH264Decoder androidH264;
    int lastH264W = 0;
    int lastH264H = 0;

    while (true) {
        QByteArray payload;
        bool needReset = false;
        {
            QMutexLocker lk(&m_mutex);
            while (m_running && m_queue.empty()) {
                m_cond.wait(&m_mutex);
            }
            if (!m_running) break;
            needReset = m_resetPending;
            m_resetPending = false;
            payload = std::move(m_queue.front());
            m_queue.pop_front();
        }

        if (needReset) {
            canvas = QImage();
            winH264.reset();
            androidH264.reset();
            lastH264W = 0;
            lastH264H = 0;
        }

        RemoteVideoFrameData f;
        if (!RemoteProtocol::decodeVideoFrame(payload, f)) continue;

        if (f.isH264) {
            if (lastH264W != f.screenW || lastH264H != f.screenH) {
                winH264.reset();
                androidH264.reset();
                lastH264W = f.screenW;
                lastH264H = f.screenH;
            }
            QVideoFrame vf;
            bool ok = false;
            if (WindowsH264Decoder::isSupported()) {
                ok = winH264.decode(f.jpegBytes, f.screenW, f.screenH, vf);
            } else if (AndroidH264Decoder::isSupported()) {
                ok = androidH264.decode(f.jpegBytes, f.screenW, f.screenH, vf);
            }
            if (ok && vf.isValid()) {
                emit frameReady(vf, f.screenW, f.screenH, static_cast<int>(payload.size()));
            }
            continue;
        }

        QImage patch;
        const char *fmt = f.losslessPng ? "PNG" : "JPEG";
        if (!patch.loadFromData(f.jpegBytes, fmt)) continue;
        if (patch.format() != QImage::Format_ARGB32 && patch.format() != QImage::Format_RGB32) {
            patch = patch.convertToFormat(QImage::Format_ARGB32);
        }

        if (f.keyFrame || canvas.size() != QSize(f.screenW, f.screenH)) {
            if (patch.size() == QSize(f.screenW, f.screenH) && patch.format() == QImage::Format_ARGB32) {
                canvas = std::move(patch);
            } else {
                canvas = QImage(f.screenW, f.screenH, QImage::Format_ARGB32);
                canvas.fill(Qt::black);
                QPainter p(&canvas);
                p.setCompositionMode(QPainter::CompositionMode_Source);
                p.drawImage(f.rectX, f.rectY, patch);
            }
        } else {
            QPainter p(&canvas);
            p.setCompositionMode(QPainter::CompositionMode_Source);
            p.drawImage(f.rectX, f.rectY, patch);
        }

        const int totalBytes = static_cast<int>(payload.size());
        QVideoFrame vf(QVideoFrameFormat(canvas.size(), QVideoFrameFormat::Format_BGRA8888));
        if (vf.map(QVideoFrame::WriteOnly)) {
            const int dstStride = vf.bytesPerLine(0);
            const int srcStride = canvas.bytesPerLine();
            const int copyBytes = qMin(dstStride, srcStride);
            uchar *dst = vf.bits(0);
            if (dstStride == srcStride) {
                std::memcpy(dst, canvas.constBits(), static_cast<size_t>(srcStride) * static_cast<size_t>(canvas.height()));
            } else {
                for (int y = 0; y < canvas.height(); ++y) {
                    std::memcpy(dst + y * dstStride, canvas.constScanLine(y), static_cast<size_t>(copyBytes));
                }
            }
            vf.unmap();
            emit frameReady(vf, f.screenW, f.screenH, totalBytes);
        }
    }
    winH264.reset();
    androidH264.reset();
}

} // namespace landrop
