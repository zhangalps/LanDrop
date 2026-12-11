#pragma once

#include <QString>
#include <QVariantMap>

namespace landrop {

struct AiModelProfile
{
    QString prompt;
    double temperature = 0.1;
    double topP = 0.85;
    double repeatPenalty = 1.05;
    int numPredict = 2048;

    QVariantMap toVariantMap() const;
};

/// Persists per-model inference parameters and prompts independently in QSettings.
class AiModelProfileStore
{
public:
    static AiModelProfile defaultProfileFor(const QString &modelName, const QString &role);
    static AiModelProfile load(const QString &modelName, const QString &role);
    static void save(const QString &modelName, const QVariantMap &values);
    static void reset(const QString &modelName);
};

} // namespace landrop
