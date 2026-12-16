#pragma once

#include <QByteArray>
#include <QVideoFrame>

namespace landrop {

/// Android NDK AMediaCodec hardware H.264 decoder outputting NV12/YUV420P QVideoFrames.
class AndroidH264Decoder
{
public:
    AndroidH264Decoder() = default;
    ~AndroidH264Decoder();

    AndroidH264Decoder(const AndroidH264Decoder &) = delete;
    AndroidH264Decoder &operator=(const AndroidH264Decoder &) = delete;

    static bool isSupported();
    bool init(int width, int height);
    bool decode(const QByteArray &annexB, int expectedW, int expectedH, QVideoFrame &outFrame);
    void reset();

private:
    void *m_codec = nullptr;
    int m_width = 0;
    int m_height = 0;
    int m_stride = 0;
    int m_sliceHeight = 0;
    int m_colorFormat = 0;
    long long m_ptsUs = 0;
};

} // namespace landrop
