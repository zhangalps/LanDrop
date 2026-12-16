#include "platform/WindowsInputInjector.h"

#include <QDebug>
#include <Qt>

#ifdef Q_OS_WIN
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include <algorithm>
#include <vector>
#endif

namespace landrop {

#ifdef Q_OS_WIN
namespace {

HWND s_pendingOwnNcHwnd = nullptr;
LRESULT s_pendingOwnNcHit = HTNOWHERE;
POINT s_dragStartCursor{0, 0};
RECT s_dragStartWinRect{0, 0, 0, 0};

bool isExtendedVk(WORD vk)
{
    switch (vk) {
    case VK_LEFT:
    case VK_UP:
    case VK_RIGHT:
    case VK_DOWN:
    case VK_PRIOR:
    case VK_NEXT:
    case VK_END:
    case VK_HOME:
    case VK_INSERT:
    case VK_DELETE:
    case VK_LWIN:
    case VK_RWIN:
        return true;
    default:
        return false;
    }
}

WORD qtKeyToWinVk(int qtKey)
{
    if (qtKey >= Qt::Key_A && qtKey <= Qt::Key_Z) return static_cast<WORD>(qtKey);
    if (qtKey >= Qt::Key_0 && qtKey <= Qt::Key_9) return static_cast<WORD>(qtKey);
    if (qtKey >= Qt::Key_F1 && qtKey <= Qt::Key_F12) return static_cast<WORD>(VK_F1 + (qtKey - Qt::Key_F1));

    switch (qtKey) {
    case Qt::Key_Backspace: return VK_BACK;
    case Qt::Key_Tab:       return VK_TAB;
    case Qt::Key_Return:
    case Qt::Key_Enter:     return VK_RETURN;
    case Qt::Key_Shift:     return VK_SHIFT;
    case Qt::Key_Control:   return VK_CONTROL;
    case Qt::Key_Alt:       return VK_MENU;
    case Qt::Key_Meta:      return VK_LWIN;
    case Qt::Key_CapsLock:  return VK_CAPITAL;
    case Qt::Key_Escape:    return VK_ESCAPE;
    case Qt::Key_Space:     return VK_SPACE;
    case Qt::Key_PageUp:    return VK_PRIOR;
    case Qt::Key_PageDown:  return VK_NEXT;
    case Qt::Key_End:       return VK_END;
    case Qt::Key_Home:      return VK_HOME;
    case Qt::Key_Left:      return VK_LEFT;
    case Qt::Key_Up:        return VK_UP;
    case Qt::Key_Right:     return VK_RIGHT;
    case Qt::Key_Down:      return VK_DOWN;
    case Qt::Key_Insert:    return VK_INSERT;
    case Qt::Key_Delete:    return VK_DELETE;
    case Qt::Key_Minus:
    case Qt::Key_Underscore:   return VK_OEM_MINUS;
    case Qt::Key_Equal:
    case Qt::Key_Plus:         return VK_OEM_PLUS;
    case Qt::Key_BracketLeft:
    case Qt::Key_BraceLeft:    return VK_OEM_4;
    case Qt::Key_BracketRight:
    case Qt::Key_BraceRight:   return VK_OEM_6;
    case Qt::Key_Backslash:
    case Qt::Key_Bar:          return VK_OEM_5;
    case Qt::Key_Semicolon:
    case Qt::Key_Colon:        return VK_OEM_1;
    case Qt::Key_Apostrophe:
    case Qt::Key_QuoteDbl:     return VK_OEM_7;
    case Qt::Key_Comma:
    case Qt::Key_Less:         return VK_OEM_COMMA;
    case Qt::Key_Period:
    case Qt::Key_Greater:      return VK_OEM_PERIOD;
    case Qt::Key_Slash:
    case Qt::Key_Question:     return VK_OEM_2;
    case Qt::Key_QuoteLeft:
    case Qt::Key_AsciiTilde:   return VK_OEM_3;
    case Qt::Key_Exclam:       return '1';
    case Qt::Key_At:           return '2';
    case Qt::Key_NumberSign:   return '3';
    case Qt::Key_Dollar:       return '4';
    case Qt::Key_Percent:      return '5';
    case Qt::Key_AsciiCircum:  return '6';
    case Qt::Key_Ampersand:    return '7';
    case Qt::Key_Asterisk:     return '8';
    case Qt::Key_ParenLeft:    return '9';
    case Qt::Key_ParenRight:   return '0';
    default: return 0;
    }
}

POINT moveCursorTo(float nx, float ny, const QRect &targetRect)
{
    const float cx = std::clamp(nx, 0.0f, 1.0f);
    const float cy = std::clamp(ny, 0.0f, 1.0f);
    const int px = targetRect.x() + static_cast<int>(cx * static_cast<float>(std::max(1, targetRect.width() - 1)));
    const int py = targetRect.y() + static_cast<int>(cy * static_cast<float>(std::max(1, targetRect.height() - 1)));
    SetCursorPos(px, py);
    return POINT{px, py};
}

bool isOwnNonClientHit(LRESULT ht)
{
    // Intercept EVERY non-client hit (titlebar, -/□/× buttons, sysmenu, borders, scrollbars)
    // so SendInput never triggers a synchronous Win32 modal tracking loop on our own GUI thread.
    return ht != HTCLIENT && ht != HTNOWHERE && ht != HTERROR && ht != HTTRANSPARENT;
}

void sendMouseButton(const RemoteInputEventData &ev, const QRect &rect, bool down)
{
    const POINT pt = moveCursorTo(ev.nx, ev.ny, rect);

    // Avoid Win32 modal tracking / sysmenu loop deadlock when remotely clicking our own window's
    // non-client area (- / □ / X / caption / borders / right-click sysmenu) on the host GUI thread.
    if (down) {
        s_pendingOwnNcHwnd = nullptr;
        s_pendingOwnNcHit = HTNOWHERE;
        HWND hitHwnd = WindowFromPoint(pt);
        DWORD pid = 0;
        if (hitHwnd) GetWindowThreadProcessId(hitHwnd, &pid);
        if (hitHwnd && pid == GetCurrentProcessId()) {
            HWND topHwnd = GetAncestor(hitHwnd, GA_ROOT);
            if (topHwnd) {
                const LRESULT ht = SendMessageW(topHwnd, WM_NCHITTEST, 0, MAKELPARAM(pt.x, pt.y));
                if (isOwnNonClientHit(ht)) {
                    if (ev.param1 == 1) {
                        s_pendingOwnNcHwnd = topHwnd;
                        s_pendingOwnNcHit = ht;
                        s_dragStartCursor = pt;
                        GetWindowRect(topHwnd, &s_dragStartWinRect);
                    }
                    qInfo() << "[RemoteInput] Intercepted own NC MouseDown btn=" << ev.param1 << "ht=" << ht;
                    return;
                }
            }
        }
    } else if (ev.param1 == 1 && s_pendingOwnNcHwnd) {
        HWND topHwnd = s_pendingOwnNcHwnd;
        const LRESULT origHt = s_pendingOwnNcHit;
        s_pendingOwnNcHwnd = nullptr;
        s_pendingOwnNcHit = HTNOWHERE;
        if (IsWindow(topHwnd)) {
            const LRESULT curHt = SendMessageW(topHwnd, WM_NCHITTEST, 0, MAKELPARAM(pt.x, pt.y));
            if (curHt == origHt) {
                if (origHt == HTMINBUTTON) {
                    PostMessageW(topHwnd, WM_SYSCOMMAND, SC_MINIMIZE, 0);
                } else if (origHt == HTMAXBUTTON) {
                    PostMessageW(topHwnd, WM_SYSCOMMAND, IsZoomed(topHwnd) ? SC_RESTORE : SC_MAXIMIZE, 0);
                } else if (origHt == HTCLOSE) {
                    PostMessageW(topHwnd, WM_CLOSE, 0, 0);
                }
            }
        }
        qInfo() << "[RemoteInput] Completed own NC MouseUp ht=" << origHt;
        return;
    } else if (ev.param1 != 1) {
        HWND hitHwnd = WindowFromPoint(pt);
        DWORD pid = 0;
        if (hitHwnd) GetWindowThreadProcessId(hitHwnd, &pid);
        if (hitHwnd && pid == GetCurrentProcessId()) {
            HWND topHwnd = GetAncestor(hitHwnd, GA_ROOT);
            if (topHwnd) {
                const LRESULT ht = SendMessageW(topHwnd, WM_NCHITTEST, 0, MAKELPARAM(pt.x, pt.y));
                if (isOwnNonClientHit(ht)) {
                    return;
                }
            }
        }
    }

    INPUT in{};
    in.type = INPUT_MOUSE;
    if (ev.param1 == 2) in.mi.dwFlags = down ? MOUSEEVENTF_RIGHTDOWN : MOUSEEVENTF_RIGHTUP;
    else if (ev.param1 == 3) in.mi.dwFlags = down ? MOUSEEVENTF_MIDDLEDOWN : MOUSEEVENTF_MIDDLEUP;
    else in.mi.dwFlags = down ? MOUSEEVENTF_LEFTDOWN : MOUSEEVENTF_LEFTUP;
    const UINT sent = SendInput(1, &in, sizeof(INPUT));
    qInfo() << "[RemoteInput] Mouse" << (down ? "Down" : "Up")
            << "btn=" << ev.param1 << "norm=" << ev.nx << ev.ny
            << "sent=" << sent << "err=" << (sent == 0 ? GetLastError() : 0);
}

} // namespace
#endif

void WindowsInputInjector::inject(const RemoteInputEventData &ev, const QRect &targetPhysicalRect)
{
#ifdef Q_OS_WIN
    if (targetPhysicalRect.width() <= 0 || targetPhysicalRect.height() <= 0) return;

    switch (ev.kind) {
    case RemoteInputKind::MouseMove: {
        const POINT pt = moveCursorTo(ev.nx, ev.ny, targetPhysicalRect);
        if (s_pendingOwnNcHwnd && s_pendingOwnNcHit == HTCAPTION && IsWindow(s_pendingOwnNcHwnd)) {
            const int nx = s_dragStartWinRect.left + (pt.x - s_dragStartCursor.x);
            const int ny = s_dragStartWinRect.top + (pt.y - s_dragStartCursor.y);
            SetWindowPos(s_pendingOwnNcHwnd, nullptr, nx, ny, 0, 0,
                         SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE);
        }
        break;
    }
    case RemoteInputKind::MouseDown:
        sendMouseButton(ev, targetPhysicalRect, true);
        break;
    case RemoteInputKind::MouseUp:
        sendMouseButton(ev, targetPhysicalRect, false);
        break;
    case RemoteInputKind::MouseWheel: {
        moveCursorTo(ev.nx, ev.ny, targetPhysicalRect);
        INPUT in{};
        in.type = INPUT_MOUSE;
        in.mi.dwFlags = MOUSEEVENTF_WHEEL;
        in.mi.mouseData = static_cast<DWORD>(ev.param2);
        SendInput(1, &in, sizeof(INPUT));
        break;
    }
    case RemoteInputKind::KeyDown:
    case RemoteInputKind::KeyUp: {
        const WORD vk = qtKeyToWinVk(ev.param1);
        if (vk != 0) {
            INPUT in{};
            in.type = INPUT_KEYBOARD;
            in.ki.wVk = vk;
            in.ki.wScan = static_cast<WORD>(MapVirtualKeyW(vk, MAPVK_VK_TO_VSC));
            DWORD flags = isExtendedVk(vk) ? KEYEVENTF_EXTENDEDKEY : 0;
            if (ev.kind == RemoteInputKind::KeyUp) flags |= KEYEVENTF_KEYUP;
            in.ki.dwFlags = flags;
            const UINT sent = SendInput(1, &in, sizeof(INPUT));
            if (ev.kind == RemoteInputKind::KeyDown) {
                qInfo() << "[RemoteInput] KeyDown qtKey=" << ev.param1 << "vk=" << vk
                        << "scan=" << in.ki.wScan << "sent=" << sent
                        << "err=" << (sent == 0 ? GetLastError() : 0);
            }
        } else if (ev.kind == RemoteInputKind::KeyDown && !ev.text.isEmpty()) {
            RemoteInputEventData txtEv;
            txtEv.kind = RemoteInputKind::TextInput;
            txtEv.text = ev.text;
            inject(txtEv, targetPhysicalRect);
        }
        break;
    }
    case RemoteInputKind::TextInput: {
        const auto utf16 = ev.text.toStdU16String();
        std::vector<INPUT> inputs;
        inputs.reserve(utf16.size() * 2);
        for (char16_t ch : utf16) {
            INPUT downIn{};
            INPUT upIn{};
            downIn.type = INPUT_KEYBOARD;
            upIn.type = INPUT_KEYBOARD;
            if (ch == u'\n' || ch == u'\r') {
                const WORD sc = static_cast<WORD>(MapVirtualKeyW(VK_RETURN, MAPVK_VK_TO_VSC));
                downIn.ki.wVk = VK_RETURN;
                downIn.ki.wScan = sc;
                upIn.ki.wVk = VK_RETURN;
                upIn.ki.wScan = sc;
                upIn.ki.dwFlags = KEYEVENTF_KEYUP;
            } else {
                downIn.ki.wScan = static_cast<WORD>(ch);
                downIn.ki.dwFlags = KEYEVENTF_UNICODE;
                upIn.ki.wScan = static_cast<WORD>(ch);
                upIn.ki.dwFlags = KEYEVENTF_UNICODE | KEYEVENTF_KEYUP;
            }
            inputs.push_back(downIn);
            inputs.push_back(upIn);
        }
        const UINT totalSent = inputs.empty()
            ? 0
            : SendInput(static_cast<UINT>(inputs.size()), inputs.data(), sizeof(INPUT));
        const DWORD lastErr = (totalSent < inputs.size()) ? GetLastError() : 0;
        wchar_t fgTitle[128]{};
        HWND fg = GetForegroundWindow();
        if (fg) GetWindowTextW(fg, fgTitle, 127);
        qInfo() << "[RemoteInput] TextInput len=" << utf16.size()
                << "sent=" << totalSent << "/" << inputs.size()
                << "err=" << lastErr << "fg=" << QString::fromWCharArray(fgTitle);
        break;
    }
    }
#else
    Q_UNUSED(ev)
    Q_UNUSED(targetPhysicalRect)
#endif
}

} // namespace landrop
