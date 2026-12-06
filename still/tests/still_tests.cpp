#include <QPainter>
#include <QQmlContext>
#include <QQuickImageProvider>
#include <QStyleHints>
#include <QtTest>
#include "shell.h"
#include "theme.h"

static QString fake(const QString &n) { return qEnvironmentVariable("FAKE") + "/" + n; }
static QByteArray read(const QString &n) { QFile f(fake(n)); return f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray(); }

class PinImage : public QQuickImageProvider {
public:
    Shell *s;
    explicit PinImage(Shell *shell) : QQuickImageProvider(Image), s(shell) {}
    QImage requestImage(const QString &, QSize *size, const QSize &) override { *size = s->pinned().size(); return s->pinned(); }
};

// One running app, with its window and editor.
struct App {
    Theme theme;
    std::unique_ptr<Shell> shell;
    QQmlApplicationEngine engine; // after the shell, so it goes first
    QQuickWindow *win = nullptr;
    Editor *ed = nullptr;
    explicit App(Options o = {}) {
        shell = std::make_unique<Shell>(o, &engine);
        engine.addImageProvider("pin", new PinImage(shell.get()));
        engine.rootContext()->setContextProperty("theme", &theme);
        engine.rootContext()->setContextProperty("shell", shell.get());
        if (!shell->start()) return;
        take();
        ed = win->findChild<Editor *>();
        if (ed) { win->resize(1536, 960); QTest::qWait(80); }
    }
    void take() { win = qobject_cast<QQuickWindow *>(engine.rootObjects().last()); }
    void drag(QPoint a, QPoint b, Qt::KeyboardModifiers m = {}) {
        QTest::mousePress(win, Qt::LeftButton, m, a);
        for (int i = 1; i <= 8; ++i) QTest::mouseMove(win, a + (b - a) * i / 8), QTest::qWait(2);
        QTest::mouseRelease(win, Qt::LeftButton, m, b);
        QTest::qWait(QGuiApplication::styleHints()->mouseDoubleClickInterval() + 20);
    }
    void key(Qt::Key k, Qt::KeyboardModifiers m = {}) { QTest::keyClick(win, k, m); QTest::qWait(10); }
    void shot(const QString &name) {
        QTest::qWait(60);
        const QString dir = qEnvironmentVariable("SHOTS");
        if (!dir.isEmpty()) win->grabWindow().save(dir + "/" + name + ".png");
    }
};

class Tests : public QObject {
    Q_OBJECT
    QImage screen;
private slots:
    void initTestCase() {
        screen = QImage(1920, 1200, QImage::Format_RGB32);
        QPainter p(&screen);
        QLinearGradient g(0, 0, 1920, 1200);
        g.setColorAt(0, "#26332b"); g.setColorAt(1, "#6f8a7a");
        p.fillRect(screen.rect(), g);
        p.fillRect(360, 200, 1200, 700, QColor("#f4f6f3"));
        QFont f("Inter"); f.setPixelSize(30); p.setFont(f); p.setPen(QColor("#222222"));
        for (int i = 0; i < 12; ++i) p.drawText(410, 270 + i * 50, QString("line %1 of a made up page with some words in it").arg(i + 1));
        p.end();
        QVERIFY(screen.save(fake("screen.ppm"), "PPM"));
        qmlRegisterType<Editor>("Still", 1, 0, "Editor");
        QGuiApplication::styleHints()->setMouseDoubleClickInterval(60);
    }
    void init() { QDir(QDir::homePath()).removeRecursively(); QDir().mkpath(QDir::homePath()); QFile::remove(fake("clip")); QFile::remove(fake("notes")); }

    void selectAndCopy() {
        App a;
        QVERIFY(a.ed);
        QVERIFY(a.ed);
        a.shot("1-start");
        a.drag({400, 240}, {1000, 600});
        QCOMPARE(a.ed->region(), QRect(500, 300, 750, 450));
        a.key(Qt::Key_Return);
        QCOMPARE(read("clip.type").trimmed(), QByteArray("image/png"));
        const QImage got = QImage::fromData(read("clip"));
        QCOMPARE(got.size(), QSize(750, 450));
        QCOMPARE(got.convertToFormat(QImage::Format_RGB32), screen.copy(500, 300, 750, 450));
        QCOMPARE(a.shell->history().size(), 1);
        QVERIFY(!a.win->isVisible());
    }
    void everyTool() {
        App a;
        QVERIFY(a.ed);
        a.drag({320, 180}, {1220, 700});
        struct { Qt::Key k; const char *name; } tools[] = {{Qt::Key_P, "pencil"}, {Qt::Key_D, "line"}, {Qt::Key_A, "arrow"}, {Qt::Key_S, "rect"}, {Qt::Key_R, "box"}, {Qt::Key_C, "circle"},
                                                          {Qt::Key_M, "marker"}, {Qt::Key_N, "counter"}, {Qt::Key_B, "pixelate"}, {Qt::Key_V, "blur"}, {Qt::Key_I, "invert"}};
        int i = 0;
        for (auto &t : tools) {
            a.key(t.k);
            QCOMPARE(a.ed->tool(), QString(t.name));
            const QPoint at(350 + (i % 4) * 215, 210 + (i / 4) * 150);
            const QImage before = a.ed->result();
            a.drag(at, at + QPoint(150, 90));
            QCOMPARE(a.ed->marks().size(), ++i);
            QVERIFY2(a.ed->result() != before, t.name);
            if (t.k == Qt::Key_N) QCOMPARE(a.ed->marks().last().number, 1);
        }
        a.key(Qt::Key_T);
        QTest::mouseClick(a.win, Qt::LeftButton, {}, {1000, 560});
        QTest::qWait(30);
        for (char c : QByteArray("psst q")) QTest::keyClick(a.win, c);
        QTest::keyClick(a.win, Qt::Key_Z);
        a.shot("2-typing");
        a.key(Qt::Key_Escape);
        QCOMPARE(a.ed->marks().size(), 12);
        QCOMPARE(a.ed->marks().last().text, QString("psst qz"));
        QCOMPARE(a.ed->tool(), QString("text"));
        a.shot("3-tools");
        for (int n = 0; n < 12; ++n) a.key(Qt::Key_Z, Qt::ControlModifier);
        QCOMPARE(a.ed->marks().size(), 0);
        for (int n = 0; n < 12; ++n) a.key(Qt::Key_Z, Qt::ControlModifier | Qt::ShiftModifier);
        QCOMPARE(a.ed->marks().size(), 12);
    }
    void moveRestyleDelete() {
        App a;
        QVERIFY(a.ed);
        a.drag({320, 180}, {1220, 700});
        a.key(Qt::Key_R);
        a.drag({400, 300}, {500, 400});
        a.key(Qt::Key_R); // put the tool away
        QCOMPARE(a.ed->tool(), QString());
        a.drag({450, 350}, {550, 350});
        QCOMPARE(a.ed->marks()[0].pts.boundingRect().toRect(), QRect(625, 375, 125, 125));
        QVERIFY(a.ed->picked());
        a.ed->setColor(Qt::red);
        QCOMPARE(a.ed->marks()[0].color, QColor(Qt::red));
        a.key(Qt::Key_Right);
        QCOMPARE(a.ed->marks()[0].pts.boundingRect().toRect().x(), 626);
        a.key(Qt::Key_Delete);
        QCOMPARE(a.ed->marks().size(), 0);
    }
    void moveAndResizeArea() {
        App a;
        QVERIFY(a.ed);
        a.drag({400, 240}, {800, 480});
        a.drag({600, 360}, {680, 440});
        QCOMPARE(a.ed->region(), QRect(600, 400, 500, 300));
        a.drag({880, 560}, {960, 640});
        QCOMPARE(a.ed->region(), QRect(600, 400, 600, 400));
        a.key(Qt::Key_Left);
        a.key(Qt::Key_Down, Qt::ShiftModifier);
        QCOMPARE(a.ed->region(), QRect(599, 400, 600, 401));
        a.drag({700, 450}, {5, 5}); // stops at the edge of the screen
        QCOMPARE(a.ed->region().topLeft(), QPoint(0, 0));
        a.key(Qt::Key_A, Qt::ControlModifier);
        QCOMPARE(a.ed->region(), screen.rect());
        a.shot("4-fullscreen");
    }
    void save() {
        App a;
        QVERIFY(a.ed);
        a.drag({400, 240}, {800, 480});
        a.key(Qt::Key_S, Qt::ControlModifier);
        const QDir d(QDir::homePath() + "/Pictures/Screenshots");
        QCOMPARE(d.entryList(QDir::Files).size(), 1);
        QVERIFY(!read("clip").isEmpty());
        QTRY_VERIFY(read("notes").contains("saved and copied"));
    }
    void pin() {
        App a;
        QVERIFY(a.ed);
        a.drag({400, 240}, {800, 480});
        a.key(Qt::Key_P, Qt::ControlModifier);
        QCOMPARE(a.engine.rootObjects().size(), 2);
        a.take();
        QVERIFY(a.win->isVisible());
        QCOMPARE(a.win->mask().boundingRect(), QRect(400, 240, 400, 240));
        a.drag({500, 300}, {600, 400});
        QCOMPARE(a.win->mask().boundingRect().size(), QSize(400, 240));
        QVERIFY(a.win->mask().boundingRect().x() > 450);
        a.shot("5-pin");
        App second; // a new screenshot while one is pinned
        QVERIFY(second.ed);
    }
    void onlyOne() { App a; App b; QVERIFY(a.ed); QVERIFY(!b.win); }
    void escAsksFirst() {
        App a;
        QVERIFY(a.ed);
        a.drag({400, 240}, {800, 480});
        a.key(Qt::Key_R);
        a.drag({450, 300}, {500, 350});
        a.key(Qt::Key_Escape); // tool away
        a.key(Qt::Key_Escape); // asks
        QVERIFY(a.win->isVisible());
        a.shot("6-ask");
        a.key(Qt::Key_Escape);
        QVERIFY(!a.win->isVisible());
    }
    void grabColor() {
        App a;
        QVERIFY(a.ed);
        a.drag({400, 240}, {800, 480});
        a.key(Qt::Key_G);
        QTest::mouseMove(a.win, {600, 170});
        a.shot("7-grab");
        QTest::mouseClick(a.win, Qt::LeftButton, {}, {1200, 170});
        QCOMPARE(a.ed->color(), QColor("#f4f6f3"));
    }
    void popups() {
        App a;
        QVERIFY(a.ed);
        a.drag({400, 340}, {1000, 700});
        QTest::mouseClick(a.win, Qt::RightButton, {}, {700, 560});
        a.shot("8-colors");
        a.key(Qt::Key_Escape);
        for (const char *p : {"settings", "keys", "upload"}) {
            QMetaObject::invokeMethod(a.win, "open", Q_ARG(QVariant, p), Q_ARG(QVariant, QVariant()));
            a.shot(QString("9-") + p);
        }
        QVERIFY(a.win->isVisible());
    }
    void uploadNeedsId() {
        App a;
        QVERIFY(a.ed);
        a.drag({400, 340}, {1000, 700});
        a.shell->upload();
        QVERIFY(!QFile::exists(fake("sent")));
        a.shell->settings()->insert("imgurClientId", "abc123def");
        a.shell->upload();
        QTRY_COMPARE(read("clip"), QByteArray("https://i.imgur.com/x.png"));
        QVERIFY(QImage::fromData(read("sent")).width() == 750);
    }
    void ocr() {
        App a;
        QVERIFY(a.ed);
        a.drag({310, 180}, {1100, 400});
        a.key(Qt::Key_E, Qt::ControlModifier);
        QTRY_VERIFY_WITH_TIMEOUT(read("clip").contains("made up page"), 20000);
    }
    void history() {
        { App a; a.drag({400, 240}, {800, 480}); a.key(Qt::Key_Return); }
        { App a; a.drag({300, 240}, {1200, 480}); a.key(Qt::Key_Return); }
        Options o; o.mode = "history";
        App h(o);
        QVERIFY(h.win);
        h.win->resize(1536, 960);
        QTest::qWait(200);
        h.shot("10-history");
        h.shell->editFile(h.shell->history().first());
        h.take();
        h.win->resize(1536, 960);
        h.shot("11-file");
        h.key(Qt::Key_Return);
        QCOMPARE(QImage::fromData(read("clip")).size(), QSize(1125, 300));
    }
    void headless() {
        Options o; o.mode = "full"; o.path = QDir::homePath() + "/a.jpg"; o.region = QRect(10, 10, 100, 50);
        QQmlApplicationEngine e;
        QCOMPARE(Shell(o, &e).runHeadless(), 0);
        QCOMPARE(Shell(o, &e).runHeadless(), 0); // never overwrites
        QCOMPARE(QImage(QDir::homePath() + "/a.jpg").size(), QSize(100, 50));
        QVERIFY(QFile::exists(QDir::homePath() + "/a_2.jpg"));
    }
    void portalMissing() { // the drawing comes back when no dialog can open
        App a;
        QVERIFY(a.ed);
        a.drag({400, 240}, {800, 480});
        a.key(Qt::Key_S, Qt::ControlModifier | Qt::ShiftModifier);
        QTRY_VERIFY(a.win->isVisible());
    }
};
QTEST_MAIN(Tests)
#include "still_tests.moc"
