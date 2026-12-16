#pragma once

#include "platform/AndroidNetworkBridge.h"
#include "platform/WindowsScreenCapture.h"

#include <QList>
#include <QObject>
#include <QString>
#include <QUrl>
#include <QVariantMap>

namespace landrop {

struct PreparedFile {
    QString readablePath;
    QString displayName;
    qint64 fileSize = -1;
    bool isTemporary = false;
};

class AndroidHelper : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool isWindows READ isWindows CONSTANT)
    Q_PROPERTY(bool isAndroid READ isAndroid CONSTANT)
    Q_PROPERTY(QString themeMode READ themeMode WRITE setThemeMode NOTIFY themeModeChanged)

public:
    explicit AndroidHelper(QObject *parent = nullptr);
    ~AndroidHelper() override;

    void acquireMulticastLock();
    void releaseMulticastLock();
    void startKeepAliveService();
    void stopKeepAliveService();
    void requestLocalNetworkPermission();

    static QString localDeviceName();
    static QString localIpAddress();
    static QString localIpAddress(const QString &preferredInterfaceId);
    static QVariantList availableNetworkInterfaces();
    static QString androidWifiBroadcastAddress();
    static QString platformName();
    static QString downloadDirectory();
    static QString toOpenablePath(const QUrl &url);
    static QString resolveFileDisplayName(const QUrl &url);
    static PreparedFile prepareReadableFile(const QUrl &url);
    static QString exportToPublicStorage(const QString &localPath,
                                         const QString &fileName,
                                         const QString &mediaKind);

    static bool isWindows();
    static bool isAndroid();
    static QString themeMode();
    Q_INVOKABLE void setThemeMode(const QString &mode);

    Q_INVOKABLE void pickFiles();
    Q_INVOKABLE static void copyToClipboard(const QString &text);
    Q_INVOKABLE static QString clipboardText();
    Q_INVOKABLE static bool hasClipboardImage();
    Q_INVOKABLE static QList<QUrl> saveClipboardImagesToTemp();
    Q_INVOKABLE static bool copyImageToClipboard(const QString &pathOrUrl);
    Q_INVOKABLE static bool openFile(const QString &path, const QString &mediaKind = QStringLiteral("file"));
    Q_INVOKABLE static bool revealInFolder(const QString &path);
    Q_INVOKABLE static QString saveToPublicStorage(const QString &localPath,
                                                   const QString &fileName,
                                                   const QString &mediaKind);
    Q_INVOKABLE static void setWindowTransitionsDisabled(QWindow *window, bool disabled);
    Q_INVOKABLE static void setQuitOnLastWindowClosed(bool quit);
    Q_INVOKABLE static void setScreenLandscape(bool landscape);
    Q_INVOKABLE QVariantMap captureScreenSnapshot();
    const QImage &lastSnapshotImage() const { return m_screenCapture.lastSnapshotImage(); }
    Q_INVOKABLE QUrl cropScreenshot(const QString &sourcePath,
                                    qreal x,
                                    qreal y,
                                    qreal width,
                                    qreal height,
                                    qreal dpr) const;
    Q_INVOKABLE void recognizeImageText(const QString &imagePath);

signals:
    void filesPicked(const QList<QUrl> &urls);
    void themeModeChanged();
    void ocrCompleted(bool success, const QString &text, const QString &error);

private:
    AndroidNetworkBridge m_networkBridge;
    WindowsScreenCapture m_screenCapture;
};

} // namespace landrop
