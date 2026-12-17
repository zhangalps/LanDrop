#include "platform/WindowsH264Encoder.h"
#include "platform/FfmpegPipeEncoder.h"

#include <QDebug>
#include <QProcess>

#include <cstring>
#include <vector>

#ifdef Q_OS_WIN
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <windows.h>
#endif

namespace landrop {

namespace {

int findStartCode(const uchar *data, int len, int from, int *scLenOut)
{
    for (int i = from; i + 3 < len; ++i) {
        if (data[i] == 0 && data[i + 1] == 0) {
            if (data[i + 2] == 1) {
                if (scLenOut) *scLenOut = 3;
                return i;
            }
            if (i + 3 < len && data[i + 2] == 0 && data[i + 3] == 1) {
                if (scLenOut) *scLenOut = 4;
                return i;
            }
        }
    }
    return -1;
}

QString quoteArg(const QString &arg)
{
    if (!arg.contains(QLatin1Char(' ')) && !arg.contains(QLatin1Char('"'))) return arg;
    QString escaped = arg;
    escaped.replace(QLatin1Char('"'), QStringLiteral("\\\""));
    return QLatin1Char('"') + escaped + QLatin1Char('"');
}

} // namespace

WindowsH264Encoder::~WindowsH264Encoder()
{
    stop();
}

bool WindowsH264Encoder::isAvailable()
{
#ifdef Q_OS_WIN
    return !FfmpegPipeEncoder::findFfmpegExecutable().isEmpty();
#else
    return false;
#endif
}

QStringList WindowsH264Encoder::buildCodecArgs(const QString &enc, int fps, int maxRateKbps)
{
    const bool isHw = (enc != QLatin1String("libx264"));
    QStringList args{
        QStringLiteral("-pix_fmt"), isHw ? QStringLiteral("nv12") : QStringLiteral("yuv420p"),
        QStringLiteral("-c:v"), enc,
        QStringLiteral("-g"), QString::number(qBound(60, fps * 2, 120)),
        QStringLiteral("-bf"), QStringLiteral("0")
    };

    if (enc == QLatin1String("h264_nvenc")) {
        args << QStringLiteral("-preset") << QStringLiteral("p2")
             << QStringLiteral("-tune") << QStringLiteral("ll")
             << QStringLiteral("-rc") << QStringLiteral("vbr")
             << QStringLiteral("-cq") << QStringLiteral("18")
             << QStringLiteral("-b:v") << QStringLiteral("0")
             << QStringLiteral("-maxrate") << QStringLiteral("%1k").arg(maxRateKbps)
             << QStringLiteral("-bufsize") << QStringLiteral("%1k").arg(maxRateKbps)
             << QStringLiteral("-zerolatency") << QStringLiteral("1");
    } else if (enc == QLatin1String("h264_qsv")) {
        args << QStringLiteral("-preset") << QStringLiteral("veryfast")
             << QStringLiteral("-async_depth") << QStringLiteral("1")
             << QStringLiteral("-global_quality") << QStringLiteral("18")
             << QStringLiteral("-maxrate") << QStringLiteral("%1k").arg(maxRateKbps)
             << QStringLiteral("-bufsize") << QStringLiteral("%1k").arg(maxRateKbps);
    } else if (enc == QLatin1String("h264_amf")) {
        args << QStringLiteral("-usage") << QStringLiteral("ultralowlatency")
             << QStringLiteral("-quality") << QStringLiteral("speed")
             << QStringLiteral("-rc") << QStringLiteral("cqp")
             << QStringLiteral("-qp_i") << QStringLiteral("18")
             << QStringLiteral("-qp_p") << QStringLiteral("20");
    } else {
        args << QStringLiteral("-preset") << QStringLiteral("ultrafast")
             << QStringLiteral("-tune") << QStringLiteral("zerolatency")
             << QStringLiteral("-crf") << QStringLiteral("19")
             << QStringLiteral("-x264-params") << QStringLiteral("sliced-threads=1:rc-lookahead=0:sync-lookahead=0:bframes=0")
             << QStringLiteral("-maxrate") << QStringLiteral("%1k").arg(maxRateKbps)
             << QStringLiteral("-bufsize") << QStringLiteral("%1k").arg(maxRateKbps)
             << QStringLiteral("-profile:v") << QStringLiteral("baseline");
    }
    return args;
}

QString WindowsH264Encoder::detectBestEncoder(const QString &ffmpegExe)
{
#ifdef Q_OS_WIN
    static QString s_cachedEncoder;
    if (!s_cachedEncoder.isEmpty()) return s_cachedEncoder;

    QProcess probe;
    probe.start(ffmpegExe, {QStringLiteral("-hide_banner"), QStringLiteral("-encoders")});
    if (!probe.waitForFinished(3000)) {
        s_cachedEncoder = QStringLiteral("libx264");
        return s_cachedEncoder;
    }
    const QByteArray out = probe.readAllStandardOutput();

    // Test every encoder with the EXACT same codec & output flags used in start() so driver
    // incompatibilities are caught immediately instead of causing a silent black screen.
    const QStringList candidates{
        QStringLiteral("h264_nvenc"),
        QStringLiteral("h264_qsv"),
        QStringLiteral("h264_amf"),
        QStringLiteral("libx264")
    };
    for (const QString &enc : candidates) {
        if (!out.contains(enc.toLatin1())) continue;
        QStringList testArgs{
            QStringLiteral("-hide_banner"), QStringLiteral("-loglevel"), QStringLiteral("error"),
            QStringLiteral("-f"), QStringLiteral("lavfi"), QStringLiteral("-i"), QStringLiteral("color=c=black:s=640x360:r=30"),
            QStringLiteral("-frames:v"), QStringLiteral("2")
        };
        testArgs << buildCodecArgs(enc, 30, 8000);
        testArgs << QStringLiteral("-bsf:v") << QStringLiteral("h264_metadata=aud=insert")
                 << QStringLiteral("-flush_packets") << QStringLiteral("1")
                 << QStringLiteral("-f") << QStringLiteral("h264")
                 << QStringLiteral("NUL");

        QProcess test;
        test.start(ffmpegExe, testArgs);
        if (test.waitForFinished(3000) && test.exitCode() == 0) {
            s_cachedEncoder = enc;
            qInfo() << "[RemoteH264] Verified working encoder:" << s_cachedEncoder;
            return s_cachedEncoder;
        }
        qInfo() << "[RemoteH264] Encoder rejected:" << enc << test.readAllStandardError().trimmed();
    }
    s_cachedEncoder.clear();
    return s_cachedEncoder;
#else
    Q_UNUSED(ffmpegExe)
    return {};
#endif
}

bool WindowsH264Encoder::start(int width, int height, int fps, int bitrateKbps, FrameCallback callback)
{
    stop();
#ifdef Q_OS_WIN
    const QString ffmpegExe = FfmpegPipeEncoder::findFfmpegExecutable();
    if (ffmpegExe.isEmpty() || width <= 0 || height <= 0 || !callback) return false;

    const QString enc = detectBestEncoder(ffmpegExe);
    if (enc.isEmpty()) return false;

    m_width = width & ~1;
    m_height = height & ~1;
    m_encoderName = enc;
    m_callback = std::move(callback);

    const int maxRateKbps = qBound(4000, bitrateKbps, 12000);
    QStringList args{
        QStringLiteral("-hide_banner"), QStringLiteral("-loglevel"), QStringLiteral("error"),
        QStringLiteral("-fflags"), QStringLiteral("nobuffer"),
        QStringLiteral("-flags"), QStringLiteral("low_delay"),
        QStringLiteral("-f"), QStringLiteral("rawvideo"),
        QStringLiteral("-pixel_format"), QStringLiteral("bgra"),
        QStringLiteral("-video_size"), QStringLiteral("%1x%2").arg(m_width).arg(m_height),
        QStringLiteral("-framerate"), QString::number(qBound(15, fps, 60)),
        QStringLiteral("-i"), QStringLiteral("pipe:0"),
        QStringLiteral("-sws_flags"), QStringLiteral("fast_bilinear")
    };
    args << buildCodecArgs(enc, fps, maxRateKbps);
    args << QStringLiteral("-bsf:v") << QStringLiteral("h264_metadata=aud=insert")
         << QStringLiteral("-flush_packets") << QStringLiteral("1")
         << QStringLiteral("-max_delay") << QStringLiteral("0")
         << QStringLiteral("-f") << QStringLiteral("h264")
         << QStringLiteral("pipe:1");

    QString cmdLine = quoteArg(ffmpegExe);
    for (const QString &a : args) cmdLine += QLatin1Char(' ') + quoteArg(a);

    SECURITY_ATTRIBUTES sa{};
    sa.nLength = sizeof(SECURITY_ATTRIBUTES);
    sa.bInheritHandle = TRUE;

    HANDLE stdinRead = nullptr, stdinWrite = nullptr;
    HANDLE stdoutRead = nullptr, stdoutWrite = nullptr;
    // 16 MB stdin pipe holds a full 2K BGRA frame (14.7 MB) without blocking WriteFile.
    if (!CreatePipe(&stdinRead, &stdinWrite, &sa, 16 * 1024 * 1024) ||
        !CreatePipe(&stdoutRead, &stdoutWrite, &sa, 2 * 1024 * 1024)) {
        if (stdinRead) CloseHandle(stdinRead);
        if (stdinWrite) CloseHandle(stdinWrite);
        if (stdoutRead) CloseHandle(stdoutRead);
        if (stdoutWrite) CloseHandle(stdoutWrite);
        return false;
    }
    SetHandleInformation(stdinWrite, HANDLE_FLAG_INHERIT, 0);
    SetHandleInformation(stdoutRead, HANDLE_FLAG_INHERIT, 0);

    STARTUPINFOW si{};
    si.cb = sizeof(STARTUPINFOW);
    si.dwFlags = STARTF_USESTDHANDLES | STARTF_USESHOWWINDOW;
    si.wShowWindow = SW_HIDE;
    si.hStdInput = stdinRead;
    si.hStdOutput = stdoutWrite;
    si.hStdError = GetStdHandle(STD_ERROR_HANDLE);

    PROCESS_INFORMATION pi{};
    std::wstring wcmd = cmdLine.toStdWString();
    const BOOL ok = CreateProcessW(nullptr, wcmd.data(), nullptr, nullptr, TRUE,
                                   CREATE_NO_WINDOW, nullptr, nullptr, &si, &pi);
    CloseHandle(stdinRead);
    CloseHandle(stdoutWrite);
    if (!ok) {
        CloseHandle(stdinWrite);
        CloseHandle(stdoutRead);
        return false;
    }
    CloseHandle(pi.hThread);

    m_processHandle = pi.hProcess;
    m_stdinWrite = stdinWrite;
    m_stdoutRead = stdoutRead;
    m_emittedFrames.store(0);
    m_running.store(true);
    m_readerThread = std::thread([this]() { readerLoop(); });
    qInfo() << "[RemoteH264] Encoder started:" << m_encoderName << m_width << "x" << m_height << "@" << fps << "fps";
    return true;
#else
    Q_UNUSED(width) Q_UNUSED(height) Q_UNUSED(fps) Q_UNUSED(bitrateKbps) Q_UNUSED(callback)
    return false;
#endif
}

bool WindowsH264Encoder::pushBgraFrame(const uchar *bgraData, int strideBytes, int width, int height)
{
#ifdef Q_OS_WIN
    if (!m_running.load() || !m_stdinWrite || !bgraData) return false;
    if (width != m_width || height != m_height) return false;

    const int rowBytes = m_width * 4;
    auto writeAll = [this](const uchar *ptr, size_t total) -> bool {
        size_t writtenTotal = 0;
        while (writtenTotal < total && m_running.load()) {
            DWORD written = 0;
            const DWORD chunk = static_cast<DWORD>(std::min<size_t>(total - writtenTotal, 1024 * 1024));
            if (!WriteFile(static_cast<HANDLE>(m_stdinWrite), ptr + writtenTotal, chunk, &written, nullptr) || written == 0) {
                return false;
            }
            writtenTotal += written;
        }
        return writtenTotal == total;
    };

    if (strideBytes == rowBytes) {
        return writeAll(bgraData, static_cast<size_t>(rowBytes) * static_cast<size_t>(m_height));
    }
    for (int y = 0; y < m_height; ++y) {
        if (!writeAll(bgraData + y * strideBytes, static_cast<size_t>(rowBytes))) return false;
    }
    return true;
#else
    Q_UNUSED(bgraData) Q_UNUSED(strideBytes) Q_UNUSED(width) Q_UNUSED(height)
    return false;
#endif
}

void WindowsH264Encoder::stop()
{
#ifdef Q_OS_WIN
    m_running.store(false);
    if (m_stdinWrite) {
        CloseHandle(static_cast<HANDLE>(m_stdinWrite));
        m_stdinWrite = nullptr;
    }
    if (m_processHandle) {
        if (WaitForSingleObject(static_cast<HANDLE>(m_processHandle), 600) == WAIT_TIMEOUT) {
            TerminateProcess(static_cast<HANDLE>(m_processHandle), 0);
        }
        CloseHandle(static_cast<HANDLE>(m_processHandle));
        m_processHandle = nullptr;
    }
    if (m_stdoutRead) {
        CloseHandle(static_cast<HANDLE>(m_stdoutRead));
        m_stdoutRead = nullptr;
    }
    if (m_readerThread.joinable()) {
        m_readerThread.join();
    }
#endif
}

void WindowsH264Encoder::readerLoop()
{
#ifdef Q_OS_WIN
    QByteArray buf;
    buf.reserve(512 * 1024);
    QByteArray spsPps;
    char tmp[65536];

    while (m_running.load() && m_stdoutRead) {
        DWORD bytesRead = 0;
        if (!ReadFile(static_cast<HANDLE>(m_stdoutRead), tmp, sizeof(tmp), &bytesRead, nullptr) || bytesRead == 0) {
            break;
        }
        buf.append(tmp, static_cast<qsizetype>(bytesRead));
        // Drain any immediately available bytes so we have the complete flushed AU before checking tail.
        DWORD avail = 0;
        while (m_running.load() && PeekNamedPipe(static_cast<HANDLE>(m_stdoutRead), nullptr, 0, nullptr, &avail, nullptr) && avail > 0) {
            const DWORD toRead = std::min<DWORD>(avail, sizeof(tmp));
            if (!ReadFile(static_cast<HANDLE>(m_stdoutRead), tmp, toRead, &bytesRead, nullptr) || bytesRead == 0) break;
            buf.append(tmp, static_cast<qsizetype>(bytesRead));
        }
        processAnnexBBuffer(buf, spsPps);

        // Zero-hold tail flush: if pipe is now idle and buf holds a complete IDR/P NAL, emit immediately.
        avail = 0;
        if (!buf.isEmpty() && PeekNamedPipe(static_cast<HANDLE>(m_stdoutRead), nullptr, 0, nullptr, &avail, nullptr) && avail == 0) {
            int scLen = 0;
            const int pos = findStartCode(reinterpret_cast<const uchar *>(buf.constData()), buf.size(), 0, &scLen);
            if (pos >= 0 && pos + scLen < buf.size()) {
                const uchar nalType = static_cast<uchar>(buf.at(pos + scLen)) & 0x1F;
                if (nalType == 5 || nalType == 1) {
                    const QByteArray nalUnit(buf.constData() + pos, buf.size() - pos);
                    buf.clear();
                    if (nalType == 5) {
                        QByteArray keyAu = spsPps;
                        keyAu.append(nalUnit);
                        m_emittedFrames.fetch_add(1);
                        if (m_callback) m_callback(keyAu, true);
                    } else {
                        m_emittedFrames.fetch_add(1);
                        if (m_callback) m_callback(nalUnit, false);
                    }
                }
            }
        }
    }
    m_running.store(false);
#endif
}

void WindowsH264Encoder::processAnnexBBuffer(QByteArray &buf, QByteArray &spsPps)
{
    int scLen = 0;
    int pos = findStartCode(reinterpret_cast<const uchar *>(buf.constData()), buf.size(), 0, &scLen);
    if (pos < 0) return;

    while (true) {
        int nextScLen = 0;
        const int nextPos = findStartCode(reinterpret_cast<const uchar *>(buf.constData()), buf.size(), pos + scLen, &nextScLen);
        if (nextPos < 0) break;

        const int nalOffset = pos + scLen;
        if (nalOffset < nextPos) {
            const uchar nalType = static_cast<uchar>(buf.at(nalOffset)) & 0x1F;
            const QByteArray nalUnit(buf.constData() + pos, nextPos - pos);
            if (nalType == 7) {
                spsPps = nalUnit;
            } else if (nalType == 8) {
                spsPps.append(nalUnit);
            } else if (nalType == 5) {
                QByteArray keyAu = spsPps;
                keyAu.append(nalUnit);
                m_emittedFrames.fetch_add(1);
                if (m_callback) m_callback(keyAu, true);
            } else if (nalType == 1) {
                m_emittedFrames.fetch_add(1);
                if (m_callback) m_callback(nalUnit, false);
            }
        }
        pos = nextPos;
        scLen = nextScLen;
    }
    if (pos > 0) {
        buf.remove(0, pos);
    }
}

} // namespace landrop
