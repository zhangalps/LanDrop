#include "platform/ClipboardBridge.h"
#include "platform/AndroidStorageBridge.h"

#include <QClipboard>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QImage>
#include <QMimeData>
#include <QSet>
#include <QStandardPaths>
#include <QUuid>

namespace landrop {

namespace {

bool isSupportedImageFile(const QString &filePath)
{
    static const QSet<QString> kImageExts = {
        QStringLiteral("png"), QStringLiteral("jpg"), QStringLiteral("jpeg"),
        QStringLiteral("webp"), QStringLiteral("bmp"), QStringLiteral("gif")
    };
    const QFileInfo info(filePath);
    return info.exists() && info.isFile() && kImageExts.contains(info.suffix().toLower());
}

QString clipboardTempDir()
{
    QString base = QStandardPaths::writableLocation(QStandardPaths::CacheLocation);
    if (base.isEmpty()) {
        base = QDir::tempPath();
    }
    QDir dir(QDir(base).filePath(QStringLiteral("clipboard_tmp")));
    if (!dir.exists()) {
        dir.mkpath(QStringLiteral("."));
    }
    return dir.absolutePath();
}

QImage loadImageFromPathOrUrl(const QString &pathOrUrl)
{
    if (pathOrUrl.isEmpty()) {
        return {};
    }

    QString localPath = pathOrUrl;
    if (pathOrUrl.startsWith(QLatin1String("file://"))) {
        localPath = QUrl(pathOrUrl).toLocalFile();
    }

    QImage image(localPath);
    if (!image.isNull()) {
        return image;
    }

    if (pathOrUrl.startsWith(QLatin1String("content://"))) {
        const QString tmpPath = QDir(clipboardTempDir()).filePath(
            QStringLiteral("copy_%1.img").arg(QUuid::createUuid().toString(QUuid::WithoutBraces)));
        if (AndroidStorageBridge::copyContentUriToFile(pathOrUrl, tmpPath)) {
            image.load(tmpPath);
            QFile::remove(tmpPath);
        }
    }
    return image;
}

} // namespace

void ClipboardBridge::copyText(const QString &text)
{
    if (QClipboard *cb = QGuiApplication::clipboard()) {
        cb->setText(text);
    }
}

QString ClipboardBridge::clipboardText()
{
    if (QClipboard *cb = QGuiApplication::clipboard()) {
        return cb->text();
    }
    return {};
}

bool ClipboardBridge::hasClipboardImage()
{
    QClipboard *cb = QGuiApplication::clipboard();
    if (!cb) {
        return false;
    }
    const QMimeData *mime = cb->mimeData();
    if (!mime) {
        return false;
    }

    if (mime->hasImage()) {
        const QImage img = qvariant_cast<QImage>(mime->imageData());
        if (!img.isNull()) {
            return true;
        }
    }

    if (mime->hasUrls()) {
        const QList<QUrl> urls = mime->urls();
        for (const QUrl &url : urls) {
            if (url.isLocalFile() && isSupportedImageFile(url.toLocalFile())) {
                return true;
            }
        }
    }

    return false;
}

QList<QUrl> ClipboardBridge::saveClipboardImagesToTemp()
{
    QList<QUrl> result;
    QClipboard *cb = QGuiApplication::clipboard();
    if (!cb) {
        return result;
    }
    const QMimeData *mime = cb->mimeData();
    if (!mime) {
        return result;
    }

    if (mime->hasUrls()) {
        const QList<QUrl> urls = mime->urls();
        for (const QUrl &url : urls) {
            if (url.isLocalFile() && isSupportedImageFile(url.toLocalFile())) {
                result.append(url);
            }
        }
        if (!result.isEmpty()) {
            return result;
        }
    }

    if (mime->hasImage()) {
        const QImage img = qvariant_cast<QImage>(mime->imageData());
        if (!img.isNull()) {
            const QString fileName = QStringLiteral("paste_%1_%2.png")
                .arg(QDateTime::currentDateTime().toString(QStringLiteral("yyyyMMdd_HHmmss_zzz")))
                .arg(QUuid::createUuid().toString(QUuid::Id128).left(6));
            const QString targetPath = QDir(clipboardTempDir()).filePath(fileName);
            if (img.save(targetPath, "PNG")) {
                result.append(QUrl::fromLocalFile(targetPath));
            }
        }
    }

    return result;
}

bool ClipboardBridge::copyImageToClipboard(const QString &pathOrUrl)
{
    QClipboard *cb = QGuiApplication::clipboard();
    if (!cb) {
        return false;
    }
    const QImage image = loadImageFromPathOrUrl(pathOrUrl);
    if (image.isNull()) {
        return false;
    }
    cb->setImage(image);
    return true;
}

} // namespace landrop
