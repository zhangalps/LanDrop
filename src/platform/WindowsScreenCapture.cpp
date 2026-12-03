#include "platform/WindowsScreenCapture.h"

#include <QCursor>
#include <QDateTime>
#include <QDir>
#include <QGuiApplication>
#include <QImage>
#include <QLibrary>
#include <QPixmap>
#include <QProcess>
#include <QProcessEnvironment>
#include <QScreen>
#include <QStandardPaths>
#include <QUuid>
#include <QWindow>

#ifdef Q_OS_WIN
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <windows.h>
#endif

#include <cmath>

namespace landrop {

namespace {

QString screenshotTempDir()
{
    QString base = QStandardPaths::writableLocation(QStandardPaths::CacheLocation);
    if (base.isEmpty()) {
        base = QDir::tempPath();
    }
    QDir dir(QDir(base).filePath(QStringLiteral("screenshot_tmp")));
    if (!dir.exists()) {
        dir.mkpath(QStringLiteral("."));
    }
    return dir.absolutePath();
}

QString uniqueShotPath(const QString &prefix)
{
    const QString name = QStringLiteral("%1_%2_%3.png")
        .arg(prefix,
             QDateTime::currentDateTime().toString(QStringLiteral("yyyyMMdd_HHmmss_zzz")),
             QUuid::createUuid().toString(QUuid::Id128).left(6));
    return QDir(screenshotTempDir()).filePath(name);
}

QString buildWindowsOcrEncodedCommand()
{
    static const QString script = QStringLiteral(R"PS(
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$imgPath = $env:LANDROP_OCR_IMAGE
if (-not $imgPath -or -not (Test-Path -LiteralPath $imgPath)) {
    throw 'Screenshot file not found.'
}
Add-Type -AssemblyName System.Runtime.WindowsRuntime
$asTaskGeneric = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
    $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1'
})[0]
function Await($WinRtTask, $ResultType) {
    $asTask = $asTaskGeneric.MakeGenericMethod($ResultType)
    $netTask = $asTask.Invoke($null, @($WinRtTask))
    $netTask.Wait(-1) | Out-Null
    return $netTask.Result
}
[void][Windows.Storage.StorageFile, Windows.Storage, ContentType=WindowsRuntime]
[void][Windows.Graphics.Imaging.BitmapDecoder, Windows.Graphics.Imaging, ContentType=WindowsRuntime]
[void][Windows.Graphics.Imaging.BitmapPixelFormat, Windows.Graphics.Imaging, ContentType=WindowsRuntime]
[void][Windows.Graphics.Imaging.SoftwareBitmap, Windows.Graphics.Imaging, ContentType=WindowsRuntime]
[void][Windows.Media.Ocr.OcrEngine, Windows.Media.Ocr, ContentType=WindowsRuntime]

$file = Await ([Windows.Storage.StorageFile]::GetFileFromPathAsync($imgPath)) ([Windows.Storage.StorageFile])
$stream = Await ($file.OpenAsync([Windows.Storage.FileAccessMode]::Read)) ([Windows.Storage.Streams.IRandomAccessStream])
$decoder = Await ([Windows.Graphics.Imaging.BitmapDecoder]::CreateAsync($stream)) ([Windows.Graphics.Imaging.BitmapDecoder])
$sbmp = Await ($decoder.GetSoftwareBitmapAsync()) ([Windows.Graphics.Imaging.SoftwareBitmap])
if ($sbmp.BitmapPixelFormat -ne [Windows.Graphics.Imaging.BitmapPixelFormat]::Bgra8) {
    $sbmp = [Windows.Graphics.Imaging.SoftwareBitmap]::Convert($sbmp, [Windows.Graphics.Imaging.BitmapPixelFormat]::Bgra8)
}
$engine = [Windows.Media.Ocr.OcrEngine]::TryCreateFromUserProfileLanguages()
if (-not $engine) {
    $langs = [Windows.Media.Ocr.OcrEngine]::AvailableRecognizerLanguages
    if ($langs.Count -gt 0) {
        $engine = [Windows.Media.Ocr.OcrEngine]::TryCreateFromLanguage($langs[0])
    }
}
if (-not $engine) {
    throw 'No Windows OCR language pack is installed.'
}
$result = Await ($engine.RecognizeAsync($sbmp)) ([Windows.Media.Ocr.OcrResult])
($result.Lines | ForEach-Object { $_.Text }) -join "`n"
)PS");

    const QByteArray utf16(reinterpret_cast<const char *>(script.utf16()), script.size() * 2);
    return QString::fromLatin1(utf16.toBase64());
}

} // namespace

WindowsScreenCapture::WindowsScreenCapture(QObject *parent)
    : QObject(parent)
{
}

void WindowsScreenCapture::setWindowTransitionsDisabled(QWindow *window, bool disabled)
{
#ifdef Q_OS_WIN
    if (!window) return;
    HWND hwnd = reinterpret_cast<HWND>(window->winId());
    if (!hwnd) return;
    using DwmSetWindowAttributeFn = HRESULT(WINAPI *)(HWND, DWORD, LPCVOID, DWORD);
    static auto fn = reinterpret_cast<DwmSetWindowAttributeFn>(
        QLibrary::resolve(QStringLiteral("dwmapi"), "DwmSetWindowAttribute"));
    if (fn) {
        BOOL val = disabled ? TRUE : FALSE;
        fn(hwnd, 3 /* DWMWA_TRANSITIONS_FORCEDISABLED */, &val, sizeof(val));
    }
#else
    Q_UNUSED(window)
    Q_UNUSED(disabled)
#endif
}

QVariantList WindowsScreenCapture::listVisibleWindows(int screenX, int screenY, int screenW, int screenH, qreal dpr)
{
    QVariantList result;
#ifdef Q_OS_WIN
    struct EnumCtx {
        QVariantList *out;
        DWORD selfPid;
        int sx;
        int sy;
        int sw;
        int sh;
        qreal dpr;
    };
    EnumCtx ctx{&result, GetCurrentProcessId(), screenX, screenY, screenW, screenH, dpr > 0.0 ? dpr : 1.0};

    EnumWindows([](HWND hwnd, LPARAM lParam) -> BOOL {
        auto *c = reinterpret_cast<EnumCtx *>(lParam);
        if (!IsWindowVisible(hwnd) || IsIconic(hwnd)) return TRUE;

        DWORD pid = 0;
        GetWindowThreadProcessId(hwnd, &pid);
        if (pid == c->selfPid) return TRUE;

        const LONG_PTR exStyle = GetWindowLongPtrW(hwnd, GWL_EXSTYLE);
        if (exStyle & WS_EX_TOOLWINDOW) return TRUE;

        using DwmGetWindowAttributeFn = HRESULT(WINAPI *)(HWND, DWORD, PVOID, DWORD);
        static auto dwmGet = reinterpret_cast<DwmGetWindowAttributeFn>(
            QLibrary::resolve(QStringLiteral("dwmapi"), "DwmGetWindowAttribute"));

        if (dwmGet) {
            DWORD cloaked = 0;
            if (SUCCEEDED(dwmGet(hwnd, 14 /* DWMWA_CLOAKED */, &cloaked, sizeof(cloaked))) && cloaked != 0) {
                return TRUE;
            }
        }

        wchar_t titleBuf[256] = {};
        const int len = GetWindowTextW(hwnd, titleBuf, 255);
        if (len <= 0) return TRUE;
        const QString title = QString::fromWCharArray(titleBuf, len).trimmed();
        if (title.isEmpty() || title == QLatin1String("Program Manager")) return TRUE;

        RECT rect{};
        bool gotRect = false;
        if (dwmGet && SUCCEEDED(dwmGet(hwnd, 9 /* DWMWA_EXTENDED_FRAME_BOUNDS */, &rect, sizeof(rect)))) {
            gotRect = true;
        }
        if (!gotRect && !GetWindowRect(hwnd, &rect)) return TRUE;

        const qreal lx = rect.left / c->dpr - c->sx;
        const qreal ly = rect.top / c->dpr - c->sy;
        const qreal lw = (rect.right - rect.left) / c->dpr;
        const qreal lh = (rect.bottom - rect.top) / c->dpr;
        if (lw < 48.0 || lh < 48.0) return TRUE;

        const QRectF clipped = QRectF(lx, ly, lw, lh).intersected(QRectF(0, 0, c->sw, c->sh));
        if (clipped.width() < 48.0 || clipped.height() < 48.0) return TRUE;

        QVariantMap item;
        item.insert(QStringLiteral("title"), title);
        item.insert(QStringLiteral("x"), clipped.x());
        item.insert(QStringLiteral("y"), clipped.y());
        item.insert(QStringLiteral("width"), clipped.width());
        item.insert(QStringLiteral("height"), clipped.height());
        c->out->append(item);
        return TRUE;
    }, reinterpret_cast<LPARAM>(&ctx));
#else
    Q_UNUSED(screenX) Q_UNUSED(screenY) Q_UNUSED(screenW) Q_UNUSED(screenH) Q_UNUSED(dpr)
#endif
    return result;
}

QVariantMap WindowsScreenCapture::captureDesktopSnapshot()
{
    QVariantMap out;
#ifdef Q_OS_WIN
    QScreen *screen = QGuiApplication::screenAt(QCursor::pos());
    if (!screen) {
        screen = QGuiApplication::primaryScreen();
    }
    if (!screen) {
        return out;
    }

    const QPixmap pixmap = screen->grabWindow(0);
    if (pixmap.isNull()) {
        return out;
    }

    // Keep full desktop image in RAM and serve via QQuickImageProvider to avoid slow full-screen PNG encoding.
    m_lastSnapshot = pixmap.toImage();
    ++m_snapshotSeq;

    const qreal dpr = pixmap.devicePixelRatio() > 0.0 ? pixmap.devicePixelRatio() : 1.0;
    const QRect geom = screen->geometry();
    out.insert(QStringLiteral("imagePath"), QStringLiteral("memory://snapshot/%1").arg(m_snapshotSeq));
    out.insert(QStringLiteral("imageUrl"), QUrl(QStringLiteral("image://snapshot/%1").arg(m_snapshotSeq)));
    out.insert(QStringLiteral("screenX"), geom.x());
    out.insert(QStringLiteral("screenY"), geom.y());
    out.insert(QStringLiteral("logicalWidth"), geom.width());
    out.insert(QStringLiteral("logicalHeight"), geom.height());
    out.insert(QStringLiteral("pixelWidth"), pixmap.width());
    out.insert(QStringLiteral("pixelHeight"), pixmap.height());
    out.insert(QStringLiteral("dpr"), dpr);
#endif
    return out;
}

QUrl WindowsScreenCapture::cropAndSave(const QString &sourcePath,
                                        qreal x,
                                        qreal y,
                                        qreal width,
                                        qreal height,
                                        qreal dpr) const
{
    if (width < 2.0 || height < 2.0) {
        return {};
    }

    QImage full;
    if (sourcePath.startsWith(QLatin1String("memory://snapshot/"))) {
        full = m_lastSnapshot;
    } else if (!sourcePath.isEmpty()) {
        full.load(sourcePath);
    }
    if (full.isNull()) {
        return {};
    }

    const qreal scale = dpr > 0.0 ? dpr : 1.0;
    const QRect cropRect = QRect(
        static_cast<int>(std::round(x * scale)),
        static_cast<int>(std::round(y * scale)),
        static_cast<int>(std::round(width * scale)),
        static_cast<int>(std::round(height * scale))
    ).intersected(full.rect());

    if (cropRect.width() < 2 || cropRect.height() < 2) {
        return {};
    }

    const QImage cropped = full.copy(cropRect);
    const QString outPath = uniqueShotPath(QStringLiteral("shot"));
    if (!cropped.save(outPath, "PNG")) {
        return {};
    }
    return QUrl::fromLocalFile(outPath);
}

void WindowsScreenCapture::recognizeTextAsync(const QString &imagePath)
{
#ifdef Q_OS_WIN
    if (imagePath.isEmpty()) {
        emit ocrCompleted(false, QString(), QStringLiteral("图片路径为空"));
        return;
    }

    QString resolved = imagePath;
    if (resolved.startsWith(QLatin1String("file://"))) {
        resolved = QUrl(resolved).toLocalFile();
    }

    auto *proc = new QProcess(this);
    QProcessEnvironment env = QProcessEnvironment::systemEnvironment();
    env.insert(QStringLiteral("LANDROP_OCR_IMAGE"), QDir::toNativeSeparators(resolved));
    proc->setProcessEnvironment(env);

    connect(proc, &QProcess::finished, this, [this, proc](int exitCode, QProcess::ExitStatus status) {
        const QString stdOut = QString::fromUtf8(proc->readAllStandardOutput()).trimmed();
        const QString stdErr = QString::fromUtf8(proc->readAllStandardError()).trimmed();
        proc->deleteLater();

        if (status != QProcess::NormalExit || exitCode != 0) {
            emit ocrCompleted(false, QString(), stdErr.isEmpty() ? QStringLiteral("OCR 识别失败") : stdErr);
            return;
        }
        emit ocrCompleted(true, stdOut, QString());
    });

    connect(proc, &QProcess::errorOccurred, this, [this, proc](QProcess::ProcessError) {
        const QString err = proc->errorString();
        proc->deleteLater();
        emit ocrCompleted(false, QString(), err);
    });

    proc->start(QStringLiteral("powershell.exe"),
                {QStringLiteral("-NoProfile"),
                 QStringLiteral("-NonInteractive"),
                 QStringLiteral("-EncodedCommand"),
                 buildWindowsOcrEncodedCommand()});
#else
    Q_UNUSED(imagePath)
    emit ocrCompleted(false, QString(), QStringLiteral("当前平台不支持 Windows OCR"));
#endif
}

} // namespace landrop
