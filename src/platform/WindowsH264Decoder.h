#pragma once

#include <QByteArray>
#include <QVideoFrame>

namespace landrop {

/// Windows MediaFoundation low-latency H.264 decoder outputting NV12 QVideoFrames directly.
class WindowsH264Decoder
{
public:
    WindowsH264Decoder() = default;
    ~WindowsH264Decoder();

    WindowsH264Decoder(const WindowsH264Decoder &) = delete;
    WindowsH264Decoder &operator=(const WindowsH264Decoder &) = delete;

    static bool isSupported();
    bool init(int width, int height);
    bool decode(const QByteArray &annexB, int expectedW, int expectedH, QVideoFrame &outFrame);
    void reset();

private:
    bool configureOutputNv12();

    void *m_mft = nullptr;
    bool m_comInit = false;
    bool m_mfInit = false;
    bool m_ready = false;
    int m_width = 0;
    int m_height = 0;
    int m_stride = 0;
    long long m_sampleTime = 0;
};

} // namespace landrop
