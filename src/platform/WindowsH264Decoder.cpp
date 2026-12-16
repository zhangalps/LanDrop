#include "platform/WindowsH264Decoder.h"

#include <QDebug>
#include <QVideoFrameFormat>

#include <cstring>

#ifdef Q_OS_WIN
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <windows.h>
#include <objbase.h>
#include <mfapi.h>
#include <mferror.h>
#include <mfidl.h>
#include <mftransform.h>
#include <codecapi.h>
#include <wmcodecdsp.h>
#endif

namespace landrop {

WindowsH264Decoder::~WindowsH264Decoder()
{
    reset();
}

bool WindowsH264Decoder::isSupported()
{
#ifdef Q_OS_WIN
    return true;
#else
    return false;
#endif
}

bool WindowsH264Decoder::configureOutputNv12()
{
#ifdef Q_OS_WIN
    auto *mft = static_cast<IMFTransform *>(m_mft);
    if (!mft) return false;

    for (DWORD idx = 0; ; ++idx) {
        IMFMediaType *outType = nullptr;
        const HRESULT hr = mft->GetOutputAvailableType(0, idx, &outType);
        if (FAILED(hr) || !outType) break;

        GUID subType{};
        if (SUCCEEDED(outType->GetGUID(MF_MT_SUBTYPE, &subType)) && subType == MFVideoFormat_NV12) {
            const HRESULT shr = mft->SetOutputType(0, outType, 0);
            if (SUCCEEDED(shr)) {
                UINT32 w = 0, h = 0;
                if (SUCCEEDED(MFGetAttributeSize(outType, MF_MT_FRAME_SIZE, &w, &h)) && w > 0 && h > 0) {
                    m_width = static_cast<int>(w);
                    m_height = static_cast<int>(h);
                }
                UINT32 rawStride = 0;
                if (SUCCEEDED(outType->GetUINT32(MF_MT_DEFAULT_STRIDE, &rawStride)) && rawStride > 0) {
                    m_stride = static_cast<int>(static_cast<INT32>(rawStride));
                    if (m_stride < 0) m_stride = -m_stride;
                } else {
                    m_stride = m_width;
                }
                outType->Release();
                return true;
            }
        }
        outType->Release();
    }
    return false;
#else
    return false;
#endif
}

bool WindowsH264Decoder::init(int width, int height)
{
    reset();
#ifdef Q_OS_WIN
    const HRESULT coHr = CoInitializeEx(nullptr, COINIT_MULTITHREADED);
    m_comInit = SUCCEEDED(coHr);

    if (FAILED(MFStartup(MF_VERSION))) {
        reset();
        return false;
    }
    m_mfInit = true;

    IMFTransform *mft = nullptr;
    if (FAILED(CoCreateInstance(CLSID_CMSH264DecoderMFT, nullptr, CLSCTX_INPROC_SERVER,
                                IID_PPV_ARGS(&mft))) || !mft) {
        reset();
        return false;
    }
    m_mft = mft;

    IMFAttributes *attrs = nullptr;
    if (SUCCEEDED(mft->GetAttributes(&attrs)) && attrs) {
        attrs->SetUINT32(CODECAPI_AVLowLatencyMode, TRUE);
        attrs->Release();
    }

    IMFMediaType *inType = nullptr;
    if (FAILED(MFCreateMediaType(&inType)) || !inType) {
        reset();
        return false;
    }
    inType->SetGUID(MF_MT_MAJOR_TYPE, MFMediaType_Video);
    inType->SetGUID(MF_MT_SUBTYPE, MFVideoFormat_H264);
    if (width > 0 && height > 0) {
        MFSetAttributeSize(inType, MF_MT_FRAME_SIZE, static_cast<UINT32>(width), static_cast<UINT32>(height));
    }
    const HRESULT inHr = mft->SetInputType(0, inType, 0);
    inType->Release();
    if (FAILED(inHr)) {
        reset();
        return false;
    }

    m_width = width;
    m_height = height;
    m_stride = width;
    if (!configureOutputNv12()) {
        reset();
        return false;
    }

    mft->ProcessMessage(MFT_MESSAGE_NOTIFY_BEGIN_STREAMING, 0);
    mft->ProcessMessage(MFT_MESSAGE_NOTIFY_START_OF_STREAM, 0);
    m_ready = true;
    m_sampleTime = 0;
    qInfo() << "[RemoteH264] MediaFoundation decoder ready" << m_width << "x" << m_height << "stride=" << m_stride;
    return true;
#else
    Q_UNUSED(width) Q_UNUSED(height)
    return false;
#endif
}

bool WindowsH264Decoder::decode(const QByteArray &annexB, int expectedW, int expectedH, QVideoFrame &outFrame)
{
#ifdef Q_OS_WIN
    if (annexB.isEmpty()) return false;
    if (!m_ready) {
        if (!init(expectedW, expectedH)) return false;
    }

    auto *mft = static_cast<IMFTransform *>(m_mft);
    IMFSample *inSample = nullptr;
    IMFMediaBuffer *inBuf = nullptr;
    if (FAILED(MFCreateSample(&inSample)) || FAILED(MFCreateMemoryBuffer(static_cast<DWORD>(annexB.size()), &inBuf))) {
        if (inBuf) inBuf->Release();
        if (inSample) inSample->Release();
        return false;
    }

    BYTE *dst = nullptr;
    if (SUCCEEDED(inBuf->Lock(&dst, nullptr, nullptr))) {
        std::memcpy(dst, annexB.constData(), static_cast<size_t>(annexB.size()));
        inBuf->Unlock();
        inBuf->SetCurrentLength(static_cast<DWORD>(annexB.size()));
    }
    inSample->AddBuffer(inBuf);
    inSample->SetSampleTime(m_sampleTime);
    inSample->SetSampleDuration(166667); // ~60 FPS in 100ns units
    m_sampleTime += 166667;
    inBuf->Release();

    const HRESULT inHr = mft->ProcessInput(0, inSample, 0);
    inSample->Release();
    if (FAILED(inHr) && inHr != MF_E_NOTACCEPTING) {
        return false;
    }

    bool gotFrame = false;
    for (int attempt = 0; attempt < 4; ++attempt) {
        MFT_OUTPUT_STREAM_INFO streamInfo{};
        if (FAILED(mft->GetOutputStreamInfo(0, &streamInfo))) break;

        MFT_OUTPUT_DATA_BUFFER outData{};
        IMFSample *allocSample = nullptr;
        const bool mftProvides = (streamInfo.dwFlags & (MFT_OUTPUT_STREAM_PROVIDES_SAMPLES | MFT_OUTPUT_STREAM_CAN_PROVIDE_SAMPLES)) != 0;
        if (!mftProvides) {
            if (FAILED(MFCreateSample(&allocSample))) break;
            IMFMediaBuffer *outBuf = nullptr;
            const DWORD bufSize = qMax<DWORD>(streamInfo.cbSize, static_cast<DWORD>(qMax(1, m_stride) * qMax(1, m_height) * 3 / 2));
            if (FAILED(MFCreateMemoryBuffer(bufSize, &outBuf))) {
                allocSample->Release();
                break;
            }
            allocSample->AddBuffer(outBuf);
            outBuf->Release();
            outData.pSample = allocSample;
        }

        DWORD status = 0;
        const HRESULT outHr = mft->ProcessOutput(0, 1, &outData, &status);
        if (outData.pEvents) outData.pEvents->Release();

        if (outHr == MF_E_TRANSFORM_STREAM_CHANGE) {
            if (allocSample) allocSample->Release();
            if (!configureOutputNv12()) break;
            continue;
        }
        if (outHr == MF_E_TRANSFORM_NEED_MORE_INPUT || FAILED(outHr) || !outData.pSample) {
            if (allocSample) allocSample->Release();
            break;
        }

        IMFMediaBuffer *contig = nullptr;
        if (SUCCEEDED(outData.pSample->ConvertToContiguousBuffer(&contig)) && contig) {
            BYTE *src = nullptr;
            DWORD srcLen = 0;
            if (SUCCEEDED(contig->Lock(&src, nullptr, &srcLen)) && src) {
                const int w = (expectedW > 0 && expectedW <= m_width) ? expectedW : m_width;
                const int h = (expectedH > 0 && expectedH <= m_height) ? expectedH : m_height;
                const int srcStride = qMax(w, m_stride);
                const int uvRows = h / 2;
                const DWORD needed = static_cast<DWORD>(srcStride * (m_height + uvRows));

                if (w > 0 && h > 0 && srcLen >= needed) {
                    QVideoFrame vf(QVideoFrameFormat(QSize(w, h), QVideoFrameFormat::Format_NV12));
                    if (vf.map(QVideoFrame::WriteOnly)) {
                        uchar *yDst = vf.bits(0);
                        const int yDstStride = vf.bytesPerLine(0);
                        for (int y = 0; y < h; ++y) {
                            std::memcpy(yDst + y * yDstStride, src + y * srcStride, static_cast<size_t>(w));
                        }
                        const BYTE *uvSrc = src + srcStride * m_height;
                        uchar *uvDst = vf.bits(1);
                        const int uvDstStride = vf.bytesPerLine(1);
                        for (int y = 0; y < uvRows; ++y) {
                            std::memcpy(uvDst + y * uvDstStride, uvSrc + y * srcStride, static_cast<size_t>(w));
                        }
                        vf.unmap();
                        outFrame = vf;
                        gotFrame = true;
                    }
                }
                contig->Unlock();
            }
            contig->Release();
        }
        outData.pSample->Release();
    }
    return gotFrame;
#else
    Q_UNUSED(annexB) Q_UNUSED(expectedW) Q_UNUSED(expectedH) Q_UNUSED(outFrame)
    return false;
#endif
}

void WindowsH264Decoder::reset()
{
#ifdef Q_OS_WIN
    if (m_mft) {
        auto *mft = static_cast<IMFTransform *>(m_mft);
        mft->ProcessMessage(MFT_MESSAGE_COMMAND_FLUSH, 0);
        mft->Release();
        m_mft = nullptr;
    }
    if (m_mfInit) {
        MFShutdown();
        m_mfInit = false;
    }
    if (m_comInit) {
        CoUninitialize();
        m_comInit = false;
    }
#endif
    m_ready = false;
    m_width = 0;
    m_height = 0;
    m_stride = 0;
    m_sampleTime = 0;
}

} // namespace landrop
