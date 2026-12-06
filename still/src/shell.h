#pragma once
#include <QImage>
#include <QLockFile>
#include <QObject>
#include <QPointer>
#include <QQmlApplicationEngine>
#include <QQmlPropertyMap>
#include <QQuickWindow>
#include <QSettings>
#include <functional>
#include <memory>
#include "editor.h"

struct Options {
    QString mode = "gui", file, path;
    int delay = 0;
    bool clipboard = false, raw = false, geometry = false, pin = false, onSelect = false, lastRegion = false, cursor = false;
    QRect region;
};

// Everything outside the drawing: capturing, files, clipboard and windows.
class Shell : public QObject {
    Q_OBJECT
    Q_PROPERTY(QQmlPropertyMap *settings READ settings CONSTANT)
    Q_PROPERTY(QStringList history READ history NOTIFY historyChanged)
    Q_PROPERTY(QRectF pinArea MEMBER m_pinArea CONSTANT)
public:
    Shell(const Options &options, QQmlApplicationEngine *engine, QObject *parent = nullptr);

    int runHeadless(); // full and screen, without any window
    bool start();      // gui, open and history
    static QImage grab(const QString &output, bool cursor, QString *error);
    static QString focusedOutput();

    QQmlPropertyMap *settings() { return &m_settings; }
    QStringList history() const;
    QImage pinned() const { return m_pin; }

    Q_INVOKABLE void ready(Editor *editor, QQuickWindow *window);
    Q_INVOKABLE void readyPin(QQuickWindow *window);
    Q_INVOKABLE void readyHistory(QQuickWindow *window);
    Q_INVOKABLE void setPinMask(QQuickWindow *window, const QRectF &r);
    Q_INVOKABLE void selected();
    Q_INVOKABLE void accept();
    Q_INVOKABLE void copy();
    Q_INVOKABLE void save();
    Q_INVOKABLE void saveAs();
    Q_INVOKABLE void pin();
    Q_INVOKABLE void openWith();
    Q_INVOKABLE void upload();
    Q_INVOKABLE void readText();
    Q_INVOKABLE bool copyText(const QString &text);
    Q_INVOKABLE void cancel();
    Q_INVOKABLE void copyPin();
    Q_INVOKABLE void savePin();
    Q_INVOKABLE void copyFile(const QString &path);
    Q_INVOKABLE void editFile(const QString &path);
    Q_INVOKABLE void removeFile(const QString &path);
    Q_INVOKABLE void clearHistory();

signals:
    void toast(QString text);
    void historyChanged();

private:
    void overlay(QQuickWindow *window, bool keyboard, const QString &scope);
    bool toClipboard(const QByteArray &data, const QString &type);
    static QByteArray png(const QImage &image);
    QString newPath(const QString &wanted = {}) const;
    QString write(const QImage &image, const QString &path); // the error, or nothing
    QString keep(const QImage &image);                       // the history copy's path
    void notify(const QString &title, const QString &body = {}, const QString &icon = {});
    void fail(const QString &what);
    void done(int code = 0);
    void portal(const QString &interface, const QString &method, QVariantList args, QVariantMap options,
                std::function<void(uint, QVariantMap)> then);
    QImage finish();

    Options m_options;
    QQmlApplicationEngine *m_engine;
    QSettings m_store;
    QQmlPropertyMap m_settings;
    QPointer<Editor> m_editor;
    QPointer<QQuickWindow> m_window;
    QImage m_image, m_pin;
    QRectF m_pinArea;
    QString m_history;
    bool m_isFile = false, m_working = false;
    std::unique_ptr<QLockFile> m_lock;
};

// Receives the one answer a portal request gives.
class PortalReply : public QObject {
    Q_OBJECT
public:
    std::function<void(uint, QVariantMap)> then;
public slots:
    void response(uint code, const QVariantMap &results) { then(code, results); deleteLater(); }
};
