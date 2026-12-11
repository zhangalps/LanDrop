#pragma once

#include <QObject>
#include <QString>

#ifdef Q_OS_WIN
struct HWND__;
struct HICON__;
#endif

namespace landrop {

/// Native Windows system tray icon using Shell_NotifyIconW (no QtWidgets dependency).
class WindowsTrayIcon : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool supported READ isSupported CONSTANT)

public:
    explicit WindowsTrayIcon(QObject *parent = nullptr);
    ~WindowsTrayIcon() override;

    static bool isSupported();

    Q_INVOKABLE void showBalloonOnce(const QString &title, const QString &message);

signals:
    void showMainWindowRequested();
    void screenshotRequested();
    void translateRequested();
    void quitRequested();

private:
#ifdef Q_OS_WIN
    void initTray();
    void destroyTray();
    void registerIcon();
    void showContextMenu();

    static qintptr __stdcall windowProc(HWND__ *hwnd, unsigned int msg, quintptr wParam, qintptr lParam);

    HWND__ *m_hwnd = nullptr;
    HICON__ *m_hicon = nullptr;
    unsigned int m_taskbarCreatedMsg = 0;
    bool m_added = false;
    bool m_balloonShown = false;
#endif
};

} // namespace landrop
