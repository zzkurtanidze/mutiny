#pragma once
#include "section.h"

// Mouse, touchpad and keyboard.
class Input : public Section {
    Q_OBJECT
public:
    Input() = default;
    void refresh() override;
    Q_INVOKABLE void set(const QString &option, const QVariant &value);
    Q_INVOKABLE void reset();
    Q_INVOKABLE void setTouchpad(bool on);
    Q_INVOKABLE void addLayout(const QString &code, const QString &variant);
    Q_INVOKABLE void removeLayout(int index);
    Q_INVOKABLE void firstLayout(int index);
    Q_INVOKABLE void editBindings();
    Q_INVOKABLE void inputMethods();

    // Every layout the system knows, with its variants, as picker rows.
    static QVariantList parseLayouts(const QString &evdevList);
    static QVariantList parseBindings(const QString &out);
    static QVariantList chosen(const QString &file, const QVariantList &known);
    static QString layoutsFile(const QVariantList &layouts);
    static const QStringList options;

protected:
    void activated() override;

private:
    void applyLayouts(const QVariantList &layouts);
    QVariantMap m_o;
    QVariantList m_known;
};
