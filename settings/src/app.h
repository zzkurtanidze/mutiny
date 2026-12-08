#pragma once
#include <QObject>
#include <QVariantMap>

// The window's own helpers: which page was asked for, the clipboard, opening
// things, and the desktop's file picker.
class App : public QObject {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "local.settings")
    Q_PROPERTY(QString page READ page NOTIFY asked)
public:
    explicit App(const QString &page, QObject *parent = nullptr);
    QString page() const { return m_page; }
    // False when another settings window is already open; it was told to show the page.
    bool alone();
    Q_INVOKABLE void copy(const QString &text);
    Q_INVOKABLE void open(const QString &target);
    Q_INVOKABLE void pick(const QString &title, const QString &what);

public slots:
    Q_SCRIPTABLE void show(const QString &page);
    void answered(uint response, const QVariantMap &results);

signals:
    void asked();
    void said(const QString &text);
    void picked(const QString &what, const QString &path);

private:
    QString m_page, m_what, m_request;
};
