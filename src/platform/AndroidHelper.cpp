#include "platform/AndroidHelper.h"
#include "platform/AndroidIntentBridge.h"
#include "platform/AndroidStorageBridge.h"
#include "platform/ClipboardBridge.h"

#include <QClipboard>
#include <QDesktopServices>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QHostAddress>
#include <QMetaObject>
#include <QNetworkAddressEntry>
#include <QNetworkInterface>
#include <QProcess>
#include <QSettings>
#include <QStandardPaths>
#include <QSysInfo>
#include <QUuid>

#include <algorithm>

#ifdef Q_OS_ANDROID
#include <QCoreApplication>
#include <QJniEnvironment>
#include <QJniObject>
#endif

namespace landrop {

namespace {

bool isPrivateLanIpv4(const QHostAddress &addr)
{
    bool ok = false;
    const quint32 ip = addr.toIPv4Address(&ok);
    if (!ok) return false;
    const quint8 a = static_cast<quint8>((ip >> 24) & 0xFFU);
    const quint8 b = static_cast<quint8>((ip >> 16) & 0xFFU);
    return (a == 192 && b == 168) || (a == 10) || (a == 172 && b >= 16 && b <= 31);
}

bool isVirtualInterface(const QNetworkInterface &iface)
{
    const QString name = (iface.humanReadableName() + QLatin1Char(' ') + iface.name()).toLower();
    static const QStringList kVirtualKeywords = {
        QStringLiteral("vethernet"), QStringLiteral("wsl"), QStringLiteral("hyper-v"),
        QStringLiteral("vmware"), QStringLiteral("virtualbox"), QStringLiteral("vbox"),
        QStringLiteral("docker"), QStringLiteral("virbr"), QStringLiteral("tun"),
        QStringLiteral("tap"), QStringLiteral("vpn"), QStringLiteral("bluetooth"),
        QStringLiteral("loopback"), QStringLiteral("npcap"), QStringLiteral("virtual")
    };
    for (const QString &kw : kVirtualKeywords) {
        if (name.contains(kw)) return true;
    }
    return false;
}

bool isWifiInterface(const QNetworkInterface &iface)
{
    if (iface.type() == QNetworkInterface::Wifi) return true;
    const QString name = (iface.humanReadableName() + QLatin1Char(' ') + iface.name()).toLower();
    static const QStringList kWifiKeywords = {
        QStringLiteral("wi-fi"), QStringLiteral("wifi"), QStringLiteral("wlan"),
        QStringLiteral("wireless"), QStringLiteral("无线")
    };
    for (const QString &kw : kWifiKeywords) {
        if (name.contains(kw)) return true;
    }
    return false;
}

QString tryWritableLanDropDir(const QString &base)
{
    if (base.isEmpty()) return {};
    const QString target = QDir(base).filePath(QStringLiteral("Lanora"));
    QDir dir(target);
    if (!dir.exists() && !dir.mkpath(QStringLiteral("."))) return {};

    QFile probe(dir.filePath(QStringLiteral(".landrop_write_probe")));
    if (probe.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        probe.close();
        probe.remove();
        return target;
    }
    return {};
}

} // namespace

AndroidHelper::AndroidHelper(QObject *parent)
    : QObject(parent)
    , m_screenCapture(this)
{
    connect(&m_screenCapture, &WindowsScreenCapture::ocrCompleted,
            this, &AndroidHelper::ocrCompleted);
}

AndroidHelper::~AndroidHelper()
{
    releaseMulticastLock();
}

void AndroidHelper::acquireMulticastLock() { m_networkBridge.acquireLocks(); }
void AndroidHelper::releaseMulticastLock() { m_networkBridge.releaseLocks(); }
void AndroidHelper::startKeepAliveService() { AndroidNetworkBridge::startKeepAliveService(); }
void AndroidHelper::stopKeepAliveService() { AndroidNetworkBridge::stopKeepAliveService(); }
void AndroidHelper::requestLocalNetworkPermission() { AndroidNetworkBridge::requestRuntimePermissions(); }

QString AndroidHelper::localDeviceName()
{
    const QString model = AndroidNetworkBridge::deviceModelName();
    if (!model.isEmpty()) return model;

    const QString host = QSysInfo::machineHostName().trimmed();
    if (!host.isEmpty() && host.compare(QStringLiteral("localhost"), Qt::CaseInsensitive) != 0) {
        return host;
    }
    return QStringLiteral("Lanora Device");
}

QVariantList AndroidHelper::availableNetworkInterfaces()
{
    struct NicCandidate {
        int rank = 99;
        QVariantMap map;
    };
    QList<NicCandidate> candidates;

    for (const QNetworkInterface &iface : QNetworkInterface::allInterfaces()) {
        const auto flags = iface.flags();
        if (!flags.testFlag(QNetworkInterface::IsUp)
            || !flags.testFlag(QNetworkInterface::IsRunning)
            || flags.testFlag(QNetworkInterface::IsLoopBack)) {
            continue;
        }
        const bool isVirt = isVirtualInterface(iface);
        const bool isWifi = !isVirt && isWifiInterface(iface);
        for (const QNetworkAddressEntry &entry : iface.addressEntries()) {
            const QHostAddress ip = entry.ip();
            if (ip.protocol() != QAbstractSocket::IPv4Protocol) continue;
            const QString ipStr = ip.toString();
            const QString dispName = iface.humanReadableName().trimmed().isEmpty()
                ? iface.name() : iface.humanReadableName().trimmed();
            QString tag;
            if (isWifi) tag = QStringLiteral(" (Wi-Fi)");
            else if (isVirt) tag = QStringLiteral(" (虚拟网卡)");

            int rank = 3;
            if (isWifi && isPrivateLanIpv4(ip)) rank = 0;
            else if (!isVirt && isPrivateLanIpv4(ip)) rank = 1;
            else if (!isVirt) rank = 2;

            QVariantMap m;
            m.insert(QStringLiteral("id"), iface.name());
            m.insert(QStringLiteral("name"), dispName);
            m.insert(QStringLiteral("ip"), ipStr);
            m.insert(QStringLiteral("broadcast"), entry.broadcast().isNull() ? QString() : entry.broadcast().toString());
            m.insert(QStringLiteral("isWifi"), isWifi);
            m.insert(QStringLiteral("isVirtual"), isVirt);
            m.insert(QStringLiteral("label"), QStringLiteral("%1 · %2%3").arg(dispName, ipStr, tag));
            candidates.append({rank, m});
            break; // One primary IPv4 entry per interface keeps the picker clean.
        }
    }

    std::sort(candidates.begin(), candidates.end(), [](const NicCandidate &a, const NicCandidate &b) {
        return a.rank < b.rank;
    });

    QVariantList result;
    const QString autoIp = localIpAddress(QString());
    QVariantMap autoEntry;
    autoEntry.insert(QStringLiteral("id"), QString());
    autoEntry.insert(QStringLiteral("name"), QStringLiteral("自动 (优先 Wi-Fi)"));
    autoEntry.insert(QStringLiteral("ip"), autoIp);
    autoEntry.insert(QStringLiteral("label"), autoIp.isEmpty()
        ? QStringLiteral("自动 (优先 Wi-Fi)")
        : QStringLiteral("自动 (优先 Wi-Fi · %1)").arg(autoIp));
    result.append(autoEntry);

    for (const NicCandidate &c : std::as_const(candidates)) {
        result.append(c.map);
    }
    return result;
}

QString AndroidHelper::localIpAddress()
{
    const QString pref = QSettings(QStringLiteral("Lanora"), QStringLiteral("Lanora"))
        .value(QStringLiteral("network/selectedInterfaceId")).toString().trimmed();
    return localIpAddress(pref);
}

QString AndroidHelper::localIpAddress(const QString &preferredInterfaceId)
{
    const QString pref = preferredInterfaceId.trimmed();
    if (!pref.isEmpty()) {
        for (const QNetworkInterface &iface : QNetworkInterface::allInterfaces()) {
            const auto flags = iface.flags();
            if (!flags.testFlag(QNetworkInterface::IsUp)
                || !flags.testFlag(QNetworkInterface::IsRunning)
                || flags.testFlag(QNetworkInterface::IsLoopBack)) {
                continue;
            }
            if (iface.name() != pref) continue;
            for (const QNetworkAddressEntry &entry : iface.addressEntries()) {
                if (entry.ip().protocol() == QAbstractSocket::IPv4Protocol) {
                    return entry.ip().toString();
                }
            }
        }
    }

    const QString wifiIp = AndroidNetworkBridge::wifiIpAddress();
    if (!wifiIp.isEmpty()) return wifiIp;

    QString bestWifiIp;
    QString bestLanIp;
    QString virtualLanIp;
    QString fallbackIp;

    for (const QNetworkInterface &iface : QNetworkInterface::allInterfaces()) {
        const auto flags = iface.flags();
        if (!flags.testFlag(QNetworkInterface::IsUp)
            || !flags.testFlag(QNetworkInterface::IsRunning)
            || flags.testFlag(QNetworkInterface::IsLoopBack)) {
            continue;
        }
        const bool isVirt = isVirtualInterface(iface);
        const bool isWifi = !isVirt && isWifiInterface(iface);
        for (const QNetworkAddressEntry &entry : iface.addressEntries()) {
            const QHostAddress ip = entry.ip();
            if (ip.protocol() != QAbstractSocket::IPv4Protocol) continue;
            if (isPrivateLanIpv4(ip)) {
                if (isWifi && bestWifiIp.isEmpty()) bestWifiIp = ip.toString();
                else if (!isVirt && bestLanIp.isEmpty()) bestLanIp = ip.toString();
                else if (isVirt && virtualLanIp.isEmpty()) virtualLanIp = ip.toString();
            } else if (!isVirt && fallbackIp.isEmpty()) {
                fallbackIp = ip.toString();
            }
        }
    }
    if (!bestWifiIp.isEmpty()) return bestWifiIp;
    if (!bestLanIp.isEmpty()) return bestLanIp;
    if (!virtualLanIp.isEmpty()) return virtualLanIp;
    return fallbackIp;
}

QString AndroidHelper::androidWifiBroadcastAddress()
{
    return AndroidNetworkBridge::wifiBroadcastAddress();
}

QString AndroidHelper::platformName()
{
#if defined(Q_OS_ANDROID)
    return QStringLiteral("android");
#elif defined(Q_OS_WIN)
    return QStringLiteral("windows");
#elif defined(Q_OS_MACOS)
    return QStringLiteral("macos");
#else
    return QStringLiteral("linux");
#endif
}

QString AndroidHelper::downloadDirectory()
{
#ifdef Q_OS_ANDROID
    const QString appData = tryWritableLanDropDir(QStandardPaths::writableLocation(QStandardPaths::AppDataLocation));
    if (!appData.isEmpty()) return appData;
#endif
    const QString preferred = tryWritableLanDropDir(QStandardPaths::writableLocation(QStandardPaths::DownloadLocation));
    if (!preferred.isEmpty()) return preferred;

    const QString fallback = tryWritableLanDropDir(QStandardPaths::writableLocation(QStandardPaths::AppDataLocation));
    return fallback.isEmpty() ? QDir::tempPath() : fallback;
}

QString AndroidHelper::toOpenablePath(const QUrl &url)
{
    return url.isLocalFile() ? url.toLocalFile() : url.toString(QUrl::FullyEncoded);
}

QString AndroidHelper::resolveFileDisplayName(const QUrl &url)
{
    if (url.isLocalFile()) {
        return QFileInfo(url.toLocalFile()).fileName();
    }
    const QString resolved = AndroidStorageBridge::resolveContentDisplayName(url);
    if (!resolved.isEmpty()) {
        return resolved;
    }
    const QString fallback = QFileInfo(url.path()).fileName();
    return fallback.isEmpty() ? QStringLiteral("file") : fallback;
}

PreparedFile AndroidHelper::prepareReadableFile(const QUrl &url)
{
    PreparedFile result;
    result.displayName = resolveFileDisplayName(url);

    const QString directPath = toOpenablePath(url);
    {
        QFile directFile(directPath);
        if (directFile.open(QIODevice::ReadOnly)) {
            const qint64 sz = directFile.size();
            directFile.close();
            if (sz > 0 || url.isLocalFile()) {
                result.readablePath = directPath;
                result.fileSize = sz;
                return result;
            }
        }
    }

    if (url.scheme() == QLatin1String("content")) {
        const QString cacheBase = QStandardPaths::writableLocation(QStandardPaths::CacheLocation);
        QDir cacheDir(QDir(cacheBase).filePath(QStringLiteral("landrop_send_tmp")));
        if (!cacheDir.exists()) cacheDir.mkpath(QStringLiteral("."));
        const QString ext = QFileInfo(result.displayName).suffix();
        const QString tmpName = QUuid::createUuid().toString(QUuid::WithoutBraces)
            + (ext.isEmpty() ? QString() : (QLatin1Char('.') + ext));
        const QString tmpPath = cacheDir.filePath(tmpName);

        if (AndroidStorageBridge::copyContentUriToFile(url.toString(QUrl::FullyEncoded), tmpPath)) {
            result.readablePath = tmpPath;
            result.fileSize = QFileInfo(tmpPath).size();
            result.isTemporary = true;
        }
    }
    return result;
}

QString AndroidHelper::exportToPublicStorage(const QString &localPath,
                                             const QString &fileName,
                                             const QString &mediaKind)
{
    return AndroidStorageBridge::exportToPublicStorage(localPath, fileName, mediaKind);
}

bool AndroidHelper::isWindows()
{
#ifdef Q_OS_WIN
    return true;
#else
    return false;
#endif
}

bool AndroidHelper::isAndroid()
{
#ifdef Q_OS_ANDROID
    return true;
#else
    return false;
#endif
}

QString AndroidHelper::themeMode()
{
    QSettings settings;
    const QString saved = settings.value(QStringLiteral("ui/themeMode"), QStringLiteral("system")).toString();
    if (saved == QLatin1String("light") || saved == QLatin1String("dark")) {
        return saved;
    }
    return QStringLiteral("system");
}

void AndroidHelper::setThemeMode(const QString &mode)
{
    const QString normalized = (mode == QLatin1String("light") || mode == QLatin1String("dark"))
        ? mode
        : QStringLiteral("system");
    if (themeMode() == normalized) {
        return;
    }
    QSettings settings;
    settings.setValue(QStringLiteral("ui/themeMode"), normalized);
    emit themeModeChanged();
}

void AndroidHelper::pickFiles()
{
    AndroidIntentBridge::launchFilePicker([this](const QList<QUrl> &picked) {
        QMetaObject::invokeMethod(this, [this, picked]() {
            emit filesPicked(picked);
        }, Qt::QueuedConnection);
    });
}

void AndroidHelper::copyToClipboard(const QString &text)
{
    ClipboardBridge::copyText(text);
}

QString AndroidHelper::clipboardText()
{
    return ClipboardBridge::clipboardText();
}

bool AndroidHelper::hasClipboardImage()
{
    return ClipboardBridge::hasClipboardImage();
}

QList<QUrl> AndroidHelper::saveClipboardImagesToTemp()
{
    return ClipboardBridge::saveClipboardImagesToTemp();
}

bool AndroidHelper::copyImageToClipboard(const QString &pathOrUrl)
{
    return ClipboardBridge::copyImageToClipboard(pathOrUrl);
}

bool AndroidHelper::openFile(const QString &path, const QString &mediaKind)
{
    if (path.isEmpty()) return false;
#ifdef Q_OS_ANDROID
    return AndroidIntentBridge::openWithViewIntent(path, mediaKind);
#else
    Q_UNUSED(mediaKind)
    return path.startsWith(QLatin1String("content://"))
        ? QDesktopServices::openUrl(QUrl(path))
        : QDesktopServices::openUrl(QUrl::fromLocalFile(path));
#endif
}

bool AndroidHelper::revealInFolder(const QString &path)
{
    if (path.isEmpty()) return false;
#ifdef Q_OS_WIN
    return QProcess::startDetached(
        QStringLiteral("explorer.exe"),
        {QStringLiteral("/select,"), QDir::toNativeSeparators(path)});
#else
    return QDesktopServices::openUrl(QUrl::fromLocalFile(QFileInfo(path).absolutePath()));
#endif
}

QString AndroidHelper::saveToPublicStorage(const QString &localPath,
                                           const QString &fileName,
                                           const QString &mediaKind)
{
    return exportToPublicStorage(localPath, fileName, mediaKind);
}

void AndroidHelper::setWindowTransitionsDisabled(QWindow *window, bool disabled)
{
    WindowsScreenCapture::setWindowTransitionsDisabled(window, disabled);
}

void AndroidHelper::setQuitOnLastWindowClosed(bool quit)
{
    QGuiApplication::setQuitOnLastWindowClosed(quit);
}

void AndroidHelper::setScreenLandscape(bool landscape)
{
#ifdef Q_OS_ANDROID
    // ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE = 6, SCREEN_ORIENTATION_UNSPECIFIED = -1
    const jint mode = landscape ? 6 : -1;
    QNativeInterface::QAndroidApplication::runOnAndroidMainThread([mode]() {
        const QJniObject activity = QNativeInterface::QAndroidApplication::context();
        if (activity.isValid()) {
            activity.callMethod<void>("setRequestedOrientation", "(I)V", mode);
            QJniEnvironment env;
            env.checkAndClearExceptions();
        }
    });
#else
    Q_UNUSED(landscape)
#endif
}

QVariantMap AndroidHelper::captureScreenSnapshot()
{
    return m_screenCapture.captureDesktopSnapshot();
}

QUrl AndroidHelper::cropScreenshot(const QString &sourcePath,
                                   qreal x,
                                   qreal y,
                                   qreal width,
                                   qreal height,
                                   qreal dpr) const
{
    return m_screenCapture.cropAndSave(sourcePath, x, y, width, height, dpr);
}

void AndroidHelper::recognizeImageText(const QString &imagePath)
{
    m_screenCapture.recognizeTextAsync(imagePath);
}

} // namespace landrop
