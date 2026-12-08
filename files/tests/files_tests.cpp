#include <QtTest>
#include <QClipboard>
#include <QImage>
#include <QPainter>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickWindow>
#include "files.h"
#include "theme.h"

static void put(const QString &p, const QByteArray &b = "x") { QDir().mkpath(QFileInfo(p).path()); QFile f(p); QVERIFY(f.open(QIODevice::WriteOnly)); f.write(b); }
static QByteArray get(const QString &p) { QFile f(p); return f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray("(none)"); }

class Tests : public QObject {
    Q_OBJECT
    QString d;
    int n = 0;
    static QStringList names(Files &f) { QStringList o; for (int i = 0; i < f.count(); ++i) o << f.data(f.index(i), Files::Name).toString(); return o; }
private slots:
    void init() {
        QVERIFY(QDir::homePath().startsWith("/tmp/")); // never the real home
        d = QDir::homePath() + QString("/t%1").arg(++n);
        put(d + "/a/in.txt", "inner"); put(d + "/b/a/other.txt"); put(d + "/one.txt", "one"); put(d + "/two 10.txt"); put(d + "/two 9.txt"); put(d + "/.secret");
    }
    void lists() {
        Files f; QVERIFY(f.go(d));
        QCOMPARE(names(f), QStringList({"a", "b", "one.txt", "two 9.txt", "two 10.txt"}));
        f.toggleHidden(); QVERIFY(names(f).contains(".secret")); f.toggleHidden();
        f.setFilter("TWO"); QCOMPARE(f.count(), 2);
        f.setFilter(""); f.go(d + "/b"); f.up(); QCOMPARE(f.currentName(), "b");
        f.back(); QCOMPARE(f.path(), d + "/b"); f.back(); QCOMPARE(f.path(), d);
        QVERIFY(!f.go(d + "/none")); QCOMPARE(f.path(), d);
        f.go("/"); f.up(); QCOMPARE(f.path(), "/");
    }
    void copiesWithoutOverwriting() {
        Files f; f.go(d, d + "/one.txt"); f.copy(false); f.paste();
        QTRY_VERIFY(f.busy().isEmpty() && QFile::exists(d + "/one 2.txt")); QCOMPARE(get(d + "/one.txt"), "one");
        f.undo(); QVERIFY(!QFile::exists(d + "/one 2.txt")); QCOMPARE(get(d + "/one.txt"), "one");
        f.go(d, d + "/a"); f.copy(true); f.go(d + "/b"); f.paste(); // there is another "a" in b
        QTRY_COMPARE(get(d + "/b/a 2/in.txt"), "inner"); QTRY_VERIFY(f.busy().isEmpty());
        QVERIFY(QFile::exists(d + "/b/a/other.txt")); QVERIFY(!QFile::exists(d + "/a"));
        f.undo(); QCOMPARE(get(d + "/a/in.txt"), "inner"); QVERIFY(!QFile::exists(d + "/b/a 2"));
    }
    void notIntoItself() {
        Files f; f.go(d, d + "/a"); f.copy(true); f.go(d + "/a"); f.paste();
        QTest::qWait(100); QCOMPARE(get(d + "/a/in.txt"), "inner"); QCOMPARE(f.count(), 1);
    }
    void trashes() {
        Files f; f.go(d, d + "/one.txt"); f.mark(); f.mark(); QCOMPARE(f.marks(), 2); f.trash();
        QVERIFY(!QFile::exists(d + "/one.txt") && !QFile::exists(d + "/two 9.txt")); QVERIFY(QFile::exists(d + "/two 10.txt"));
        f.undo(); QCOMPARE(get(d + "/one.txt"), "one"); QVERIFY(QFile::exists(d + "/two 9.txt"));
        QVERIFY(!QFile::exists(QDir::homePath() + "/.local/share/Trash/info/one.txt.trashinfo"));
    }
    void hiddenMarksAreDropped() {
        Files f; f.go(d, d + "/one.txt"); f.mark(); f.setFilter("two"); QCOMPARE(f.marks(), 0); f.trash(); QVERIFY(QFile::exists(d + "/one.txt"));
    }
    void names_() {
        Files f; f.go(d, d + "/one.txt");
        QVERIFY(!f.rename("two 9.txt")); QVERIFY(!f.rename("x/y")); QVERIFY(!f.rename("..")); QVERIFY(f.rename("uno.txt")); QCOMPARE(f.currentName(), "uno.txt");
        f.undo(); QCOMPARE(get(d + "/one.txt"), "one");
        QVERIFY(f.make("new", true)); put(d + "/new/keep"); f.undo(); QVERIFY(QFile::exists(d + "/new/keep"));
    }
    void findsAndLooks() {
        Files f; f.go(d); f.find("IN.t"); QTRY_COMPARE(names(f), QStringList{"a/in.txt"});
        QCOMPARE(f.look(d + "/one.txt", true, 600)["text"].toString(), "one"); put(d + "/bin", QByteArray("a\0b", 3)); QCOMPARE(f.look(d + "/bin", true, 600)["kind"].toString(), "other");
        QCOMPARE(f.look(d + "/a", true, 600)["note"].toString(), "1 thing");
    }
    void zips() {
        put(d + "/@odd"); put(d + "/-x");
        Files f; f.go(d); f.markAll(); f.zip(); const QString z = d + "/" + QFileInfo(d).fileName() + ".zip";
        QTRY_VERIFY(f.busy().isEmpty() && QFile::exists(z)); QCOMPARE(f.currentPath(), z);
        f.unzip(); const QString o = d + "/" + QFileInfo(d).fileName(); QTRY_VERIFY(f.busy().isEmpty() && QFile::exists(o));
        QCOMPARE(get(o + "/a/in.txt"), "inner"); QVERIFY(QFile::exists(o + "/@odd") && QFile::exists(o + "/-x"));
        f.undo(); QVERIFY(!QFile::exists(o)); QVERIFY(QFile::exists(z));
        put(d + "/broken.zip", "not a zip"); f.go(d, d + "/broken.zip"); f.unzip(); QTRY_VERIFY(f.busy().isEmpty()); QVERIFY(!QFile::exists(d + "/broken"));
    }
    void trashPlace() {
        const QString t = QDir::homePath() + "/.local/share/Trash/files";
        Files f; f.go(d, d + "/one.txt"); f.trash(); f.emptyTrash(); QVERIFY(f.busy().isEmpty()); // only from inside it
        put(d + "/one.txt", "newer"); f.go(t); for (int i = 0; i < f.count(); ++i) { f.setCurrent(i); if (f.currentName().startsWith("one") && get(f.currentPath()) == "one" && get(t + "/../info/" + f.currentName() + ".trashinfo").contains(d.toUtf8())) break; }
        f.putBack(); QCOMPARE(get(d + "/one 2.txt"), "one"); QCOMPARE(get(d + "/one.txt"), "newer");
        put(t + "/x/y"); QFile::link(d, t + "/link"); f.go(t); f.emptyTrash(); QTRY_VERIFY(f.busy().isEmpty() && QDir(t).isEmpty()); QCOMPARE(get(d + "/a/in.txt"), "inner");
    }
    void jumps() {
        QDir().mkpath(d + "/deep/invoices 2026"); Files f; f.go(d); QSignalSpy s(&f, &Files::listed); f.gather(); QVERIFY(s.wait());
        QCOMPARE(f.jump("invo").value(0).toMap()["id"].toString(), d + "/deep/invoices 2026"); QCOMPARE(f.jump(d + "/b").value(0).toMap()["id"].toString(), d + "/b"); QVERIFY(f.jump("zzqqxx").isEmpty());
    }
    void picks() {
        const QVariantMap rule{{"mime", false}, {"pattern", "*.TXT"}}, filter{{"name", "Text"}, {"rules", QVariantList{rule}}};
        Files f; put(d + "/pic.png"); QVERIFY(f.startPick({{"mode", "open"}, {"app", "x"}, {"folder", d}, {"filters", QVariantList{filter}}}));
        QVERIFY(!names(f).contains("pic.png")); QVERIFY(names(f).contains("one.txt")); f.nextFilter(); QVERIFY(names(f).contains("pic.png"));
        QSignalSpy done(&f, &Files::finished); f.setCurrent(0); QVERIFY(!f.choose("", false)); f.setCurrent(3); QVERIFY(f.choose("", false)); QCOMPARE(done.size(), 1);
        Files g; g.startPick({{"mode", "save"}, {"app", "x"}, {"folder", d}, {"name", "../one.txt"}}); QCOMPARE(g.pick()["name"].toString(), "one.txt");
        QSignalSpy ask(&g, &Files::replaceAsked); QVERIFY(!g.choose("one.txt", false)); QCOMPARE(ask.size(), 1); QVERIFY(!g.choose("a", true)); QVERIFY(!g.choose("../x", true)); QVERIFY(g.choose("one.txt", true)); QCOMPARE(get(d + "/one.txt"), "one");
        Files h; h.startPick({{"mode", "folder"}, {"app", "x"}, {"folder", d}}); QCOMPARE(names(h), QStringList({"a", "b"}));
    }
    void window() {
        const QString h = QDir::homePath() + "/demo"; qputenv("HOME", h.toUtf8());
        for (const char *p : {"Downloads/x", "Documents/x", "Pictures/x", "Work/x", "music/x"}) put(h + '/' + p);
        put(h + "/notes.md", "# notes\n\nbuy coffee\ncall the bank\n"); put(h + "/song.mp3"); put(h + "/film.mkv"); put(h + "/old.zip"); put(h + "/paper.pdf");
        QImage im(900, 600, QImage::Format_RGB32); { QPainter p(&im); QLinearGradient g(0, 0, 900, 600); g.setColorAt(0, "#1c3b2c"); g.setColorAt(1, "#9ccfa0"); p.fillRect(im.rect(), g); } im.save(h + "/hills.png");
        Theme t; Files f; f.theme = &t; f.go(h, h + "/hills.png");
        QQmlApplicationEngine e; QStringList warn; connect(&e, &QQmlEngine::warnings, this, [&](const QList<QQmlError> &l) { for (auto &x : l) warn << x.toString(); });
        e.rootContext()->setContextProperty("theme", &t); e.rootContext()->setContextProperty("files", &f);
        e.load(QUrl("qrc:/Main.qml")); QVERIFY(!e.rootObjects().isEmpty());
        auto *w = qobject_cast<QQuickWindow *>(e.rootObjects().first()); w->requestActivate(); QVERIFY(QTest::qWaitForWindowExposed(w));
        const QString shots = qEnvironmentVariable("SHOTS");
        auto shot = [&](const char *s) { QTest::qWait(450); if (!shots.isEmpty()) w->grabWindow().save(shots + "/" + s + ".png"); };
        auto type = [&](const char *t) { for (; *t; ++t) QTest::keyClick(w, *t); };
        shot("f1"); QTest::keyClick(w, Qt::Key_Space); QVERIFY(w->property("peeking").toBool()); shot("f2");
        QTest::keyClick(w, Qt::Key_J, Qt::NoModifier); type("kk"); shot("f3"); QTest::keyClick(w, Qt::Key_Escape); QVERIFY(!w->property("peeking").toBool());
        type("?"); shot("f4"); QTest::keyClick(w, Qt::Key_Escape);
        type("/notes"); QCOMPARE(f.count(), 1); QTest::keyClick(w, Qt::Key_Return); type("r"); shot("f5");
        type("todo"); QTest::keyClick(w, Qt::Key_Return); QVERIFY(QFile::exists(h + "/todo.md"));
        put(h + "/demo/readme.md", "---\ntitle: x\n---\n# garden plan\n\n<p align=\"center\">a small **plan** for spring, see [the shop](https://example.com) and `seeds.csv`.</p>\n\n![far](https://example.com/x.png)\n\n## to do\n\n- [x] buy soil\n- [ ] plant beans\n- water them\n\n> start in march\n\n| plant | weeks |\n|---|---|\n| beans | 8 |\n| mint | 4 |\n\n```sh\nwater --slow beans\nsleep 60\n```\n\nlast line\n");
        put(h + "/demo/seeds.csv", "plant,weeks,note\nbeans,8,\"sun, lots\"\nmint,4,shade\n");
        put(h + "/demo/water.py", "# water the plants\nimport time\n\ndef water(name: str, slow=True):\n    \"\"\"one plant\"\"\"\n    for i in range(3):\n        print(f\"{name} {i}\")\n    return None\n");
        put(h + "/demo/page.html", "<body style='font-family:sans-serif;background:#eef5ee'><h1>hello garden</h1><p>a real page</p><script>document.body.innerHTML='script ran'</script></body>");
        put(h + "/demo/letter.rtf", "{\\rtf1\\ansi {\\b Dear garden,}\\par this is a letter.\\par}");
        int wait = 900;
        for (const char *n : {"readme.md", "seeds.csv", "water.py", "page.html", "letter.rtf"}) {
            f.go(h + "/demo", h + "/demo/" + n); if (!strcmp(n, "page.html")) wait = 7000; if (!strcmp(n, "letter.rtf")) wait = 22000;
            QTest::qWait(shots.isEmpty() ? 100 : wait); shot((std::string("s-") + n).c_str());
            QTest::keyClick(w, Qt::Key_Space); shot((std::string("b-") + n).c_str()); QTest::keyClick(w, Qt::Key_Space);
        }
        f.go(h); QTest::keyClick(w, 'f'); type("d"); shot("jump"); QTest::keyClick(w, Qt::Key_Escape);
        f.go(h + "/demo", h + "/demo/readme.md"); QTest::keyClick(w, 'o'); shot("apps"); QTest::keyClick(w, Qt::Key_Escape); QTest::keyClick(w, 'k');
        QVERIFY2(warn.isEmpty(), qPrintable(warn.join('\n')));
    }
    void pickWindows() {
        const QString h = QDir::homePath(); const QString shots = qEnvironmentVariable("SHOTS");
        const QVariantMap rule{{"mime", true}, {"pattern", "image/*"}}, filter{{"name", "Image Files"}, {"rules", QVariantList{rule}}};
        for (const QVariantMap &ask : {QVariantMap{{"mode", "open"}, {"title", "Open File"}, {"folder", h}, {"file", h + "/hills.png"}, {"multiple", true}, {"filters", QVariantList{filter}}}, QVariantMap{{"mode", "save"}, {"title", "Save File"}, {"folder", h}, {"name", "todo.md"}}, QVariantMap{{"mode", "folder"}, {"folder", h + "/Documents"}}}) {
            Theme t; Files f; f.theme = &t; QVERIFY(f.startPick(ask)); QSignalSpy done(&f, &Files::finished);
            QQmlApplicationEngine e; QStringList warn; connect(&e, &QQmlEngine::warnings, this, [&](const QList<QQmlError> &l) { for (auto &x : l) warn << x.toString(); });
            e.rootContext()->setContextProperty("theme", &t); e.rootContext()->setContextProperty("files", &f); e.load(QUrl("qrc:/Main.qml"));
            auto *w = qobject_cast<QQuickWindow *>(e.rootObjects().first()); w->resize(980, 620); w->requestActivate(); QVERIFY(QTest::qWaitForWindowExposed(w)); QTest::qWait(300);
            const QString mode = ask["mode"].toString();
            if (mode == "save") { QTest::keyClick(w, Qt::Key_Return); QCOMPARE(done.size(), 0); QCOMPARE(w->property("asking").toString(), "replace"); }
            QTest::qWait(300); if (!shots.isEmpty()) w->grabWindow().save(shots + "/pick-" + mode + ".png");
            if (mode == "folder") QTest::keyClick(w, Qt::Key_Escape); else QTest::keyClick(w, Qt::Key_Return);
            QCOMPARE(done.size(), 1); QVERIFY2(warn.isEmpty(), qPrintable(warn.join('\n')));
        }
    }
};
QTEST_MAIN(Tests)
#include "files_tests.moc"
