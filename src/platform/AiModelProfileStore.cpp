#include "platform/AiModelProfileStore.h"

#include <QByteArray>
#include <QSettings>

namespace landrop {

namespace {

QString profileGroupPrefix(const QString &modelName)
{
    const QByteArray encoded = modelName.trimmed().toUtf8().toHex();
    return QStringLiteral("ai/profiles/%1").arg(QString::fromLatin1(encoded));
}

QString defaultXiaomiOcrPrompt()
{
    return QStringLiteral(
        "Extract all information from the main body of the document image and represent it in "
        "markdown format, ignoring headers and footers. Tables should be expressed in OTSL "
        "format, formulas in the document should be represented using LATEX format, and the "
        "parsing should be organized according to the reading order. "
        "For mathematical formulas, you MUST use $...$ for inline math and $$...$$ on separate lines "
        "for display math; NEVER use \\(...\\) or \\[...\\], and do not put spaces immediately inside $ delimiters.");
}

QString defaultGenericOcrPrompt()
{
    return QStringLiteral(
        "Extract all text, headings, lists, and tables from this document image in reading order "
        "and format the output as clean Markdown. "
        "For mathematical formulas, you MUST use $...$ for inline math and $$...$$ on separate lines "
        "for display math; NEVER use \\(...\\) or \\[...\\], and do not put spaces immediately inside $ delimiters.");
}

QString defaultTranslatePrompt()
{
    return QStringLiteral(
        "你是一个专业的中英文翻译助手。请将用户输入的所有文本准确、自然地翻译为目标语言"
        "（英文译为简体中文，中文译为自然英文）。注意：即使文本中包含代码类名、函数名、变量名或技术词"
        "（如 TransferManager::），也要将其中的英文词汇准确翻译或给出中文释义，不要原样跳过不译；"
        "保留原有换行与格式。只输出译文，不要添加任何解释或引号。");
}

} // namespace

QVariantMap AiModelProfile::toVariantMap() const
{
    return {
        { QStringLiteral("prompt"), prompt },
        { QStringLiteral("temperature"), temperature },
        { QStringLiteral("topP"), topP },
        { QStringLiteral("repeatPenalty"), repeatPenalty },
        { QStringLiteral("numPredict"), numPredict }
    };
}

AiModelProfile AiModelProfileStore::defaultProfileFor(const QString &modelName, const QString &role)
{
    AiModelProfile p;
    const QString lower = modelName.toLower();
    const bool isOcr = (role == QLatin1String("ocr")) || lower.contains(QLatin1String("ocr")) || lower.contains(QLatin1String("vl"));
    if (isOcr) {
        p.prompt = lower.contains(QLatin1String("xiaomi-ocr")) ? defaultXiaomiOcrPrompt() : defaultGenericOcrPrompt();
        p.temperature = 0.0;
        p.topP = 1.0;
        p.repeatPenalty = 1.0;
        p.numPredict = 4096;
    } else {
        p.prompt = defaultTranslatePrompt();
        p.temperature = 0.1;
        p.topP = 0.85;
        p.repeatPenalty = 1.05;
        p.numPredict = 2048;
    }
    return p;
}

AiModelProfile AiModelProfileStore::load(const QString &modelName, const QString &role)
{
    AiModelProfile p = defaultProfileFor(modelName, role);
    if (modelName.trimmed().isEmpty()) return p;

    QSettings s(QStringLiteral("Lanora"), QStringLiteral("Lanora"));
    const QString prefix = profileGroupPrefix(modelName);
    if (s.contains(prefix + QStringLiteral("/prompt"))) {
        const QString savedPrompt = s.value(prefix + QStringLiteral("/prompt")).toString().trimmed();
        if (!savedPrompt.isEmpty()) p.prompt = savedPrompt;
    }
    if (s.contains(prefix + QStringLiteral("/temperature"))) {
        p.temperature = qBound(0.0, s.value(prefix + QStringLiteral("/temperature")).toDouble(), 1.5);
    }
    if (s.contains(prefix + QStringLiteral("/topP"))) {
        p.topP = qBound(0.05, s.value(prefix + QStringLiteral("/topP")).toDouble(), 1.0);
    }
    if (s.contains(prefix + QStringLiteral("/repeatPenalty"))) {
        p.repeatPenalty = qBound(0.8, s.value(prefix + QStringLiteral("/repeatPenalty")).toDouble(), 1.5);
    }
    if (s.contains(prefix + QStringLiteral("/numPredict"))) {
        p.numPredict = qBound(128, s.value(prefix + QStringLiteral("/numPredict")).toInt(), 16384);
    }
    return p;
}

void AiModelProfileStore::save(const QString &modelName, const QVariantMap &values)
{
    if (modelName.trimmed().isEmpty()) return;
    QSettings s(QStringLiteral("Lanora"), QStringLiteral("Lanora"));
    const QString prefix = profileGroupPrefix(modelName);
    if (values.contains(QStringLiteral("prompt"))) {
        const QString pr = values.value(QStringLiteral("prompt")).toString().trimmed();
        if (!pr.isEmpty()) s.setValue(prefix + QStringLiteral("/prompt"), pr);
    }
    if (values.contains(QStringLiteral("temperature"))) {
        s.setValue(prefix + QStringLiteral("/temperature"),
                   qBound(0.0, values.value(QStringLiteral("temperature")).toDouble(), 1.5));
    }
    if (values.contains(QStringLiteral("topP"))) {
        s.setValue(prefix + QStringLiteral("/topP"),
                   qBound(0.05, values.value(QStringLiteral("topP")).toDouble(), 1.0));
    }
    if (values.contains(QStringLiteral("repeatPenalty"))) {
        s.setValue(prefix + QStringLiteral("/repeatPenalty"),
                   qBound(0.8, values.value(QStringLiteral("repeatPenalty")).toDouble(), 1.5));
    }
    if (values.contains(QStringLiteral("numPredict"))) {
        s.setValue(prefix + QStringLiteral("/numPredict"),
                   qBound(128, values.value(QStringLiteral("numPredict")).toInt(), 16384));
    }
}

void AiModelProfileStore::reset(const QString &modelName)
{
    if (modelName.trimmed().isEmpty()) return;
    QSettings(QStringLiteral("Lanora"), QStringLiteral("Lanora")).remove(profileGroupPrefix(modelName));
}

} // namespace landrop
