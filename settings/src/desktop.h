#pragma once
#include "section.h"

// How the desktop looks and how windows behave: theme, background, font,
// bar, dock, cursor, and Hyprland's gaps, corners and effects.
class Desktop : public Section {
    Q_OBJECT
public:
    Desktop() = default;
    void refresh() override;
    Q_INVOKABLE void set(const QString &option, const QVariant &value);
    Q_INVOKABLE void reset();
    Q_INVOKABLE void setTheme(const QString &name);
    Q_INVOKABLE void setBackground(const QString &path);
    Q_INVOKABLE void addBackground(const QString &file);
    Q_INVOKABLE void setFont(const QString &name);
    Q_INVOKABLE void setTextSize(int px);
    Q_INVOKABLE void setTransparency(const QString &mode);
    Q_INVOKABLE void setLayout(const QString &name);
    Q_INVOKABLE void setBar(const QString &what, const QString &value);
    Q_INVOKABLE void setDock(const QString &what, const QString &value);
    Q_INVOKABLE void setCursor(const QString &theme, int size);
    Q_INVOKABLE void setReader(bool on);

    static QString slug(const QString &themeName);
    static QVariantMap colors(const QString &toml);
    static const QStringList options;

protected:
    void activated() override { extras(); }

private:
    void extras();
    QVariantMap m_o;
};
