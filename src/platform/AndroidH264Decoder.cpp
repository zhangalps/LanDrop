#include "platform/AndroidH264Decoder.h"

#include <QVideoFrameFormat>
#include <cstring>

#ifdef Q_OS_ANDROID
#include <media/NdkMediaCodec.h>
#include <media/NdkMediaFormat.h>
#endif

namespace landrop {

AndroidH264Decoder::~AndroidH264Decoder()
{
    reset();
}

bool AndroidH264Decoder::isSupported()
{
#ifdef Q_OS_ANDROID
    return true;
#else
    return false;
#endif
}

bool AndroidH264Decoder::init(int width, int height)
{
    reset();
#ifdef Q_OS_ANDROID
    if (width <= 0 || height <= 0) return false;
    AMediaCodec *codec = AMediaCodec_createDecoderByType("video/avc");
    if (!codec) return false;

    AMediaFormat *fmt = AMediaFormat_new();
    AMediaFormat_setString(fmt, AMEDIAFORMAT_KEY_MIME, "video/avc");
    AMediaFormat_setInt32(fmt, AMEDIAFORMAT_KEY_WIDTH, width);
    AMediaFormat_setInt32(fmt, AMEDIAFORMAT_KEY_HEIGHT, height);
    // COLOR_FormatYUV420SemiPlanar (NV12) = 21
    AMediaFormat_setInt32(fmt, AMEDIAFORMAT_KEY_COLOR_FORMAT, 21);

    const media_status_t st = AMediaCodec_configure(codec, fmt, nullptr, nullptr, 0);
    AMediaFormat_delete(fmt);
    if (st != AMEDIA_OK || AMediaCodec_start(codec) != AMEDIA_OK) {
        AMediaCodec_delete(codec);
        return false;
    }

    m_codec = codec;
    m_width = width;
    m_height = height;
    m_stride = width;
    m_sliceHeight = height;
    m_colorFormat = 21;
    m_ptsUs = 0;
    return true;
#else
    Q_UNUSED(width) Q_UNUSED(height)
    return false;
#endif
}

bool AndroidH264Decoder::decode(const QByteArray &annexB, int expectedW, int expectedH, QVideoFrame &outFrame)
{
#ifdef Q_OS_ANDROID
    if (annexB.isEmpty()) return false;
    if (!m_codec || (expectedW > 0 && expectedH > 0 && (expectedW != m_width || expectedH != m_height))) {
        if (!init(expectedW, expectedH)) return false;
    }

    auto *codec = static_cast<AMediaCodec *>(m_codec);
    const ssize_t inIdx = AMediaCodec_dequeueInputBuffer(codec, 8000);
    if (inIdx >= 0) {
        size_t bufSize = 0;
        uint8_t *inBuf = AMediaCodec_getInputBuffer(codec, static_cast<size_t>(inIdx), &bufSize);
        if (inBuf && bufSize >= static_cast<size_t>(annexB.size())) {
            std::memcpy(inBuf, annexB.constData(), static_cast<size_t>(annexB.size()));
            AMediaCodec_queueInputBuffer(codec, static_cast<size_t>(inIdx), 0,
                                         static_cast<size_t>(annexB.size()),
                                         static_cast<uint64_t>(m_ptsUs), 0);
            m_ptsUs += 16667;
        }
    }

    bool gotFrame = false;
    AMediaCodecBufferInfo info{};
    for (int i = 0; i < 4; ++i) {
        const ssize_t outIdx = AMediaCodec_dequeueOutputBuffer(codec, &info, 4000);
        if (outIdx == AMEDIACODEC_INFO_OUTPUT_FORMAT_CHANGED) {
            AMediaFormat *ofmt = AMediaCodec_getOutputFormat(codec);
            if (ofmt) {
                int32_t v = 0;
                if (AMediaFormat_getInt32(ofmt, AMEDIAFORMAT_KEY_STRIDE, &v) && v > 0) m_stride = v;
                if (AMediaFormat_getInt32(ofmt, "slice-height", &v) && v > 0) m_sliceHeight = v;
                if (AMediaFormat_getInt32(ofmt, AMEDIAFORMAT_KEY_COLOR_FORMAT, &v)) m_colorFormat = v;
                AMediaFormat_delete(ofmt);
            }
            continue;
        }
        if (outIdx < 0) break;

        size_t outSize = 0;
        uint8_t *outBuf = AMediaCodec_getOutputBuffer(codec, static_cast<size_t>(outIdx), &outSize);
        if (outBuf && info.size > 0) {
            const uint8_t *src = outBuf + info.offset;
            const int w = m_width;
            const int h = m_height;
            const int stride = qMax(w, m_stride);
            const int sliceH = qMax(h, m_sliceHeight);
            const int uvRows = h / 2;
            const bool isPlanar = (m_colorFormat == 19); // COLOR_FormatYUV420Planar (I420)

            QVideoFrame vf(QVideoFrameFormat(QSize(w, h),
                                             isPlanar ? QVideoFrameFormat::Format_YUV420P
                                                      : QVideoFrameFormat::Format_NV12));
            if (vf.map(QVideoFrame::WriteOnly)) {
                uchar *yDst = vf.bits(0);
                const int yDstStride = vf.bytesPerLine(0);
                for (int y = 0; y < h; ++y) {
                    std::memcpy(yDst + y * yDstStride, src + y * stride, static_cast<size_t>(w));
                }
                if (isPlanar) {
                    const int halfW = w / 2;
                    const int halfStride = stride / 2;
                    const uint8_t *uSrc = src + stride * sliceH;
                    const uint8_t *vSrc = uSrc + halfStride * (sliceH / 2);
                    uchar *uDst = vf.bits(1);
                    uchar *vDst = vf.bits(2);
                    const int uDstStride = vf.bytesPerLine(1);
                    const int vDstStride = vf.bytesPerLine(2);
                    for (int y = 0; y < uvRows; ++y) {
                        std::memcpy(uDst + y * uDstStride, uSrc + y * halfStride, static_cast<size_t>(halfW));
                        std::memcpy(vDst + y * vDstStride, vSrc + y * halfStride, static_cast<size_t>(halfW));
                    }
                } else {
                    const uint8_t *uvSrc = src + stride * sliceH;
                    uchar *uvDst = vf.bits(1);
                    const int uvDstStride = vf.bytesPerLine(1);
                    for (int y = 0; y < uvRows; ++y) {
                        std::memcpy(uvDst + y * uvDstStride, uvSrc + y * stride, static_cast<size_t>(w));
                    }
                }
                vf.unmap();
                outFrame = vf;
                gotFrame = true;
            }
        }
        AMediaCodec_releaseOutputBuffer(codec, static_cast<size_t>(outIdx), false);
    }
    return gotFrame;
#else
    Q_UNUSED(annexB) Q_UNUSED(expectedW) Q_UNUSED(expectedH) Q_UNUSED(outFrame)
    return false;
#endif
}

void AndroidH264Decoder::reset()
{
#ifdef Q_OS_ANDROID
    if (m_codec) {
        auto *codec = static_cast<AMediaCodec *>(m_codec);
        AMediaCodec_stop(codec);
        AMediaCodec_delete(codec);
        m_codec = nullptr;
    }
#endif
    m_width = 0;
    m_height = 0;
    m_stride = 0;
    m_sliceHeight = 0;
    m_colorFormat = 0;
    m_ptsUs = 0;
}

} // namespace landrop
