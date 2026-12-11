#include "platform/WindowsTrayIcon.h"

#ifdef Q_OS_WIN
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <windows.h>
#include <shellapi.h>
#include <QImage>
#endif

namespace landrop {

namespace {
#ifdef Q_OS_WIN
constexpr UINT kTrayCallbackMsg = WM_APP + 1;
constexpr UINT kTrayIconId = 1;
constexpr UINT kCmdShow = 1001;
constexpr UINT kCmdScreenshot = 1002;
constexpr UINT kCmdTranslate = 1003;
constexpr UINT kCmdQuit = 1004;
constexpr wchar_t kWndClassName[] = L"LanoraTrayMessageWindow";
#endif
} // namespace

WindowsTrayIcon::WindowsTrayIcon(QObject *parent)
    : QObject(parent)
{
#ifdef Q_OS_WIN
    initTray();
#endif
}

WindowsTrayIcon::~WindowsTrayIcon()
{
#ifdef Q_OS_WIN
    destroyTray();
#endif
}

bool WindowsTrayIcon::isSupported()
{
#ifdef Q_OS_WIN
    return true;
#else
    return false;
#endif
}

void WindowsTrayIcon::showBalloonOnce(const QString &title, const QString &message)
{
#ifdef Q_OS_WIN
    if (m_balloonShown || !m_added || !m_hwnd) return;
    m_balloonShown = true;

    NOTIFYICONDATAW nid{};
    nid.cbSize = sizeof(NOTIFYICONDATAW);
    nid.hWnd = m_hwnd;
    nid.uID = kTrayIconId;
    nid.uFlags = NIF_INFO;
    nid.dwInfoFlags = NIIF_INFO | NIIF_NOSOUND;
    wcsncpy_s(nid.szInfoTitle, reinterpret_cast<const wchar_t *>(title.utf16()), _TRUNCATE);
    wcsncpy_s(nid.szInfo, reinterpret_cast<const wchar_t *>(message.utf16()), _TRUNCATE);
    Shell_NotifyIconW(NIM_MODIFY, &nid);
#else
    Q_UNUSED(title)
    Q_UNUSED(message)
#endif
}

#ifdef Q_OS_WIN

void WindowsTrayIcon::initTray()
{
    HINSTANCE hInst = GetModuleHandleW(nullptr);
    WNDCLASSEXW wc{};
    wc.cbSize = sizeof(WNDCLASSEXW);
    wc.lpfnWndProc = reinterpret_cast<WNDPROC>(&WindowsTrayIcon::windowProc);
    wc.hInstance = hInst;
    wc.lpszClassName = kWndClassName;
    RegisterClassExW(&wc);

    // Top-level invisible message window receives both WM_TRAYICON and TaskbarCreated.
    m_hwnd = CreateWindowExW(0, kWndClassName, L"LanoraTray", 0,
                             0, 0, 0, 0, nullptr, nullptr, hInst, this);
    if (!m_hwnd) return;

    m_taskbarCreatedMsg = RegisterWindowMessageW(L"TaskbarCreated");

    const QImage iconImg(QStringLiteral(":/icons/landrop.png"));
    if (!iconImg.isNull()) {
        m_hicon = iconImg.scaled(32, 32, Qt::KeepAspectRatio, Qt::SmoothTransformation).toHICON();
    }
    if (!m_hicon) {
        m_hicon = LoadIconW(nullptr, IDI_APPLICATION);
    }
    registerIcon();
}

void WindowsTrayIcon::registerIcon()
{
    if (!m_hwnd) return;
    NOTIFYICONDATAW nid{};
    nid.cbSize = sizeof(NOTIFYICONDATAW);
    nid.hWnd = m_hwnd;
    nid.uID = kTrayIconId;
    nid.uFlags = NIF_MESSAGE | NIF_ICON | NIF_TIP;
    nid.uCallbackMessage = kTrayCallbackMsg;
    nid.hIcon = m_hicon;
    wcsncpy_s(nid.szTip, L"Lanora", _TRUNCATE);
    m_added = Shell_NotifyIconW(NIM_ADD, &nid) != FALSE;
}

void WindowsTrayIcon::destroyTray()
{
    if (m_added && m_hwnd) {
        NOTIFYICONDATAW nid{};
        nid.cbSize = sizeof(NOTIFYICONDATAW);
        nid.hWnd = m_hwnd;
        nid.uID = kTrayIconId;
        Shell_NotifyIconW(NIM_DELETE, &nid);
        m_added = false;
    }
    if (m_hwnd) {
        DestroyWindow(m_hwnd);
        m_hwnd = nullptr;
    }
    if (m_hicon) {
        DestroyIcon(m_hicon);
        m_hicon = nullptr;
    }
}

void WindowsTrayIcon::showContextMenu()
{
    if (!m_hwnd) return;
    HMENU menu = CreatePopupMenu();
    if (!menu) return;

    AppendMenuW(menu, MF_STRING, kCmdShow, L"\u663E\u793A\u4E3B\u754C\u9762");
    AppendMenuW(menu, MF_STRING, kCmdScreenshot, L"\u533A\u57DF\u622A\u56FE / OCR");
    AppendMenuW(menu, MF_STRING, kCmdTranslate, L"\u672C\u5730\u7FFB\u8BD1");
    AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
    AppendMenuW(menu, MF_STRING, kCmdQuit, L"\u9000\u51FA Lanora");

    POINT pt{};
    GetCursorPos(&pt);
    SetForegroundWindow(m_hwnd);
    const UINT cmd = TrackPopupMenu(menu,
                                    TPM_RETURNCMD | TPM_RIGHTBUTTON | TPM_NONOTIFY,
                                    pt.x, pt.y, 0, m_hwnd, nullptr);
    PostMessageW(m_hwnd, WM_NULL, 0, 0);
    DestroyMenu(menu);

    switch (cmd) {
    case kCmdShow:
        emit showMainWindowRequested();
        break;
    case kCmdScreenshot:
        emit screenshotRequested();
        break;
    case kCmdTranslate:
        emit translateRequested();
        break;
    case kCmdQuit:
        emit quitRequested();
        break;
    default:
        break;
    }
}

qintptr __stdcall WindowsTrayIcon::windowProc(HWND__ *hwnd, unsigned int msg, quintptr wParam, qintptr lParam)
{
    if (msg == WM_NCCREATE) {
        const auto *cs = reinterpret_cast<const CREATESTRUCTW *>(lParam);
        SetWindowLongPtrW(hwnd, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(cs->lpCreateParams));
        return TRUE;
    }
    auto *self = reinterpret_cast<WindowsTrayIcon *>(GetWindowLongPtrW(hwnd, GWLP_USERDATA));
    if (self) {
        if (msg == kTrayCallbackMsg) {
            const UINT event = LOWORD(lParam);
            if (event == WM_LBUTTONUP || event == WM_LBUTTONDBLCLK) {
                emit self->showMainWindowRequested();
                return 0;
            }
            if (event == WM_RBUTTONUP || event == WM_CONTEXTMENU) {
                self->showContextMenu();
                return 0;
            }
        } else if (self->m_taskbarCreatedMsg != 0 && msg == self->m_taskbarCreatedMsg) {
            self->registerIcon();
            return 0;
        }
    }
    return DefWindowProcW(hwnd, msg, wParam, lParam);
}

#endif // Q_OS_WIN

} // namespace landrop
