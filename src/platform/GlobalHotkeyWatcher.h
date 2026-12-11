#pragma once

#include <QAbstractNativeEventFilter>
#include <QObject>
#include <QString>

namespace landrop {

/// Listens for customizable global Windows hotkeys for screenshot capture and selection translation.
class GlobalHotkeyWatcher : public QObject, public QAbstractNativeEventFilter
{
    Q_OBJECT

public:
    struct HotkeySlot {
        int id = 0;
        QString label;
        QString shortcut;
        bool enabled = false;
        bool registered = false;
        unsigned int modifiers = 0;
        unsigned int vk = 0;
    };

    explicit GlobalHotkeyWatcher(QObject *parent = nullptr);
    ~GlobalHotkeyWatcher() override;

    void setTranslateConfig(bool enabled, const QString &shortcut);
    void setScreenshotConfig(bool enabled, const QString &shortcut);

    bool nativeEventFilter(const QByteArray &eventType, void *message, qintptr *result) override;

signals:
    void selectionCaptured(const QString &text);
    void screenshotRequested();
    void registrationFailed(const QString &message);

private:
    void syncSlot(HotkeySlot &slot, bool enabled, const QString &shortcut);
    void unregisterSlot(HotkeySlot &slot);
    void ensureFilterState();
    void triggerSelectionCopy(unsigned int modifiers, unsigned int vk);

    HotkeySlot m_translateSlot;
    HotkeySlot m_screenshotSlot;
    bool m_filterInstalled = false;
};

} // namespace landrop
