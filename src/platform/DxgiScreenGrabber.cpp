#include "platform/DxgiScreenGrabber.h"

#ifdef Q_OS_WIN
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <d3d11.h>
#include <dxgi1_2.h>
#include <cstring>
#endif

namespace landrop {

DxgiScreenGrabber::~DxgiScreenGrabber() { reset(); }

void DxgiScreenGrabber::reset()
{
#ifdef Q_OS_WIN
    if (m_staging) { m_staging->Release(); m_staging = nullptr; }
    if (m_dupl) { m_dupl->Release(); m_dupl = nullptr; }
    if (m_context) { m_context->Release(); m_context = nullptr; }
    if (m_device) { m_device->Release(); m_device = nullptr; }
#endif
    m_outputWidth = 0;
    m_outputHeight = 0;
    m_stagingWidth = 0;
    m_stagingHeight = 0;
    m_cachedFullFrame = QImage();
    m_hasCachedFrame = false;
}

bool DxgiScreenGrabber::initForScreen(int screenX, int screenY)
{
    reset();
#ifdef Q_OS_WIN
    IDXGIFactory1 *factory = nullptr;
    if (FAILED(CreateDXGIFactory1(__uuidof(IDXGIFactory1), reinterpret_cast<void **>(&factory)))) {
        return false;
    }

    IDXGIAdapter1 *chosenAdapter = nullptr;
    IDXGIOutput *chosenOutput = nullptr;
    DXGI_OUTPUT_DESC chosenDesc{};

    for (UINT ai = 0; ; ++ai) {
        IDXGIAdapter1 *adapter = nullptr;
        if (factory->EnumAdapters1(ai, &adapter) == DXGI_ERROR_NOT_FOUND) break;

        for (UINT oi = 0; ; ++oi) {
            IDXGIOutput *output = nullptr;
            if (adapter->EnumOutputs(oi, &output) == DXGI_ERROR_NOT_FOUND) break;

            DXGI_OUTPUT_DESC desc{};
            if (SUCCEEDED(output->GetDesc(&desc)) && desc.AttachedToDesktop) {
                const RECT &r = desc.DesktopCoordinates;
                const bool matches = (screenX >= r.left && screenX < r.right && screenY >= r.top && screenY < r.bottom);
                if (matches || !chosenOutput) {
                    if (chosenOutput) chosenOutput->Release();
                    if (chosenAdapter) chosenAdapter->Release();
                    chosenOutput = output;
                    chosenAdapter = adapter;
                    chosenAdapter->AddRef();
                    chosenDesc = desc;
                    if (matches) break;
                    continue;
                }
            }
            output->Release();
        }
        adapter->Release();
        if (chosenOutput && screenX >= chosenDesc.DesktopCoordinates.left &&
            screenX < chosenDesc.DesktopCoordinates.right &&
            screenY >= chosenDesc.DesktopCoordinates.top &&
            screenY < chosenDesc.DesktopCoordinates.bottom) {
            break;
        }
    }
    factory->Release();

    if (!chosenAdapter || !chosenOutput) {
        if (chosenOutput) chosenOutput->Release();
        if (chosenAdapter) chosenAdapter->Release();
        return false;
    }

    const D3D_FEATURE_LEVEL levels[] = { D3D_FEATURE_LEVEL_11_0, D3D_FEATURE_LEVEL_10_0 };
    HRESULT hr = D3D11CreateDevice(chosenAdapter, D3D_DRIVER_TYPE_UNKNOWN, nullptr, 0,
                                   levels, 2, D3D11_SDK_VERSION, &m_device, nullptr, &m_context);
    chosenAdapter->Release();
    if (FAILED(hr) || !m_device || !m_context) {
        chosenOutput->Release();
        reset();
        return false;
    }

    IDXGIOutput1 *output1 = nullptr;
    hr = chosenOutput->QueryInterface(__uuidof(IDXGIOutput1), reinterpret_cast<void **>(&output1));
    chosenOutput->Release();
    if (FAILED(hr) || !output1) {
        reset();
        return false;
    }

    hr = output1->DuplicateOutput(m_device, &m_dupl);
    output1->Release();
    if (FAILED(hr) || !m_dupl) {
        reset();
        return false;
    }

    m_outputWidth = chosenDesc.DesktopCoordinates.right - chosenDesc.DesktopCoordinates.left;
    m_outputHeight = chosenDesc.DesktopCoordinates.bottom - chosenDesc.DesktopCoordinates.top;
    return m_outputWidth > 0 && m_outputHeight > 0;
#else
    Q_UNUSED(screenX) Q_UNUSED(screenY)
    return false;
#endif
}

bool DxgiScreenGrabber::ensureStagingTexture(int width, int height)
{
#ifdef Q_OS_WIN
    if (m_staging && m_stagingWidth == width && m_stagingHeight == height) return true;
    if (m_staging) { m_staging->Release(); m_staging = nullptr; }

    D3D11_TEXTURE2D_DESC desc{};
    desc.Width = static_cast<UINT>(width);
    desc.Height = static_cast<UINT>(height);
    desc.MipLevels = 1;
    desc.ArraySize = 1;
    desc.Format = DXGI_FORMAT_B8G8R8A8_UNORM;
    desc.SampleDesc.Count = 1;
    desc.Usage = D3D11_USAGE_STAGING;
    desc.CPUAccessFlags = D3D11_CPU_ACCESS_READ;
    if (FAILED(m_device->CreateTexture2D(&desc, nullptr, &m_staging)) || !m_staging) {
        m_stagingWidth = 0;
        m_stagingHeight = 0;
        return false;
    }
    m_stagingWidth = width;
    m_stagingHeight = height;
    return true;
#else
    Q_UNUSED(width) Q_UNUSED(height)
    return false;
#endif
}

bool DxgiScreenGrabber::grabPhysicalRect(const QRect &physicalRect, QImage &outImage)
{
#ifdef Q_OS_WIN
    if (!m_dupl || !m_device || !m_context) return false;

    IDXGIResource *desktopRes = nullptr;
    DXGI_OUTDUPL_FRAME_INFO frameInfo{};
    const HRESULT hr = m_dupl->AcquireNextFrame(0, &frameInfo, &desktopRes);
    if (hr == DXGI_ERROR_WAIT_TIMEOUT) {
        if (!m_hasCachedFrame) return false;
        const QRect clamped = physicalRect.intersected(QRect(0, 0, m_cachedFullFrame.width(), m_cachedFullFrame.height()));
        if (clamped.isEmpty()) return false;
        outImage = m_cachedFullFrame.copy(clamped);
        return true;
    }
    if (FAILED(hr) || !desktopRes) {
        if (hr == DXGI_ERROR_ACCESS_LOST) reset();
        return false;
    }

    ID3D11Texture2D *desktopTex = nullptr;
    const HRESULT qhr = desktopRes->QueryInterface(__uuidof(ID3D11Texture2D), reinterpret_cast<void **>(&desktopTex));
    desktopRes->Release();
    if (FAILED(qhr) || !desktopTex) {
        m_dupl->ReleaseFrame();
        return false;
    }

    D3D11_TEXTURE2D_DESC texDesc{};
    desktopTex->GetDesc(&texDesc);
    const int texW = static_cast<int>(texDesc.Width);
    const int texH = static_cast<int>(texDesc.Height);
    bool ok = false;

    if (ensureStagingTexture(texW, texH)) {
        m_context->CopyResource(m_staging, desktopTex);
        D3D11_MAPPED_SUBRESOURCE mapped{};
        if (SUCCEEDED(m_context->Map(m_staging, 0, D3D11_MAP_READ, 0, &mapped))) {
            if (m_cachedFullFrame.size() != QSize(texW, texH) ||
                m_cachedFullFrame.format() != QImage::Format_ARGB32) {
                m_cachedFullFrame = QImage(texW, texH, QImage::Format_ARGB32);
            }
            const int rowBytes = texW * 4;
            for (int y = 0; y < texH; ++y) {
                std::memcpy(m_cachedFullFrame.scanLine(y),
                            static_cast<const char *>(mapped.pData) + y * mapped.RowPitch,
                            static_cast<size_t>(rowBytes));
            }
            m_context->Unmap(m_staging, 0);
            m_hasCachedFrame = true;
            const QRect clamped = physicalRect.intersected(QRect(0, 0, texW, texH));
            if (!clamped.isEmpty()) {
                outImage = m_cachedFullFrame.copy(clamped);
                ok = true;
            }
        }
    }

    desktopTex->Release();
    m_dupl->ReleaseFrame();
    return ok;
#else
    Q_UNUSED(physicalRect) Q_UNUSED(outImage)
    return false;
#endif
}

} // namespace landrop
