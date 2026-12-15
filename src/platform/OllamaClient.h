#pragma once

#include <QObject>
#include <QString>
#include <QStringList>

class QNetworkAccessManager;

namespace landrop {

struct AiModelProfile;

/// Async HTTP client for local Ollama (/api/tags and /api/chat) supporting vision OCR and EN<->ZH translation.
class OllamaClient : public QObject
{
    Q_OBJECT

public:
    explicit OllamaClient(QObject *parent = nullptr);

    void setBaseUrl(const QString &url);
    QString baseUrl() const { return m_baseUrl; }

    void fetchModels();
    void recognizeImage(const QString &model,
                        const QString &imagePath,
                        const AiModelProfile &profile,
                        const QString &requestId);
    void testVisionModel(const QString &model,
                         const AiModelProfile &profile,
                         const QString &requestId);
    void translateText(const QString &model,
                       const QString &text,
                       const QString &sourceLang,
                       const QString &targetLang,
                       const AiModelProfile &profile,
                       const QString &requestId);
    void suggestNames(const QString &model,
                      const QString &scenario,
                      const QString &kind,
                      const AiModelProfile &profile,
                      const QString &requestId);

signals:
    void modelsFetched(bool ok, const QStringList &models, const QString &error);
    void ocrFinished(const QString &requestId, bool ok, const QString &markdownText, const QString &error);
    void translationFinished(const QString &requestId, bool ok, const QString &translatedText, const QString &error);

private:
    QUrl apiUrl(const QString &path) const;
    void postVisionChat(const QString &model,
                        const QByteArray &base64Png,
                        const AiModelProfile &profile,
                        const QString &requestId,
                        int timeoutMs);
    void postChatCompletion(const QString &model,
                            const QJsonArray &messages,
                            const QJsonObject &options,
                            const QString &requestId,
                            bool normalizeCodeTokens);

    QString m_baseUrl = QStringLiteral("http://127.0.0.1:11434");
    QNetworkAccessManager *m_nam = nullptr;
};

} // namespace landrop
