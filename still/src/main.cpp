#include <QCommandLineParser>
#include <QFileInfo>
#include <QGuiApplication>
#include <QQmlContext>
#include <QQuickImageProvider>
#include <QRegularExpression>
#include <QThread>
#include "shell.h"
#include "theme.h"

class PinImage : public QQuickImageProvider {
public:
    explicit PinImage(Shell *s) : QQuickImageProvider(Image), m_shell(s) {}
    QImage requestImage(const QString &, QSize *size, const QSize &) override {
        *size = m_shell->pinned().size();
        return m_shell->pinned();
    }
private:
    Shell *m_shell;
};

int main(int argc, char **argv) {
    // Whole-screen captures, help and version never need a window.
    for (int i = 1; i < argc; ++i) {
        const QByteArray a(argv[i]);
        if (a == "full" || a == "screen" || a == "-h" || a == "--help" || a == "-v" || a == "--version") qputenv("QT_QPA_PLATFORM", "offscreen");
        if (!a.startsWith('-')) break;
    }
    // The GTK theme plugin only adds startup time: nothing here uses it.
    qputenv("QT_QPA_PLATFORMTHEME", "generic");
    QGuiApplication app(argc, argv);
    app.setApplicationName("still");
    app.setApplicationVersion("0.1.0");
    app.setDesktopFileName("still");
    app.setQuitOnLastWindowClosed(false);

    QCommandLineParser cli;
    cli.setApplicationDescription("screenshots, with drawing.\n\nmodes:\n  gui        pick an area and draw on it (the default)\n  screen     the focused screen\n"
                                  "  full       every screen\n  open FILE  draw on a picture\n  history    recent screenshots");
    cli.addHelpOption();
    cli.addVersionOption();
    cli.addPositionalArgument("mode", "gui, screen, full, open or history", "[mode]");
    cli.addOptions({{{"d", "delay"}, "wait first", "ms"}, {{"c", "clipboard"}, "copy it"}, {{"p", "path"}, "save to this file or folder", "path"},
                    {{"r", "raw"}, "write the png to stdout"}, {{"g", "print-geometry"}, "print WxH+X+Y"}, {"pin", "pin it to the screen"},
                    {{"s", "accept-on-select"}, "finish as soon as an area is picked"}, {"region", "start with this area, in pixels", "WxH+X+Y"},
                    {"last-region", "start with the last area"}, {"cursor", "include the mouse pointer"}});
    cli.process(app);

    Options o;
    const QStringList words = cli.positionalArguments();
    o.mode = words.value(0, "gui");
    auto die = [](const QString &m) { fprintf(stderr, "still: %s\n", qPrintable(m)); return 1; };
    if (!QStringList{"gui", "screen", "full", "open", "history"}.contains(o.mode)) return die("unknown mode: " + o.mode);
    if (o.mode == "open") {
        if (words.size() < 2) return die("open needs a file");
        o.file = QFileInfo(words[1]).absoluteFilePath();
    }
    if (cli.isSet("region")) {
        static const QRegularExpression re("^(\\d+)x(\\d+)\\+(\\d+)\\+(\\d+)$");
        const auto m = re.match(cli.value("region"));
        if (!m.hasMatch()) return die("the region must look like 800x600+100+50");
        o.region = QRect(m.captured(3).toInt(), m.captured(4).toInt(), m.captured(1).toInt(), m.captured(2).toInt());
        if (o.region.isEmpty()) return die("the region is empty");
    }
    o.delay = qBound(0, cli.value("delay").toInt(), 600000);
    o.path = cli.value("path");
    o.clipboard = cli.isSet("clipboard");
    o.raw = cli.isSet("raw");
    o.geometry = cli.isSet("print-geometry");
    o.pin = cli.isSet("pin");
    o.onSelect = cli.isSet("accept-on-select");
    o.lastRegion = cli.isSet("last-region");
    o.cursor = cli.isSet("cursor");
    if (o.delay) QThread::msleep(o.delay);

    qmlRegisterType<Editor>("Still", 1, 0, "Editor");
    Theme theme;
    auto engine = std::make_unique<QQmlApplicationEngine>();
    Shell shell(o, engine.get());
    if (o.mode == "full" || o.mode == "screen") return shell.runHeadless();
    engine->addImageProvider("pin", new PinImage(&shell));
    engine->rootContext()->setContextProperty("theme", &theme);
    engine->rootContext()->setContextProperty("shell", &shell);
    const int code = shell.start() ? app.exec() : 1;
    engine.reset(); // the windows use the shell, so they go first
    return code;
}
