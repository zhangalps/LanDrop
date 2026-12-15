#pragma once

#include <QObject>
#include <QString>
#include <QStringList>
#include <QUrl>
#include <QVariantMap>

namespace landrop {

class GlobalHotkeyWatcher;
class OllamaClient;
class PdfPageRenderer;

/// Coordinates local Ollama OCR (image/PDF -> Markdown) and EN<->ZH translation workflows.
class AiAssistantController : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString ollamaUrl READ ollamaUrl WRITE setOllamaUrl NOTIFY settingsChanged)
    Q_PROPERTY(QString ocrEngine READ ocrEngine WRITE setOcrEngine NOTIFY settingsChanged)
    Q_PROPERTY(QString ocrModel READ ocrModel WRITE setOcrModel NOTIFY settingsChanged)
    Q_PROPERTY(QString translateModel READ translateModel WRITE setTranslateModel NOTIFY settingsChanged)
    Q_PROPERTY(QString ocrOutputDir READ ocrOutputDir WRITE setOcrOutputDir NOTIFY settingsChanged)
    Q_PROPERTY(bool selectionHotkeyEnabled READ selectionHotkeyEnabled WRITE setSelectionHotkeyEnabled NOTIFY settingsChanged)
    Q_PROPERTY(QString translateHotkey READ translateHotkey WRITE setTranslateHotkey NOTIFY settingsChanged)
    Q_PROPERTY(bool screenshotHotkeyEnabled READ screenshotHotkeyEnabled WRITE setScreenshotHotkeyEnabled NOTIFY settingsChanged)
    Q_PROPERTY(QString screenshotHotkey READ screenshotHotkey WRITE setScreenshotHotkey NOTIFY settingsChanged)
    Q_PROPERTY(QStringList availableModels READ availableModels NOTIFY availableModelsChanged)
    Q_PROPERTY(QStringList supportedLanguages READ supportedLanguages NOTIFY supportedLanguagesChanged)
    Q_PROPERTY(QString sourceLanguage READ sourceLanguage WRITE setSourceLanguage NOTIFY settingsChanged)
    Q_PROPERTY(QString targetLanguage READ targetLanguage WRITE setTargetLanguage NOTIFY settingsChanged)
    Q_PROPERTY(QStringList previewPageUrls READ previewPageUrls NOTIFY previewPageUrlsChanged)
    Q_PROPERTY(bool busyOcr READ busyOcr NOTIFY busyStateChanged)
    Q_PROPERTY(bool busyTranslate READ busyTranslate NOTIFY busyStateChanged)
    Q_PROPERTY(bool refreshingModels READ refreshingModels NOTIFY busyStateChanged)
    Q_PROPERTY(bool testingOcrModel READ testingOcrModel NOTIFY busyStateChanged)
    Q_PROPERTY(bool testingTranslateModel READ testingTranslateModel NOTIFY busyStateChanged)

public:
    explicit AiAssistantController(QObject *parent = nullptr);
    ~AiAssistantController() override;

    QString ollamaUrl() const { return m_ollamaUrl; }
    QString ocrEngine() const { return m_ocrEngine; }
    QString ocrModel() const { return m_ocrModel; }
    QString translateModel() const { return m_translateModel; }
    QString ocrOutputDir() const;
    bool selectionHotkeyEnabled() const { return m_selectionHotkeyEnabled; }
    QString translateHotkey() const { return m_translateHotkey; }
    bool screenshotHotkeyEnabled() const { return m_screenshotHotkeyEnabled; }
    QString screenshotHotkey() const { return m_screenshotHotkey; }
    QStringList availableModels() const { return m_availableModels; }
    QStringList supportedLanguages() const { return m_supportedLanguages; }
    QString sourceLanguage() const { return m_sourceLanguage; }
    QString targetLanguage() const { return m_targetLanguage; }
    QStringList previewPageUrls() const { return m_previewPageUrls; }
    bool busyOcr() const { return m_busyOcr; }
    bool busyTranslate() const { return m_busyTranslate; }
    bool refreshingModels() const { return m_refreshingModels; }
    bool testingOcrModel() const { return m_testingOcrModel; }
    bool testingTranslateModel() const { return m_testingTranslateModel; }

    Q_INVOKABLE void setOllamaUrl(const QString &url);
    Q_INVOKABLE void setOcrEngine(const QString &engine);
    Q_INVOKABLE void setOcrModel(const QString &model);
    Q_INVOKABLE void setTranslateModel(const QString &model);
    Q_INVOKABLE QVariantMap getModelProfile(const QString &modelName, const QString &role = {}) const;
    Q_INVOKABLE void saveModelProfile(const QString &modelName, const QVariantMap &profile);
    Q_INVOKABLE void resetModelProfile(const QString &modelName, const QString &role = {});
    Q_INVOKABLE void setOcrOutputDir(const QString &dir);
    Q_INVOKABLE void setSelectionHotkeyEnabled(bool enabled);
    Q_INVOKABLE void setTranslateHotkey(const QString &shortcut);
    Q_INVOKABLE void setScreenshotHotkeyEnabled(bool enabled);
    Q_INVOKABLE void setScreenshotHotkey(const QString &shortcut);
    Q_INVOKABLE void setSourceLanguage(const QString &language);
    Q_INVOKABLE void setTargetLanguage(const QString &language);
    Q_INVOKABLE void swapTranslationLanguages();
    Q_INVOKABLE void addSupportedLanguage(const QString &language);
    Q_INVOKABLE void removeSupportedLanguage(const QString &language);
    Q_INVOKABLE static QString localPathFromUrl(const QUrl &url);

    Q_INVOKABLE void refreshModels();
    Q_INVOKABLE void testOcrModel();
    Q_INVOKABLE void testTranslateModel();
    Q_INVOKABLE void recognizeScreenshotWithOllama(const QUrl &imageUrl);
    Q_INVOKABLE void processDocumentOcr(const QUrl &fileUrl);
    Q_INVOKABLE void translateText(const QString &text,
                                   const QString &sourceOrLegacyDir = {},
                                   const QString &targetLang = {});
    Q_INVOKABLE void suggestNames(const QString &scenario,
                                  const QString &kind = QStringLiteral("auto"));
    Q_INVOKABLE bool saveMarkdownFile(const QString &content, const QUrl &destUrl);
    Q_INVOKABLE void openLocalPath(const QString &path);

signals:
    void settingsChanged();
    void availableModelsChanged();
    void supportedLanguagesChanged();
    void previewPageUrlsChanged();
    void busyStateChanged();
    void modelsRefreshed(bool ok, const QString &error);
    void modelRefreshFeedback(bool ok, int count, const QString &message);
    void modelTestFinished(const QString &role, const QString &modelName, bool ok, const QString &message);
    void screenshotOcrFinished(bool ok, const QString &text, const QString &error);
    void documentOcrProgress(const QString &statusText);
    void documentOcrFinished(bool ok, const QString &mdPath, const QString &markdownText, const QString &error);
    void translationFinished(bool ok, const QString &translatedText, const QString &error);
    void globalSelectionTranslateRequested(const QString &selectedText);
    void globalScreenshotRequested();
    void hotkeyConflict(const QString &message);

private:
    void startNextDocumentPage();
    void finishDocumentOcr(bool ok, const QString &error);
    void cleanupPdfTempDir();

    OllamaClient *m_ollama = nullptr;
    PdfPageRenderer *m_pdfRenderer = nullptr;
    GlobalHotkeyWatcher *m_hotkey = nullptr;

    QString m_ollamaUrl;
    QString m_ocrEngine;
    QString m_ocrModel;
    QString m_translateModel;
    bool m_selectionHotkeyEnabled = true;
    QString m_translateHotkey;
    bool m_screenshotHotkeyEnabled = true;
    QString m_screenshotHotkey;
    QStringList m_availableModels;
    QStringList m_supportedLanguages;
    QString m_sourceLanguage;
    QString m_targetLanguage;
    QStringList m_previewPageUrls;

    bool m_busyOcr = false;
    bool m_busyTranslate = false;
    bool m_refreshingModels = false;
    bool m_testingOcrModel = false;
    bool m_testingTranslateModel = false;

    QString m_docTitle;
    QStringList m_docPages;
    QStringList m_docPageMarkdowns;
    int m_docPageIndex = 0;
    QString m_pdfTempDir;
};

} // namespace landrop
