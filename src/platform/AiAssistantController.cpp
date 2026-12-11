#include "platform/AiAssistantController.h"
#include "platform/AiModelProfileStore.h"
#include "platform/GlobalHotkeyWatcher.h"
#include "platform/OllamaClient.h"
#include "platform/PdfPageRenderer.h"

#include <QDateTime>
#include <QDesktopServices>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QSettings>
#include <QStandardPaths>
#include <QUuid>

namespace landrop {

namespace {

QString toLocalPath(const QUrl &url)
{
    if (url.isLocalFile()) return url.toLocalFile();
    const QString s = url.toString();
    return s.startsWith(QLatin1String("file:///"), Qt::CaseInsensitive) ? QUrl(s).toLocalFile() : s;
}

QString makeUniqueMarkdownPath(const QString &dirPath, const QString &stem)
{
    QDir dir(dirPath);
    if (!dir.exists()) dir.mkpath(QStringLiteral("."));
    const QString stamp = QDateTime::currentDateTime().toString(QStringLiteral("yyyyMMdd_HHmmss"));
    const QString cleanStem = stem.trimmed().isEmpty() ? QStringLiteral("OCR_Result") : stem.trimmed();
    QString candidate = dir.filePath(QStringLiteral("%1_%2.md").arg(cleanStem, stamp));
    if (!QFileInfo::exists(candidate)) return candidate;
    for (int i = 1; i < 100; ++i) {
        candidate = dir.filePath(QStringLiteral("%1_%2 (%3).md").arg(cleanStem, stamp).arg(i));
        if (!QFileInfo::exists(candidate)) return candidate;
    }
    return candidate;
}

} // namespace

AiAssistantController::AiAssistantController(QObject *parent)
    : QObject(parent)
    , m_ollama(new OllamaClient(this))
    , m_pdfRenderer(new PdfPageRenderer(this))
    , m_hotkey(new GlobalHotkeyWatcher(this))
{
    QSettings s;
    m_ollamaUrl = s.value(QStringLiteral("ai/ollamaUrl"), QStringLiteral("http://127.0.0.1:11434")).toString().trimmed();
    if (m_ollamaUrl.isEmpty()) m_ollamaUrl = QStringLiteral("http://127.0.0.1:11434");
    const QString eng = s.value(QStringLiteral("ai/ocrEngine"), QStringLiteral("system")).toString();
    m_ocrEngine = (eng == QLatin1String("ollama")) ? QStringLiteral("ollama") : QStringLiteral("system");
    m_ocrModel = s.value(QStringLiteral("ai/ocrModel"), QStringLiteral("longwayxu/xiaomi-ocr-0:bf16")).toString().trimmed();
    if (m_ocrModel.isEmpty()) m_ocrModel = QStringLiteral("longwayxu/xiaomi-ocr-0:bf16");
    m_translateModel = s.value(QStringLiteral("ai/translateModel"), QStringLiteral("qwen2.5:3b")).toString().trimmed();
    if (m_translateModel.isEmpty()) m_translateModel = QStringLiteral("qwen2.5:3b");
    m_selectionHotkeyEnabled = s.value(QStringLiteral("ai/selectionHotkeyEnabled"), true).toBool();
    m_translateHotkey = s.value(QStringLiteral("ai/translateHotkey"), QStringLiteral("Ctrl+Alt+T")).toString().trimmed();
    if (m_translateHotkey.isEmpty()) m_translateHotkey = QStringLiteral("Ctrl+Alt+T");
    m_screenshotHotkeyEnabled = s.value(QStringLiteral("ai/screenshotHotkeyEnabled"), true).toBool();
    m_screenshotHotkey = s.value(QStringLiteral("ai/screenshotHotkey"), QStringLiteral("Ctrl+Alt+A")).toString().trimmed();
    if (m_screenshotHotkey.isEmpty()) m_screenshotHotkey = QStringLiteral("Ctrl+Alt+A");

    const QStringList defaultLangs{QStringLiteral("中文"), QStringLiteral("英文")};
    m_supportedLanguages = s.value(QStringLiteral("ai/supportedLanguages"), defaultLangs).toStringList();
    if (m_supportedLanguages.isEmpty()) m_supportedLanguages = defaultLangs;
    m_sourceLanguage = s.value(QStringLiteral("ai/sourceLanguage"), QStringLiteral("自动检测")).toString().trimmed();
    if (m_sourceLanguage.isEmpty()) m_sourceLanguage = QStringLiteral("自动检测");
    m_targetLanguage = s.value(QStringLiteral("ai/targetLanguage"), QStringLiteral("中文")).toString().trimmed();
    if (!m_supportedLanguages.contains(m_targetLanguage)) m_targetLanguage = m_supportedLanguages.first();

    m_ollama->setBaseUrl(m_ollamaUrl);
    connect(m_hotkey, &GlobalHotkeyWatcher::registrationFailed, this, &AiAssistantController::hotkeyConflict);
    m_hotkey->setTranslateConfig(m_selectionHotkeyEnabled, m_translateHotkey);
    m_hotkey->setScreenshotConfig(m_screenshotHotkeyEnabled, m_screenshotHotkey);

    connect(m_ollama, &OllamaClient::modelsFetched, this, [this](bool ok, const QStringList &models, const QString &err) {
        if (m_refreshingModels) {
            m_refreshingModels = false;
            emit busyStateChanged();
        }
        if (ok) {
            m_availableModels = models;
            emit availableModelsChanged();
        }
        emit modelsRefreshed(ok, err);
        const QString feedback = ok
            ? QStringLiteral("模型列表已刷新，共发现 %1 个本地模型").arg(m_availableModels.size())
            : QStringLiteral("Ollama 连接失败: %1").arg(err.isEmpty() ? QStringLiteral("未知错误") : err);
        emit modelRefreshFeedback(ok, m_availableModels.size(), feedback);
    });

    connect(m_ollama, &OllamaClient::ocrFinished, this, [this](const QString &reqId, bool ok, const QString &md, const QString &err) {
        if (reqId == QLatin1String("test_ocr")) {
            m_testingOcrModel = false;
            emit busyStateChanged();
            const QString preview = md.simplified().left(32);
            const bool usable = ok && !preview.isEmpty();
            const QString msg = usable
                ? QStringLiteral("OCR 模型 %1 可用（测试输出: %2）").arg(m_ocrModel, preview)
                : QStringLiteral("OCR 模型 %1 不可用: %2").arg(
                    m_ocrModel,
                    !err.isEmpty() ? err : QStringLiteral("模型返回为空，可能不支持图像识别"));
            emit modelTestFinished(QStringLiteral("ocr"), m_ocrModel, usable, msg);
            return;
        }
        if (reqId == QLatin1String("screenshot")) {
            emit screenshotOcrFinished(ok, md, err);
            return;
        }
        if (reqId.startsWith(QLatin1String("doc_"))) {
            if (!ok) {
                finishDocumentOcr(false, err);
                return;
            }
            m_docPageMarkdowns.append(md);
            ++m_docPageIndex;
            startNextDocumentPage();
        }
    });

    connect(m_ollama, &OllamaClient::translationFinished, this, [this](const QString &reqId, bool ok, const QString &out, const QString &err) {
        if (reqId == QLatin1String("test_translate")) {
            m_testingTranslateModel = false;
            emit busyStateChanged();
            const QString preview = out.simplified().left(32);
            const bool usable = ok && !preview.isEmpty();
            const QString msg = usable
                ? QStringLiteral("翻译模型 %1 可用（Hello -> %2）").arg(m_translateModel, preview)
                : QStringLiteral("翻译模型 %1 不可用: %2").arg(
                    m_translateModel,
                    !err.isEmpty() ? err : QStringLiteral("模型返回为空"));
            emit modelTestFinished(QStringLiteral("translate"), m_translateModel, usable, msg);
            return;
        }
        m_busyTranslate = false;
        emit busyStateChanged();
        emit translationFinished(ok, out, err);
    });

    connect(m_pdfRenderer, &PdfPageRenderer::finished, this, [this](bool ok, const QStringList &pages, const QString &err) {
        if (!ok || pages.isEmpty()) {
            finishDocumentOcr(false, err.isEmpty() ? QStringLiteral("PDF 渲染失败") : err);
            return;
        }
        m_docPages = pages;
        m_previewPageUrls.clear();
        for (const QString &p : pages) {
            m_previewPageUrls.append(QUrl::fromLocalFile(p).toString());
        }
        emit previewPageUrlsChanged();
        m_docPageIndex = 0;
        startNextDocumentPage();
    });

    connect(m_hotkey, &GlobalHotkeyWatcher::selectionCaptured, this, [this](const QString &text) {
        emit globalSelectionTranslateRequested(text);
    });
    connect(m_hotkey, &GlobalHotkeyWatcher::screenshotRequested, this, &AiAssistantController::globalScreenshotRequested);

#ifdef Q_OS_WIN
    m_ollama->fetchModels();
#endif
}

AiAssistantController::~AiAssistantController()
{
    cleanupPdfTempDir();
}

QString AiAssistantController::ocrOutputDir() const
{
    const QString saved = QSettings().value(QStringLiteral("ai/ocrOutputDir")).toString().trimmed();
    if (!saved.isEmpty()) return saved;
    QString docs = QStandardPaths::writableLocation(QStandardPaths::DocumentsLocation);
    if (docs.isEmpty()) docs = QDir::homePath();
    return QDir(docs).filePath(QStringLiteral("Lanora/OCR"));
}

void AiAssistantController::setOllamaUrl(const QString &url)
{
    const QString trimmed = url.trimmed();
    if (trimmed.isEmpty() || trimmed == m_ollamaUrl) return;
    m_ollamaUrl = trimmed;
    QSettings().setValue(QStringLiteral("ai/ollamaUrl"), m_ollamaUrl);
    m_ollama->setBaseUrl(m_ollamaUrl);
    emit settingsChanged();
}

void AiAssistantController::setOcrEngine(const QString &engine)
{
    const QString norm = (engine == QLatin1String("ollama")) ? QStringLiteral("ollama") : QStringLiteral("system");
    if (norm == m_ocrEngine) return;
    m_ocrEngine = norm;
    QSettings().setValue(QStringLiteral("ai/ocrEngine"), m_ocrEngine);
    emit settingsChanged();
}

void AiAssistantController::setOcrModel(const QString &model)
{
    const QString trimmed = model.trimmed();
    if (trimmed.isEmpty() || trimmed == m_ocrModel) return;
    m_ocrModel = trimmed;
    QSettings().setValue(QStringLiteral("ai/ocrModel"), m_ocrModel);
    emit settingsChanged();
}

void AiAssistantController::setTranslateModel(const QString &model)
{
    const QString trimmed = model.trimmed();
    if (trimmed.isEmpty() || trimmed == m_translateModel) return;
    m_translateModel = trimmed;
    QSettings().setValue(QStringLiteral("ai/translateModel"), m_translateModel);
    emit settingsChanged();
}

QVariantMap AiAssistantController::getModelProfile(const QString &modelName, const QString &role) const
{
    const QString effectiveRole = !role.isEmpty()
        ? role
        : (modelName == m_ocrModel ? QStringLiteral("ocr") : QStringLiteral("translate"));
    return AiModelProfileStore::load(modelName, effectiveRole).toVariantMap();
}

void AiAssistantController::saveModelProfile(const QString &modelName, const QVariantMap &profile)
{
    AiModelProfileStore::save(modelName, profile);
    emit settingsChanged();
}

void AiAssistantController::resetModelProfile(const QString &modelName, const QString &role)
{
    Q_UNUSED(role)
    AiModelProfileStore::reset(modelName);
    emit settingsChanged();
}

void AiAssistantController::setOcrOutputDir(const QString &dir)
{
    const QString trimmed = dir.trimmed();
    if (trimmed.isEmpty() || trimmed == ocrOutputDir()) return;
    QSettings().setValue(QStringLiteral("ai/ocrOutputDir"), trimmed);
    emit settingsChanged();
}

void AiAssistantController::setSelectionHotkeyEnabled(bool enabled)
{
    if (m_selectionHotkeyEnabled == enabled) return;
    m_selectionHotkeyEnabled = enabled;
    QSettings().setValue(QStringLiteral("ai/selectionHotkeyEnabled"), m_selectionHotkeyEnabled);
    m_hotkey->setTranslateConfig(m_selectionHotkeyEnabled, m_translateHotkey);
    emit settingsChanged();
}

void AiAssistantController::setTranslateHotkey(const QString &shortcut)
{
    const QString trimmed = shortcut.trimmed();
    if (trimmed.isEmpty() || trimmed == m_translateHotkey) return;
    if (m_screenshotHotkeyEnabled && trimmed.compare(m_screenshotHotkey, Qt::CaseInsensitive) == 0) {
        emit hotkeyConflict(QStringLiteral("翻译快捷键与截图快捷键不能相同"));
        return;
    }
    m_translateHotkey = trimmed;
    QSettings().setValue(QStringLiteral("ai/translateHotkey"), m_translateHotkey);
    m_hotkey->setTranslateConfig(m_selectionHotkeyEnabled, m_translateHotkey);
    emit settingsChanged();
}

void AiAssistantController::setScreenshotHotkeyEnabled(bool enabled)
{
    if (m_screenshotHotkeyEnabled == enabled) return;
    m_screenshotHotkeyEnabled = enabled;
    QSettings().setValue(QStringLiteral("ai/screenshotHotkeyEnabled"), m_screenshotHotkeyEnabled);
    m_hotkey->setScreenshotConfig(m_screenshotHotkeyEnabled, m_screenshotHotkey);
    emit settingsChanged();
}

void AiAssistantController::setScreenshotHotkey(const QString &shortcut)
{
    const QString trimmed = shortcut.trimmed();
    if (trimmed.isEmpty() || trimmed == m_screenshotHotkey) return;
    if (m_selectionHotkeyEnabled && trimmed.compare(m_translateHotkey, Qt::CaseInsensitive) == 0) {
        emit hotkeyConflict(QStringLiteral("截图快捷键与翻译快捷键不能相同"));
        return;
    }
    m_screenshotHotkey = trimmed;
    QSettings().setValue(QStringLiteral("ai/screenshotHotkey"), m_screenshotHotkey);
    m_hotkey->setScreenshotConfig(m_screenshotHotkeyEnabled, m_screenshotHotkey);
    emit settingsChanged();
}

void AiAssistantController::setSourceLanguage(const QString &language)
{
    const QString trimmed = language.trimmed();
    if (trimmed.isEmpty() || trimmed == m_sourceLanguage) return;
    m_sourceLanguage = trimmed;
    QSettings().setValue(QStringLiteral("ai/sourceLanguage"), m_sourceLanguage);
    emit settingsChanged();
}

void AiAssistantController::setTargetLanguage(const QString &language)
{
    const QString trimmed = language.trimmed();
    if (trimmed.isEmpty() || trimmed == m_targetLanguage) return;
    m_targetLanguage = trimmed;
    QSettings().setValue(QStringLiteral("ai/targetLanguage"), m_targetLanguage);
    emit settingsChanged();
}

void AiAssistantController::swapTranslationLanguages()
{
    const QString prevSource = m_sourceLanguage;
    const QString prevTarget = m_targetLanguage;
    if (prevSource == QStringLiteral("自动检测")) {
        m_sourceLanguage = prevTarget;
        for (const QString &lang : std::as_const(m_supportedLanguages)) {
            if (lang != prevTarget) {
                m_targetLanguage = lang;
                break;
            }
        }
    } else {
        m_sourceLanguage = prevTarget;
        m_targetLanguage = prevSource;
    }
    QSettings s;
    s.setValue(QStringLiteral("ai/sourceLanguage"), m_sourceLanguage);
    s.setValue(QStringLiteral("ai/targetLanguage"), m_targetLanguage);
    emit settingsChanged();
}

void AiAssistantController::addSupportedLanguage(const QString &language)
{
    const QString trimmed = language.trimmed();
    if (trimmed.isEmpty() || trimmed == QStringLiteral("自动检测") || m_supportedLanguages.contains(trimmed)) return;
    m_supportedLanguages.append(trimmed);
    QSettings().setValue(QStringLiteral("ai/supportedLanguages"), m_supportedLanguages);
    emit supportedLanguagesChanged();
}

void AiAssistantController::removeSupportedLanguage(const QString &language)
{
    if (m_supportedLanguages.size() <= 2) return;
    if (!m_supportedLanguages.removeOne(language)) return;
    QSettings s;
    s.setValue(QStringLiteral("ai/supportedLanguages"), m_supportedLanguages);
    bool changed = false;
    if (m_targetLanguage == language) {
        m_targetLanguage = m_supportedLanguages.first();
        s.setValue(QStringLiteral("ai/targetLanguage"), m_targetLanguage);
        changed = true;
    }
    if (m_sourceLanguage == language) {
        m_sourceLanguage = QStringLiteral("自动检测");
        s.setValue(QStringLiteral("ai/sourceLanguage"), m_sourceLanguage);
        changed = true;
    }
    emit supportedLanguagesChanged();
    if (changed) emit settingsChanged();
}

QString AiAssistantController::localPathFromUrl(const QUrl &url)
{
    return QDir::toNativeSeparators(toLocalPath(url));
}

void AiAssistantController::refreshModels()
{
    if (m_refreshingModels) return;
    m_refreshingModels = true;
    emit busyStateChanged();
    m_ollama->fetchModels();
}

void AiAssistantController::testOcrModel()
{
    if (m_testingOcrModel) return;
    if (m_ocrModel.trimmed().isEmpty()) {
        emit modelTestFinished(QStringLiteral("ocr"), m_ocrModel, false, QStringLiteral("请先选择 OCR 模型"));
        return;
    }
    m_testingOcrModel = true;
    emit busyStateChanged();
    const AiModelProfile profile = AiModelProfileStore::load(m_ocrModel, QStringLiteral("ocr"));
    m_ollama->testVisionModel(m_ocrModel, profile, QStringLiteral("test_ocr"));
}

void AiAssistantController::testTranslateModel()
{
    if (m_testingTranslateModel) return;
    if (m_translateModel.trimmed().isEmpty()) {
        emit modelTestFinished(QStringLiteral("translate"), m_translateModel, false, QStringLiteral("请先选择翻译模型"));
        return;
    }
    m_testingTranslateModel = true;
    emit busyStateChanged();
    AiModelProfile profile = AiModelProfileStore::load(m_translateModel, QStringLiteral("translate"));
    profile.numPredict = qMin(profile.numPredict, 32);
    m_ollama->translateText(m_translateModel, QStringLiteral("Hello"), QStringLiteral("英文"), QStringLiteral("中文"), profile, QStringLiteral("test_translate"));
}

void AiAssistantController::recognizeScreenshotWithOllama(const QUrl &imageUrl)
{
    const AiModelProfile profile = AiModelProfileStore::load(m_ocrModel, QStringLiteral("ocr"));
    m_ollama->recognizeImage(m_ocrModel, toLocalPath(imageUrl), profile, QStringLiteral("screenshot"));
}

void AiAssistantController::processDocumentOcr(const QUrl &fileUrl)
{
    if (m_busyOcr) return;
    const QString localPath = toLocalPath(fileUrl);
    qInfo() << "[OCR] processDocumentOcr" << fileUrl << "->" << localPath;
    fflush(stderr);
    const QFileInfo fi(localPath);
    if (!fi.exists()) {
        emit documentOcrFinished(false, {}, {}, QStringLiteral("文件不存在: %1").arg(localPath));
        return;
    }

    const QString ext = fi.suffix().toLower();
    static const QStringList kImgExts{ QStringLiteral("png"), QStringLiteral("jpg"), QStringLiteral("jpeg"),
                                       QStringLiteral("bmp"), QStringLiteral("webp"), QStringLiteral("tif"), QStringLiteral("tiff") };
    if (ext != QLatin1String("pdf") && !kImgExts.contains(ext)) {
        emit documentOcrFinished(false, {}, {}, QStringLiteral("仅支持拖入图片或 PDF 文件"));
        return;
    }

    cleanupPdfTempDir();
    m_docPages.clear();
    m_previewPageUrls.clear();
    emit previewPageUrlsChanged();
    m_docPageMarkdowns.clear();
    m_docPageIndex = 0;
    m_docTitle = fi.completeBaseName();
    m_busyOcr = true;
    emit busyStateChanged();

    if (ext == QLatin1String("pdf")) {
        emit documentOcrProgress(QStringLiteral("正在将 PDF 转换为页面图像..."));
        const QString baseTmp = QStandardPaths::writableLocation(QStandardPaths::TempLocation);
        m_pdfTempDir = QDir(baseTmp).filePath(QStringLiteral("lanora_pdf_%1").arg(QUuid::createUuid().toString(QUuid::Id128).left(8)));
        m_pdfRenderer->renderPdfAsync(localPath, m_pdfTempDir);
    } else {
        m_docPages << localPath;
        m_previewPageUrls << QUrl::fromLocalFile(localPath).toString();
        qInfo() << "[OCR] step1 previewPageUrls=" << m_previewPageUrls;
        fflush(stderr);
        emit previewPageUrlsChanged();
        qInfo() << "[OCR] step2 calling startNextDocumentPage";
        fflush(stderr);
        startNextDocumentPage();
    }
}

void AiAssistantController::startNextDocumentPage()
{
    if (m_docPageIndex >= m_docPages.size()) {
        finishDocumentOcr(true, {});
        return;
    }
    qInfo() << "[OCR] step3 emit documentOcrProgress";
    fflush(stderr);
    emit documentOcrProgress(
        QStringLiteral("正在调用 %1 识别 (%2/%3)...").arg(m_ocrModel).arg(m_docPageIndex + 1).arg(m_docPages.size()));
    qInfo() << "[OCR] step4 load profile";
    fflush(stderr);
    const AiModelProfile profile = AiModelProfileStore::load(m_ocrModel, QStringLiteral("ocr"));
    qInfo() << "[OCR] step5 call recognizeImage";
    fflush(stderr);
    m_ollama->recognizeImage(m_ocrModel, m_docPages.at(m_docPageIndex), profile, QStringLiteral("doc_%1").arg(m_docPageIndex));
    qInfo() << "[OCR] step6 recognizeImage returned";
    fflush(stderr);
}

void AiAssistantController::finishDocumentOcr(bool ok, const QString &error)
{
    // Keep m_pdfTempDir alive until the next OCR run or shutdown so DocumentOcrPane can preview pages side-by-side.
    m_busyOcr = false;
    emit busyStateChanged();

    if (!ok) {
        emit documentOcrFinished(false, {}, {}, error);
        return;
    }

    QString combined;
    if (m_docPageMarkdowns.size() == 1) {
        combined = m_docPageMarkdowns.first();
    } else {
        combined = QStringLiteral("# %1\n\n").arg(m_docTitle);
        for (int i = 0; i < m_docPageMarkdowns.size(); ++i) {
            combined += QStringLiteral("## Page %1\n\n%2\n\n").arg(i + 1).arg(m_docPageMarkdowns.at(i));
        }
    }

    const QString outPath = makeUniqueMarkdownPath(ocrOutputDir(), m_docTitle);
    QFile f(outPath);
    if (!f.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        emit documentOcrFinished(false, {}, combined, QStringLiteral("写入 Markdown 文件失败: %1").arg(outPath));
        return;
    }
    f.write(combined.toUtf8());
    f.close();
    emit documentOcrFinished(true, outPath, combined, {});
}

void AiAssistantController::cleanupPdfTempDir()
{
    if (!m_pdfTempDir.isEmpty()) {
        QDir(m_pdfTempDir).removeRecursively();
        m_pdfTempDir.clear();
    }
}

void AiAssistantController::translateText(const QString &text,
                                          const QString &sourceOrLegacyDir,
                                          const QString &targetLang)
{
    QString src = sourceOrLegacyDir.trimmed();
    QString tgt = targetLang.trimmed();
    if (tgt.isEmpty()) {
        if (src == QLatin1String("en2zh")) {
            src = QStringLiteral("英文");
            tgt = QStringLiteral("中文");
        } else if (src == QLatin1String("zh2en")) {
            src = QStringLiteral("中文");
            tgt = QStringLiteral("英文");
        } else {
            if (src.isEmpty() || src == QLatin1String("auto")) src = m_sourceLanguage;
            tgt = m_targetLanguage;
        }
    }
    m_busyTranslate = true;
    emit busyStateChanged();
    const AiModelProfile profile = AiModelProfileStore::load(m_translateModel, QStringLiteral("translate"));
    m_ollama->translateText(m_translateModel, text, src, tgt, profile, QStringLiteral("translate"));
}

bool AiAssistantController::saveMarkdownFile(const QString &content, const QUrl &destUrl)
{
    const QString path = toLocalPath(destUrl);
    if (path.isEmpty()) return false;
    QFile f(path);
    if (!f.open(QIODevice::WriteOnly | QIODevice::Truncate)) return false;
    f.write(content.toUtf8());
    return true;
}

void AiAssistantController::openLocalPath(const QString &path)
{
    if (!path.isEmpty()) QDesktopServices::openUrl(QUrl::fromLocalFile(path));
}

} // namespace landrop
