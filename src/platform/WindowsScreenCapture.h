#pragma once

#include <QImage>
#include <QObject>
#include <QString>
#include <QUrl>
#include <QVariantMap>

class QWindow;

namespace landrop {

/// Windows desktop screenshot capture, region cropping, and async WinRT OCR helper.
class WindowsScreenCapture : public QObject
{
    Q_OBJECT

public:
    explicit WindowsScreenCapture(QObject *parent = nullptr);

    static void setWindowTransitionsDisabled(QWindow *window, bool disabled);
    QVariantMap captureDesktopSnapshot();
    const QImage &lastSnapshotImage() const { return m_lastSnapshot; }
    QUrl cropAndSave(const QString &sourcePath,
                     qreal x,
                     qreal y,
                     qreal width,
                     qreal height,
                     qreal dpr) const;
    void recognizeTextAsync(const QString &imagePath);

signals:
    void ocrCompleted(bool success, const QString &text, const QString &error);

private:
    QImage m_lastSnapshot;
    quint64 m_snapshotSeq = 0;
};

} // namespace landrop
