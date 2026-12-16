#pragma once

#include <QImage>
#include <QRect>

struct ID3D11Device;
struct ID3D11DeviceContext;
struct IDXGIOutputDuplication;
struct ID3D11Texture2D;

namespace landrop {

/// Low-overhead DXGI Desktop Duplication grabber for Windows (eliminates GDI BitBlt cursor flicker).
class DxgiScreenGrabber
{
public:
    DxgiScreenGrabber() = default;
    ~DxgiScreenGrabber();

    DxgiScreenGrabber(const DxgiScreenGrabber &) = delete;
    DxgiScreenGrabber &operator=(const DxgiScreenGrabber &) = delete;

    bool initForScreen(int screenX, int screenY);
    /// Captures the physical pixel rect (relative to the duplicated output) into ARGB32 QImage.
    /// Returns false only if DXGI failed/lost and caller should fall back to QScreen::grabWindow.
    /// When outDirtyRect is provided, it receives the hardware DWM dirty bounding rect (clamped to physicalRect).
    bool grabPhysicalRect(const QRect &physicalRect, QImage &outImage,
                          bool *outFrameChanged = nullptr, QRect *outDirtyRect = nullptr);
    void reset();

private:
    bool ensureStagingTexture(int width, int height);

    ID3D11Device *m_device = nullptr;
    ID3D11DeviceContext *m_context = nullptr;
    IDXGIOutputDuplication *m_dupl = nullptr;
    ID3D11Texture2D *m_staging = nullptr;
    int m_outputWidth = 0;
    int m_outputHeight = 0;
    int m_stagingWidth = 0;
    int m_stagingHeight = 0;
    QImage m_cachedFullFrame;
    bool m_hasCachedFrame = false;
};

} // namespace landrop
