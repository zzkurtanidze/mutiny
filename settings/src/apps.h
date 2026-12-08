#pragma once
#include "section.h"

// Which app opens what.
class Apps : public Section {
    Q_OBJECT
public:
    Apps() = default;
    void refresh() override;
    Q_INVOKABLE void setDefault(const QString &kind, const QString &desktopId);
    Q_INVOKABLE void setTerminal(const QString &name);
    Q_INVOKABLE void setEditor(const QString &name);
    Q_INVOKABLE void install();
    Q_INVOKABLE void remove();

    struct Kind { QString key, label; QStringList mimes; };
    static const QList<Kind> kinds;
    // The apps that say they open each type, from their .desktop files.
    static QHash<QString, QVariantList> scan(const QStringList &directories, QHash<QString, QString> *names = nullptr);
    static QVariantMap parseEntry(const QString &desktopFile);
};
