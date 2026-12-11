#include "platform/OllamaClient.h"
#include "platform/AiModelProfileStore.h"

#include <QBuffer>
#include <QImage>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QPainter>
#include <QRegularExpression>
#include <QUrl>

namespace landrop {

namespace {

QByteArray encodeQImageBase64(QImage img, QString *errOut)
{
    if (img.isNull()) {
        if (errOut) *errOut = QStringLiteral("图像数据无效");
        return {};
    }
    // Cap extreme dimensions so local vision inference stays within context limits.
    constexpr int kMaxDim = 2560;
    if (img.width() > kMaxDim || img.height() > kMaxDim) {
        img = img.scaled(kMaxDim, kMaxDim, Qt::KeepAspectRatio, Qt::SmoothTransformation);
    }
    QByteArray bytes;
    QBuffer buf(&bytes);
    buf.open(QIODevice::WriteOnly);
    if (!img.save(&buf, "PNG")) {
        if (errOut) *errOut = QStringLiteral("图片编码 PNG 失败");
        return {};
    }
    return bytes.toBase64();
}

QByteArray encodeImageBase64(const QString &imagePath, QString *errOut)
{
    QImage img(imagePath);
    if (img.isNull()) {
        if (errOut) *errOut = QStringLiteral("无法读取图片文件: %1").arg(imagePath);
        return {};
    }
    return encodeQImageBase64(img, errOut);
}

QString postprocessOcrMarkdown(QString text)
{
    // Convert any <otsl>...</otsl> table blocks into clean Markdown tables.
    int start = 0;
    while ((start = text.indexOf(QStringLiteral("<otsl>"), start)) != -1) {
        const int end = text.indexOf(QStringLiteral("</otsl>"), start);
        if (end == -1) break;
        QString body = text.mid(start + 6, end - start - 6);
        const QStringList rawRows = body.split(QStringLiteral("<nl>"), Qt::SkipEmptyParts);
        QString mdTable;
        for (int r = 0; r < rawRows.size(); ++r) {
            QString row = rawRows.at(r);
            row.replace(QStringLiteral("<ecel>"), QStringLiteral("<fcel>"));
            QStringList cells = row.split(QStringLiteral("<fcel>"), Qt::SkipEmptyParts);
            for (QString &c : cells) c = c.trimmed().replace(QLatin1Char('\n'), QLatin1Char(' '));
            if (cells.isEmpty()) continue;
            mdTable += QStringLiteral("| ") + cells.join(QStringLiteral(" | ")) + QStringLiteral(" |\n");
            if (r == 0) {
                QStringList sep;
                for (int i = 0; i < cells.size(); ++i) sep << QStringLiteral("---");
                mdTable += QStringLiteral("| ") + sep.join(QStringLiteral(" | ")) + QStringLiteral(" |\n");
            }
        }
        text.replace(start, end + 7 - start, QLatin1Char('\n') + mdTable + QLatin1Char('\n'));
        start += mdTable.size();
    }

    // Normalize \[...\] display math and \(...\) inline math into $$...$$ and $...$ without inner spaces.
    static const QRegularExpression displayRe(QStringLiteral(R"(\\\[\s*([\s\S]*?)\s*\\\])"));
    text.replace(displayRe, QStringLiteral("$$\n\\1\n$$"));

    static const QRegularExpression inlineRe(QStringLiteral(R"(\\\(\s*(.*?)\s*\\\))"));
    text.replace(inlineRe, QStringLiteral("$\\1$"));

    static const QRegularExpression trimInlineDollarRe(QStringLiteral(R"((?<!\$)\$(?!\$)[ \t]+([^$\n]+?)[ \t]*(?<!\$)\$(?!\$)|(?<!\$)\$(?!\$)[ \t]*([^$\n]+?)[ \t]+(?<!\$)\$(?!\$))"));
    int pos = 0;
    QRegularExpressionMatch m;
    while ((m = trimInlineDollarRe.match(text, pos)).hasMatch()) {
        const QString inner = (!m.captured(1).isEmpty() ? m.captured(1) : m.captured(2)).trimmed();
        const QString rep = QLatin1Char('$') + inner + QLatin1Char('$');
        text.replace(m.capturedStart(), m.capturedLength(), rep);
        pos = m.capturedStart() + rep.size();
    }

    return text.trimmed();
}

QString preprocessTranslationInput(QString text)
{
    static const QRegularExpression re(QStringLiteral("([A-Za-z])(::|->)"));
    return text.replace(re, QStringLiteral("\\1 \\2"));
}

QString postprocessTranslationOutput(QString text)
{
    text.replace(QStringLiteral(" ::"), QStringLiteral("::"));
    text.replace(QStringLiteral(" ->"), QStringLiteral("->"));
    return text.trimmed();
}

QJsonObject makeChatMessage(const QString &role, const QString &content)
{
    QJsonObject msg;
    msg.insert(QStringLiteral("role"), role);
    msg.insert(QStringLiteral("content"), content);
    return msg;
}

QString extractChatContent(const QByteArray &raw)
{
    const QJsonDocument doc = QJsonDocument::fromJson(raw);
    if (!doc.isObject()) return {};
    const QJsonObject root = doc.object();
    const QJsonObject msg = root.value(QStringLiteral("message")).toObject();
    QString content = msg.value(QStringLiteral("content")).toString().trimmed();
    if (content.isEmpty()) {
        content = root.value(QStringLiteral("response")).toString().trimmed();
    }
    return content;
}

QString extractErrorMessage(QNetworkReply *reply, const QByteArray &body)
{
    const QJsonDocument doc = QJsonDocument::fromJson(body);
    if (doc.isObject()) {
        const QString err = doc.object().value(QStringLiteral("error")).toString().trimmed();
        if (!err.isEmpty()) return err;
    }
    return reply->errorString();
}

} // namespace

OllamaClient::OllamaClient(QObject *parent)
    : QObject(parent)
    , m_nam(new QNetworkAccessManager(this))
{
}

void OllamaClient::setBaseUrl(const QString &url)
{
    QString clean = url.trimmed();
    while (clean.endsWith(QLatin1Char('/'))) clean.chop(1);
    if (!clean.isEmpty()) m_baseUrl = clean;
}

QUrl OllamaClient::apiUrl(const QString &path) const
{
    return QUrl(m_baseUrl + path);
}

void OllamaClient::fetchModels()
{
    QNetworkRequest req(apiUrl(QStringLiteral("/api/tags")));
    req.setTransferTimeout(5000);
    QNetworkReply *reply = m_nam->get(req);
    connect(reply, &QNetworkReply::finished, this, [this, reply]() {
        const QByteArray body = reply->readAll();
        const bool netOk = (reply->error() == QNetworkReply::NoError);
        const QString err = netOk ? QString() : extractErrorMessage(reply, body);
        reply->deleteLater();

        if (!netOk) {
            emit modelsFetched(false, {}, err);
            return;
        }
        const QJsonDocument doc = QJsonDocument::fromJson(body);
        const QJsonArray arr = doc.object().value(QStringLiteral("models")).toArray();
        QStringList names;
        names.reserve(arr.size());
        for (const QJsonValue &val : arr) {
            const QString name = val.toObject().value(QStringLiteral("name")).toString().trimmed();
            if (!name.isEmpty()) names.append(name);
        }
        emit modelsFetched(true, names, {});
    });
}

void OllamaClient::recognizeImage(const QString &model,
                                  const QString &imagePath,
                                  const AiModelProfile &profile,
                                  const QString &requestId)
{
    QString imgErr;
    const QByteArray b64 = encodeImageBase64(imagePath, &imgErr);
    if (b64.isEmpty()) {
        emit ocrFinished(requestId, false, {}, imgErr);
        return;
    }
    postVisionChat(model, b64, profile, requestId, 180000);
}

void OllamaClient::testVisionModel(const QString &model,
                                   const AiModelProfile &profile,
                                   const QString &requestId)
{
    QImage probe(160, 48, QImage::Format_ARGB32);
    probe.fill(Qt::white);
    QPainter painter(&probe);
    painter.setPen(Qt::black);
    painter.setFont(QFont(QStringLiteral("Segoe UI"), 18, QFont::Bold));
    painter.drawText(probe.rect(), Qt::AlignCenter, QStringLiteral("TEST"));
    painter.end();

    QString imgErr;
    const QByteArray b64 = encodeQImageBase64(probe, &imgErr);
    if (b64.isEmpty()) {
        emit ocrFinished(requestId, false, {}, imgErr);
        return;
    }

    AiModelProfile testProfile = profile;
    testProfile.numPredict = qMin(profile.numPredict, 32);
    postVisionChat(model, b64, testProfile, requestId, 30000);
}

void OllamaClient::postVisionChat(const QString &model,
                                  const QByteArray &base64Png,
                                  const AiModelProfile &profile,
                                  const QString &requestId,
                                  int timeoutMs)
{
    QJsonObject userMsg;
    userMsg.insert(QStringLiteral("role"), QStringLiteral("user"));
    userMsg.insert(QStringLiteral("content"), profile.prompt);
    userMsg.insert(QStringLiteral("images"), QJsonArray{QString::fromLatin1(base64Png)});

    QJsonObject options;
    options.insert(QStringLiteral("temperature"), profile.temperature);
    options.insert(QStringLiteral("top_p"), profile.topP);
    options.insert(QStringLiteral("repeat_penalty"), profile.repeatPenalty);
    options.insert(QStringLiteral("num_predict"), profile.numPredict);

    QJsonObject payload;
    payload.insert(QStringLiteral("model"), model);
    payload.insert(QStringLiteral("stream"), false);
    payload.insert(QStringLiteral("think"), false);
    payload.insert(QStringLiteral("options"), options);
    payload.insert(QStringLiteral("messages"), QJsonArray{userMsg});

    QNetworkRequest req(apiUrl(QStringLiteral("/api/chat")));
    req.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/json"));
    req.setTransferTimeout(timeoutMs);

    QNetworkReply *reply = m_nam->post(req, QJsonDocument(payload).toJson(QJsonDocument::Compact));
    connect(reply, &QNetworkReply::finished, this, [this, reply, requestId]() {
        const QByteArray body = reply->readAll();
        const bool netOk = (reply->error() == QNetworkReply::NoError);
        const QString err = netOk ? QString() : extractErrorMessage(reply, body);
        reply->deleteLater();

        if (!netOk) {
            emit ocrFinished(requestId, false, {}, err);
            return;
        }
        emit ocrFinished(requestId, true, postprocessOcrMarkdown(extractChatContent(body)), {});
    });
}

void OllamaClient::translateText(const QString &model,
                                 const QString &text,
                                 const QString &sourceLang,
                                 const QString &targetLang,
                                 const AiModelProfile &profile,
                                 const QString &requestId)
{
    const QString trimmed = text.trimmed();
    if (trimmed.isEmpty()) {
        emit translationFinished(requestId, false, {}, QStringLiteral("请输入需要翻译的内容"));
        return;
    }

    const QString src = sourceLang.trimmed().isEmpty() ? QStringLiteral("自动检测") : sourceLang.trimmed();
    const QString tgt = targetLang.trimmed().isEmpty() ? QStringLiteral("中文") : targetLang.trimmed();
    const bool isAuto = (src == QStringLiteral("自动检测") || src.compare(QLatin1String("auto"), Qt::CaseInsensitive) == 0);
    const bool toEnglish = (tgt == QStringLiteral("英文") || tgt.compare(QLatin1String("English"), Qt::CaseInsensitive) == 0);
    const bool toChinese = (tgt == QStringLiteral("中文") || tgt.compare(QLatin1String("Chinese"), Qt::CaseInsensitive) == 0);

    QString instruction = profile.prompt.trimmed();
    if (instruction.isEmpty()) {
        instruction = QStringLiteral("你是一个专业的多语言翻译助手。请将输入的所有文本准确翻译为目标语言"
                                     "（包含类名、变量名或技术短语时也要翻译或给出目标语言释义，不要原样跳过）。"
                                     "只输出译文，不要添加任何解释或引号。");
    }
    const QString tgtPromptName = toChinese ? QStringLiteral("Simplified Chinese (简体中文)")
                                            : (toEnglish ? QStringLiteral("English") : tgt);
    if (toEnglish) {
        instruction = QStringLiteral("You are a professional translator. Translate ALL user input into natural English. "
                                     "Even if the text is a short Chinese phrase or contains code identifiers, translate its meaning into English. "
                                     "Output ONLY the English translation, never repeat the source text.");
    } else if (isAuto) {
        instruction += QStringLiteral("\nSource language: Auto-detect. Target language: %1. Translate ALL words/identifiers into %1 without leaving words untranslated.").arg(tgtPromptName);
    } else {
        instruction += QStringLiteral("\nSource language: %1. Target language: %2. Translate ALL words/identifiers into %2 without leaving words untranslated.").arg(src, tgtPromptName);
    }

    QJsonArray messages;
    messages.append(makeChatMessage(QStringLiteral("system"), instruction));
    if (toEnglish) {
        messages.append(makeChatMessage(QStringLiteral("user"), QStringLiteral("系统设置与网络状态")));
        messages.append(makeChatMessage(QStringLiteral("assistant"), QStringLiteral("System settings and network status")));
        messages.append(makeChatMessage(QStringLiteral("user"), QStringLiteral("传输管理器::启动服务")));
        messages.append(makeChatMessage(QStringLiteral("assistant"), QStringLiteral("TransferManager::startServer")));
    } else if (toChinese) {
        messages.append(makeChatMessage(QStringLiteral("user"), QStringLiteral("TransferManager ::startServer")));
        messages.append(makeChatMessage(QStringLiteral("assistant"), QStringLiteral("传输管理器::启动服务")));
        messages.append(makeChatMessage(QStringLiteral("user"), QStringLiteral("devicePtr ->syncStatus()")));
        messages.append(makeChatMessage(QStringLiteral("assistant"), QStringLiteral("设备指针->同步状态()")));
    }
    messages.append(makeChatMessage(QStringLiteral("user"), preprocessTranslationInput(trimmed)));

    QJsonObject options;
    options.insert(QStringLiteral("temperature"), profile.temperature);
    options.insert(QStringLiteral("top_p"), profile.topP);
    options.insert(QStringLiteral("repeat_penalty"), profile.repeatPenalty);
    options.insert(QStringLiteral("num_predict"), profile.numPredict);

    QJsonObject payload;
    payload.insert(QStringLiteral("model"), model);
    payload.insert(QStringLiteral("stream"), false);
    payload.insert(QStringLiteral("options"), options);
    payload.insert(QStringLiteral("messages"), messages);

    QNetworkRequest req(apiUrl(QStringLiteral("/api/chat")));
    req.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/json"));
    req.setTransferTimeout(90000);

    QNetworkReply *reply = m_nam->post(req, QJsonDocument(payload).toJson(QJsonDocument::Compact));
    connect(reply, &QNetworkReply::finished, this, [this, reply, requestId]() {
        const QByteArray body = reply->readAll();
        const bool netOk = (reply->error() == QNetworkReply::NoError);
        const QString err = netOk ? QString() : extractErrorMessage(reply, body);
        reply->deleteLater();

        if (!netOk) {
            emit translationFinished(requestId, false, {}, err);
            return;
        }
        emit translationFinished(requestId, true, postprocessTranslationOutput(extractChatContent(body)), {});
    });
}

} // namespace landrop
