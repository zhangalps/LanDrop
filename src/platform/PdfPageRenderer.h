#pragma once

#include <QObject>
#include <QString>
#include <QStringList>

class QProcess;

namespace landrop {

/// Renders local PDF pages into PNG files via Windows WinRT PdfDocument (zero external dependencies).
class PdfPageRenderer : public QObject
{
    Q_OBJECT

public:
    explicit PdfPageRenderer(QObject *parent = nullptr);
    ~PdfPageRenderer() override;

    void renderPdfAsync(const QString &pdfPath, const QString &outputDir);

signals:
    void finished(bool ok, const QStringList &pngPaths, const QString &error);

private:
    QProcess *m_proc = nullptr;
};

} // namespace landrop
