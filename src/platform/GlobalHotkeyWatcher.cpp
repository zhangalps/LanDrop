#include "platform/GlobalHotkeyWatcher.h"

#include <QClipboard>
#include <QCoreApplication>
#include <QGuiApplication>
#include <QTimer>
#include <QVector>

#ifdef Q_OS_WIN
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <windows.h>
#endif

namespace landrop {

namespace {

constexpr int kTranslateHotkeyId = 0x4C4E;   // 'LN'
constexpr int kScreenshotHotkeyId = 0x4C4F;  // 'LO'

#ifdef Q_OS_WIN
bool parseKeyToken(const QString &token, unsigned int &vkOut)
{
    const QString upper = token.trimmed().toUpper();
    if (upper.size() == 1) {
        const QChar ch = upper.at(0);
        if (ch >= QLatin1Char('A') && ch <= QLatin1Char('Z')) {
            vkOut = static_cast<unsigned int>(ch.unicode());
            return true;
        }
        if (ch >= QLatin1Char('0') && ch <= QLatin1Char('9')) {
            vkOut = static_cast<unsigned int>(ch.unicode());
            return true;
        }
    }
    if (upper.startsWith(QLatin1Char('F')) && upper.size() <= 3) {
        bool ok = false;
        const int fn = upper.mid(1).toInt(&ok);
        if (ok && fn >= 1 && fn <= 12) {
            vkOut = static_cast<unsigned int>(VK_F1 + fn - 1);
            return true;
        }
    }
    static const struct {
        const char *name;
        unsigned int vk;
    } kNamedKeys[] = {
        {"SPACE", VK_SPACE},
        {"TAB", VK_TAB},
        {"RETURN", VK_RETURN},
        {"ENTER", VK_RETURN},
        {"INSERT", VK_INSERT},
        {"DEL", VK_DELETE},
        {"DELETE", VK_DELETE},
        {"HOME", VK_HOME},
        {"END", VK_END},
        {"PAGEUP", VK_PRIOR},
        {"PGUP", VK_PRIOR},
        {"PAGEDOWN", VK_NEXT},
        {"PGDOWN", VK_NEXT},
        {"UP", VK_UP},
        {"DOWN", VK_DOWN},
        {"LEFT", VK_LEFT},
        {"RIGHT", VK_RIGHT},
        {"PRINT", VK_SNAPSHOT},
        {"PRTSC", VK_SNAPSHOT},
        {"`", VK_OEM_3},
        {"-", VK_OEM_MINUS},
        {"=", VK_OEM_PLUS},
        {"[", VK_OEM_4},
        {"]", VK_OEM_6},
        {";", VK_OEM_1},
        {"'", VK_OEM_7},
        {",", VK_OEM_COMMA},
        {".", VK_OEM_PERIOD},
        {"/", VK_OEM_2},
        {"\\", VK_OEM_5},
    };
    for (const auto &entry : kNamedKeys) {
        if (upper == QLatin1String(entry.name)) {
            vkOut = entry.vk;
            return true;
        }
    }
    return false;
}

bool parseWinShortcut(const QString &shortcut, unsigned int &modsOut, unsigned int &vkOut)
{
    const QStringList parts = shortcut.split(QLatin1Char('+'), Qt::SkipEmptyParts);
    if (parts.isEmpty()) return false;

    unsigned int mods = 0;
    unsigned int vk = 0;
    for (int i = 0; i < parts.size(); ++i) {
        const QString part = parts.at(i).trimmed();
        const QString lower = part.toLower();
        if (i < parts.size() - 1) {
            if (lower == QLatin1String("ctrl") || lower == QLatin1String("control")) mods |= MOD_CONTROL;
            else if (lower == QLatin1String("alt")) mods |= MOD_ALT;
            else if (lower == QLatin1String("shift")) mods |= MOD_SHIFT;
            else if (lower == QLatin1String("win") || lower == QLatin1String("meta")) mods |= MOD_WIN;
            else return false;
        } else {
            if (!parseKeyToken(part, vk)) return false;
        }
    }
    const bool isFunctionKey = (vk >= VK_F1 && vk <= VK_F12) || (vk == VK_SNAPSHOT);
    if (mods == 0 && !isFunctionKey) return false;
    modsOut = mods;
    vkOut = vk;
    return true;
}
#endif

} // namespace

GlobalHotkeyWatcher::GlobalHotkeyWatcher(QObject *parent)
    : QObject(parent)
{
    m_translateSlot.id = kTranslateHotkeyId;
    m_translateSlot.label = QStringLiteral("划词翻译");
    m_screenshotSlot.id = kScreenshotHotkeyId;
    m_screenshotSlot.label = QStringLiteral("区域截图");
}

GlobalHotkeyWatcher::~GlobalHotkeyWatcher()
{
    unregisterSlot(m_translateSlot);
    unregisterSlot(m_screenshotSlot);
    ensureFilterState();
}

void GlobalHotkeyWatcher::setTranslateConfig(bool enabled, const QString &shortcut)
{
    syncSlot(m_translateSlot, enabled, shortcut);
}

void GlobalHotkeyWatcher::setScreenshotConfig(bool enabled, const QString &shortcut)
{
    syncSlot(m_screenshotSlot, enabled, shortcut);
}

void GlobalHotkeyWatcher::unregisterSlot(HotkeySlot &slot)
{
#ifdef Q_OS_WIN
    if (slot.registered) {
        UnregisterHotKey(nullptr, slot.id);
        slot.registered = false;
    }
#else
    Q_UNUSED(slot)
#endif
}

void GlobalHotkeyWatcher::ensureFilterState()
{
#ifdef Q_OS_WIN
    const bool needFilter = m_translateSlot.registered || m_screenshotSlot.registered;
    if (needFilter && !m_filterInstalled && QCoreApplication::instance()) {
        QCoreApplication::instance()->installNativeEventFilter(this);
        m_filterInstalled = true;
    } else if (!needFilter && m_filterInstalled && QCoreApplication::instance()) {
        QCoreApplication::instance()->removeNativeEventFilter(this);
        m_filterInstalled = false;
    }
#endif
}

void GlobalHotkeyWatcher::syncSlot(HotkeySlot &slot, bool enabled, const QString &shortcut)
{
    const QString clean = shortcut.trimmed();
    if (slot.enabled == enabled && slot.shortcut == clean && (!enabled || slot.registered)) {
        return;
    }
    unregisterSlot(slot);
    slot.enabled = enabled;
    slot.shortcut = clean;
    slot.modifiers = 0;
    slot.vk = 0;

#ifdef Q_OS_WIN
    if (enabled && !clean.isEmpty()) {
        unsigned int mods = 0;
        unsigned int vk = 0;
        if (!parseWinShortcut(clean, mods, vk)) {
            emit registrationFailed(QStringLiteral("%1快捷键格式无效: %2").arg(slot.label, clean));
        } else {
            slot.modifiers = mods;
            slot.vk = vk;
            slot.registered = RegisterHotKey(nullptr, slot.id, mods, vk) != 0;
            if (!slot.registered) {
                emit registrationFailed(QStringLiteral("%1快捷键 %2 已被其他程序占用，请更换组合").arg(slot.label, clean));
            }
        }
    }
#endif
    ensureFilterState();
}

bool GlobalHotkeyWatcher::nativeEventFilter(const QByteArray &eventType, void *message, qintptr *result)
{
    Q_UNUSED(result)
#ifdef Q_OS_WIN
    if (eventType == "windows_generic_MSG") {
        MSG *msg = static_cast<MSG *>(message);
        if (msg && msg->message == WM_HOTKEY) {
            const int id = static_cast<int>(msg->wParam);
            if (id == m_translateSlot.id && m_translateSlot.enabled) {
                triggerSelectionCopy(m_translateSlot.modifiers, m_translateSlot.vk);
                return true;
            }
            if (id == m_screenshotSlot.id && m_screenshotSlot.enabled) {
                emit screenshotRequested();
                return true;
            }
        }
    }
#else
    Q_UNUSED(eventType) Q_UNUSED(message)
#endif
    return false;
}

void GlobalHotkeyWatcher::triggerSelectionCopy(unsigned int modifiers, unsigned int vk)
{
#ifdef Q_OS_WIN
    QVector<INPUT> inputs;
    auto pushKey = [&inputs](WORD key, DWORD flags) {
        INPUT in{};
        in.type = INPUT_KEYBOARD;
        in.ki.wVk = key;
        in.ki.dwFlags = flags;
        inputs.append(in);
    };

    if (modifiers & MOD_ALT) pushKey(VK_MENU, KEYEVENTF_KEYUP);
    if (modifiers & MOD_SHIFT) pushKey(VK_SHIFT, KEYEVENTF_KEYUP);
    if (modifiers & MOD_WIN) pushKey(VK_LWIN, KEYEVENTF_KEYUP);
    if (modifiers & MOD_CONTROL) pushKey(VK_CONTROL, KEYEVENTF_KEYUP);
    if (vk != 0) pushKey(static_cast<WORD>(vk), KEYEVENTF_KEYUP);

    pushKey(VK_CONTROL, 0);
    pushKey('C', 0);
    pushKey('C', KEYEVENTF_KEYUP);
    pushKey(VK_CONTROL, KEYEVENTF_KEYUP);

    SendInput(static_cast<UINT>(inputs.size()), inputs.data(), sizeof(INPUT));

    QTimer::singleShot(140, this, [this]() {
        if (const QClipboard *cb = QGuiApplication::clipboard()) {
            const QString txt = cb->text().trimmed();
            if (!txt.isEmpty()) emit selectionCaptured(txt);
        }
    });
#else
    Q_UNUSED(modifiers) Q_UNUSED(vk)
#endif
}

} // namespace landrop
