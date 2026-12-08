#include <QDir>
#include <QGuiApplication>
#include <QIcon>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QQmlNetworkAccessManagerFactory>
#include "files.h"
#include "portal.h"
#include "service.h"
#include "theme.h"

// Previews never load anything from the internet.
class Offline : public QNetworkAccessManager {
public:
    using QNetworkAccessManager::QNetworkAccessManager;
protected:
    QNetworkReply *createRequest(Operation op, const QNetworkRequest &r, QIODevice *d) override {
        QNetworkRequest local = r;
        if (!r.url().isLocalFile() && r.url().scheme() != "qrc") local.setUrl(QUrl("file:///nonexistent"));
        return QNetworkAccessManager::createRequest(op, local, d);
    }
};
class OfflineFactory : public QQmlNetworkAccessManagerFactory {
public:
    QNetworkAccessManager *create(QObject *parent) override { return new Offline(parent); }
};

template <class T> static int serve(int argc, char **argv) {
    QCoreApplication app(argc, argv);
    T service;
    return service.start() ? app.exec() : 1;
}

int main(int argc, char **argv) {
    qputenv("QT_QPA_PLATFORMTHEME", "generic");
    const QByteArray how = argc > 1 ? argv[1] : "";
    if (how == "--service") return serve<Service>(argc, argv);
    if (how == "--portal") return serve<Portal>(argc, argv);
    const bool picking = how == "--pick"; // the question comes in on stdin, the answer goes to stdout
    QGuiApplication app(argc, argv);
    app.setApplicationName("files");
    app.setDesktopFileName(picking ? "local.files.pick" : "local.files");
    QString arg = app.arguments().value(1);
    const bool select = arg == "--select"; // show a folder in its parent, rather than go in
    if (select || arg == "--") arg = app.arguments().value(2);
    if (arg == "-h" || arg == "--help") { puts("files [FOLDER or FILE]\n\npress ? inside for the keys"); return 0; }
    if (arg.startsWith("file:")) arg = QUrl(arg).toLocalFile();
    Theme theme;
    Files files;
    files.theme = &theme;
    if (picking) {
        QFile in;
        const QVariantMap ask = in.open(stdin, QIODevice::ReadOnly) ? QJsonDocument::fromJson(in.readAll()).object().toVariantMap() : QVariantMap();
        if (ask.isEmpty() || !files.startPick(ask)) return 2;
    }
    const QFileInfo f(arg.isEmpty() ? QDir::homePath() : arg);
    if (!picking && !(f.isDir() && !select ? files.go(f.absoluteFilePath()) : files.go(f.absolutePath(), f.absoluteFilePath())) && !files.go(QDir::homePath())) return 1;
    OfflineFactory offline;
    QQmlApplicationEngine engine;
    engine.setNetworkAccessManagerFactory(&offline);
    engine.rootContext()->setContextProperty("theme", &theme);
    engine.rootContext()->setContextProperty("files", &files);
    engine.load(QUrl("qrc:/Main.qml"));
    return engine.rootObjects().isEmpty() ? 2 : app.exec();
}
