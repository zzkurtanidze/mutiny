// settings — everything about this computer in one window.
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QUrl>
#include "app.h"
#include "apps.h"
#include "bluetooth.h"
#include "desktop.h"
#include "displays.h"
#include "input.h"
#include "network.h"
#include "power.h"
#include "sound.h"
#include "system.h"
#include "theme.h"

static const QStringList pages{"wifi", "network", "bluetooth", "displays", "sound", "power", "mouse", "keyboard", "printers", "appearance",
                               "windows", "apps", "notifications", "accessibility", "privacy", "sharing", "accounts", "time", "language", "about"};

int main(int argc, char **argv) {
    QString page;
    for (int i = 1; i < argc; ++i) {
        const QString a = QString::fromLocal8Bit(argv[i]);
        if (a == "-h" || a == "--help") {
            printf("settings [PAGE]\n\npages: %s\n\npress ? inside for the keys\n", qPrintable(pages.join(' ')));
            return 0;
        }
        if (a == "-v" || a == "--version") { puts("settings 0.1.0"); return 0; }
        if (!a.startsWith('-')) page = a.toLower();
    }
    if (!page.isEmpty() && !pages.contains(page)) {
        fprintf(stderr, "settings: no page called %s\npages: %s\n", qPrintable(page), qPrintable(pages.join(' ')));
        return 1;
    }
    // The GTK theme plugin only adds startup time: nothing here uses it.
    qputenv("QT_QPA_PLATFORMTHEME", "generic");
    QGuiApplication app(argc, argv);
    app.setApplicationName("settings");
    app.setApplicationVersion("0.1.0");
    app.setDesktopFileName("local.settings");

    App self(page);
    if (!self.alone()) return 0;

    Theme theme;
    Network network;
    Bluetooth bluetooth;
    Displays displays;
    Sound sound;
    Power power;
    Desktop desktop;
    Input input;
    Apps apps;
    About about;
    Clock clock;
    People people;
    Privacy privacy;
    Printers printers;

    QQmlApplicationEngine engine;
    auto *context = engine.rootContext();
    const QList<QPair<const char *, Section *>> sections{
        {"network", &network}, {"bluetooth", &bluetooth}, {"displays", &displays}, {"sound", &sound}, {"power", &power},
        {"desktop", &desktop}, {"input", &input}, {"apps", &apps}, {"about", &about}, {"clock", &clock},
        {"people", &people}, {"privacy", &privacy}, {"printers", &printers}};
    for (const auto &s : sections) {
        context->setContextProperty(s.first, s.second);
        QObject::connect(s.second, &Section::said, &self, &App::said);
    }
    context->setContextProperty("theme", &theme);
    context->setContextProperty("app", &self);
    engine.load(QUrl("qrc:/Main.qml"));
    return engine.rootObjects().isEmpty() ? 1 : app.exec();
}
