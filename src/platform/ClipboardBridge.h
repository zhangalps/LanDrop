#pragma once

#include <QList>
#include <QString>
#include <QUrl>

namespace landrop {

/// Platform clipboard helper supporting both plain text and image/file-URL exchange.
class ClipboardBridge
{
public:
    static void copyText(const QString &text);
    static QString clipboardText();

    static bool hasClipboardImage();
    static QList<QUrl> saveClipboardImagesToTemp();
    static bool copyImageToClipboard(const QString &pathOrUrl);
};

} // namespace landrop
