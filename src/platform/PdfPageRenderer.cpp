#include "platform/PdfPageRenderer.h"

#include <QDir>
#include <QFileInfo>
#include <QProcess>

namespace landrop {

PdfPageRenderer::PdfPageRenderer(QObject *parent)
    : QObject(parent)
{
}

PdfPageRenderer::~PdfPageRenderer()
{
    if (m_proc) {
        m_proc->kill();
        m_proc->waitForFinished(1000);
        m_proc->deleteLater();
        m_proc = nullptr;
    }
}

void PdfPageRenderer::renderPdfAsync(const QString &pdfPath, const QString &outputDir)
{
#ifdef Q_OS_WIN
    if (m_proc) {
        m_proc->kill();
        m_proc->deleteLater();
        m_proc = nullptr;
    }
    if (!QFileInfo::exists(pdfPath)) {
        emit finished(false, {}, QStringLiteral("PDF 文件不存在"));
        return;
    }
    QDir outDir(outputDir);
    if (!outDir.exists()) outDir.mkpath(QStringLiteral("."));

    const QString escapedPdf = QString(pdfPath).replace(QLatin1Char('\''), QStringLiteral("''"));
    const QString escapedOut = QString(outDir.absolutePath()).replace(QLatin1Char('\''), QStringLiteral("''"));

    const QString script = QStringLiteral(
        "$ErrorActionPreference = 'Stop'\n"
        "[Console]::OutputEncoding = [System.Text.Encoding]::UTF8\n"
        "Add-Type -AssemblyName System.Runtime.WindowsRuntime\n"
        "function Await($op, [Type]$t) {\n"
        "  $m = [System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.IsGenericMethod -and $_.GetParameters().Count -eq 1 } | Select-Object -First 1\n"
        "  $task = $m.MakeGenericMethod($t).Invoke($null, @($op))\n"
        "  $task.GetAwaiter().GetResult()\n"
        "}\n"
        "function AwaitAction($op) {\n"
        "  $m = [System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and -not $_.IsGenericMethod -and $_.GetParameters().Count -eq 1 } | Select-Object -First 1\n"
        "  $task = $m.Invoke($null, @($op))\n"
        "  $task.GetAwaiter().GetResult()\n"
        "}\n"
        "[void][Windows.Storage.StorageFile, Windows.Storage, ContentType=WindowsRuntime]\n"
        "[void][Windows.Data.Pdf.PdfDocument, Windows.Data.Pdf, ContentType=WindowsRuntime]\n"
        "[void][Windows.Data.Pdf.PdfPageRenderOptions, Windows.Data.Pdf, ContentType=WindowsRuntime]\n"
        "[void][Windows.Storage.Streams.InMemoryRandomAccessStream, Windows.Storage.Streams, ContentType=WindowsRuntime]\n"
        "$file = Await ([Windows.Storage.StorageFile]::GetFileFromPathAsync('%1')) ([Windows.Storage.StorageFile])\n"
        "$pdf = Await ([Windows.Data.Pdf.PdfDocument]::LoadFromFileAsync($file)) ([Windows.Data.Pdf.PdfDocument])\n"
        "$count = [Math]::Min([int]$pdf.PageCount, 30)\n"
        "for ($i = 0; $i -lt $count; $i++) {\n"
        "  $page = $pdf.GetPage([uint32]$i)\n"
        "  $opts = [Windows.Data.Pdf.PdfPageRenderOptions]::new()\n"
        "  $opts.DestinationWidth = [uint32][Math]::Max(900, [Math]::Min(2200, [int]($page.Size.Width * 2.0)))\n"
        "  $outPath = Join-Path '%2' ('page_{0:D3}.png' -f ($i + 1))\n"
        "  $stream = [Windows.Storage.Streams.FileRandomAccessStream]::new()\n"
        "  $outDirObj = Await ([Windows.Storage.StorageFolder]::GetFolderFromPathAsync('%2')) ([Windows.Storage.StorageFolder])\n"
        "  $outFile = Await ($outDirObj.CreateFileAsync(('page_{0:D3}.png' -f ($i + 1)), [Windows.Storage.CreationCollisionOption]::ReplaceExisting)) ([Windows.Storage.StorageFile])\n"
        "  $fStream = Await ($outFile.OpenAsync([Windows.Storage.FileAccessMode]::ReadWrite)) ([Windows.Storage.Streams.IRandomAccessStream])\n"
        "  AwaitAction ($page.RenderToStreamAsync($fStream, $opts))\n"
        "  $fStream.Dispose()\n"
        "  $page.Dispose()\n"
        "  Write-Output $outPath\n"
        "}\n"
    ).arg(QDir::toNativeSeparators(escapedPdf), QDir::toNativeSeparators(escapedOut));

    const QByteArray utf16(reinterpret_cast<const char *>(script.utf16()), script.size() * 2);
    const QString encoded = QString::fromLatin1(utf16.toBase64());

    m_proc = new QProcess(this);
    connect(m_proc, &QProcess::finished, this, [this](int exitCode, QProcess::ExitStatus status) {
        if (!m_proc) return;
        const QString stdoutText = QString::fromUtf8(m_proc->readAllStandardOutput()).trimmed();
        const QString stderrText = QString::fromUtf8(m_proc->readAllStandardError()).trimmed();
        m_proc->deleteLater();
        m_proc = nullptr;

        if (status != QProcess::NormalExit || exitCode != 0) {
            emit finished(false, {}, stderrText.isEmpty() ? QStringLiteral("PDF 渲染失败") : stderrText);
            return;
        }
        QStringList paths;
        const QStringList lines = stdoutText.split(QLatin1Char('\n'), Qt::SkipEmptyParts);
        for (const QString &line : lines) {
            const QString p = line.trimmed();
            if (!p.isEmpty() && QFileInfo::exists(p)) paths.append(p);
        }
        if (paths.isEmpty()) {
            emit finished(false, {}, QStringLiteral("PDF 未包含可识别页面"));
            return;
        }
        emit finished(true, paths, {});
    });

    m_proc->start(QStringLiteral("powershell.exe"),
                  { QStringLiteral("-NoProfile"), QStringLiteral("-NonInteractive"),
                    QStringLiteral("-ExecutionPolicy"), QStringLiteral("Bypass"),
                    QStringLiteral("-EncodedCommand"), encoded });
#else
    Q_UNUSED(pdfPath) Q_UNUSED(outputDir)
    emit finished(false, {}, QStringLiteral("当前平台暂不支持 PDF 渲染"));
#endif
}

} // namespace landrop
