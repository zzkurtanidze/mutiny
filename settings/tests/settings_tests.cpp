// Two kinds of test: the readers of each tool's output, fed made-up text, and
// the real window, driven by keys against fake tools (see tests/fakes).
#include <QFile>
#include <QJsonDocument>
#include <QProcess>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQmlExpression>
#include <QQuickWindow>
#include <QtTest>
#include "app.h"
#include "apps.h"
#include "bluetooth.h"
#include "desktop.h"
#include "displays.h"
#include "hypr.h"
#include "input.h"
#include "network.h"
#include "power.h"
#include "sound.h"
#include "system.h"
#include "theme.h"

static QStringList warnings;
static QtMessageHandler before = nullptr;
static void note(QtMsgType type, const QMessageLogContext &context, const QString &text) {
    if (type == QtWarningMsg || type == QtCriticalMsg) warnings << text;
    if (before) before(type, context, text);
}

// The whole app, put together the way main() does it.
struct Desk {
    App self{QString()};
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
    QQuickWindow *window = nullptr;

    Desk() {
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
        window = qobject_cast<QQuickWindow *>(engine.rootObjects().value(0));
    }
    // Runs a line of JavaScript inside Main.qml, where every id is in reach.
    QVariant js(const QString &code) {
        QQmlExpression e(qmlContext(window), window, code);
        const QVariant v = e.evaluate();
        if (e.hasError()) warnings << e.error().toString();
        return v;
    }
    QString titles() { return js("shown ? shown.lines().map(function(l) { return l.title }).join('|') : ''").toString(); }
    void key(Qt::Key k, Qt::KeyboardModifiers m = Qt::NoModifier) { QTest::keyClick(window, k, m); }
    void type(const QString &text) { for (const QChar c : text) QTest::keyClick(window, c.toLatin1()); }
};

static QString slurp(const QString &path) {
    QFile f(path);
    return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()) : QString();
}
static QString calls() { return slurp(qEnvironmentVariable("FAKE") + "/calls"); }
static QString home() { return qEnvironmentVariable("HOME"); }

class SettingsTests : public QObject {
    Q_OBJECT
    Desk *d = nullptr;

private slots:
    void initTestCase() {
        QVERIFY2(!qEnvironmentVariable("FAKE").isEmpty(), "run these through bin/test, which keeps them away from the real system");
        // Two wallpapers for the appearance page, the first one in use.
        const QString pictures = home() + "/.local/state/omarchy/current/theme/backgrounds";
        QImage moss(160, 100, QImage::Format_RGB32), fog(160, 100, QImage::Format_RGB32);
        moss.fill(QColor("#3d5a45"));
        fog.fill(QColor("#8a958f"));
        QVERIFY(moss.save(pictures + "/1-moss.png") && fog.save(pictures + "/2-fog.png"));
        QVERIFY(QFile::link(pictures + "/1-moss.png", home() + "/.local/state/omarchy/current/background"));
        before = qInstallMessageHandler(note);
    }
    void cleanupTestCase() { delete d; }

    // ------------------------------------------------------------ readers

    void terseFields() {
        QCOMPARE(Section::fields("a:b\\:c:d"), (QStringList{"a", "b:c", "d"}));
        QCOMPARE(Section::fields(" :Name::x"), (QStringList{" ", "Name", "", "x"}));
        QCOMPARE(Section::reason("", "Error: No such thing.\nmore"), QString(": no such thing."));
        QCOMPARE(Section::reason("", ""), QString());
    }

    void wifiList() {
        const QVariantList l = Network::parseWifi("*:Harbor Cafe:82:WPA2:5180 MHz:540 Mbit/s\n :Harbor Cafe:90:WPA2:2437 MHz:130 Mbit/s\n"
                                                  " :Tide Pool Guest:51::2462 MHz:65 Mbit/s\n :Lighthouse:64:WPA2 WPA3:2437 MHz:130 Mbit/s\n"
                                                  " :Kelp\\: Forest:38:--:5955 MHz:270 Mbit/s\n ::30:WPA2:2412 MHz:54 Mbit/s\n");
        QCOMPARE(l.size(), 4);   // one row per name, and the nameless one is left out
        const QVariantMap first = l[0].toMap();
        QCOMPARE(first["ssid"].toString(), QString("Harbor Cafe"));
        QCOMPARE(first["active"].toBool(), true);   // the one in use, not the stronger twin
        QCOMPARE(first["signal"].toInt(), 82);
        QCOMPARE(first["band"].toString(), QString("5"));
        QCOMPARE(l[1].toMap()["ssid"].toString(), QString("Lighthouse"));   // then by strength
        QCOMPARE(l[2].toMap()["secure"].toBool(), false);
        QCOMPARE(l[3].toMap()["ssid"].toString(), QString("Kelp: Forest"));
        QCOMPARE(l[3].toMap()["secure"].toBool(), false);
        QCOMPARE(l[3].toMap()["band"].toString(), QString("6"));
        QCOMPARE(Network::band(2437), QString("2.4"));
        QCOMPARE(Network::band(0), QString());
    }

    void networkDevices() {
        const QVariantList l = Network::parseDevices("wlan0:wifi:connected:Harbor Cafe\neth0:ethernet:unavailable:\nlo:loopback:connected (externally):lo\n"
                                                     "veth12ab:ethernet:unmanaged:\ndocker0:bridge:connected (externally):docker0\n");
        QCOMPARE(l.size(), 2);
        QCOMPARE(l[0].toMap()["connected"].toBool(), true);
        QCOMPARE(l[1].toMap()["device"].toString(), QString("eth0"));
        QCOMPARE(l[1].toMap()["connected"].toBool(), false);
    }

    void savedConnections() {
        const QVariantList l = Network::parseSaved("Harbor Cafe:1111:802-11-wireless:yes:yes\nWork Tunnel:2222:wireguard:no:no\n"
                                                   "Wired connection 1:3333:802-3-ethernet:yes:no\nlo:4444:loopback:no:yes\n");
        QCOMPARE(l.size(), 2);
        QCOMPARE(l[0].toMap()["type"].toString(), QString("wifi"));
        QCOMPARE(l[0].toMap()["auto"].toBool(), true);
        QCOMPARE(l[1].toMap()["type"].toString(), QString("wireguard"));
    }

    void networkDetails() {
        const QVariantMap all = Network::parseDetails("GENERAL.DEVICE:wlan0\nGENERAL.HWADDR:02:00:5E:10:20:30\nIP4.ADDRESS[1]:192.0.2.24/24\n"
                                                      "IP4.GATEWAY:192.0.2.1\nIP4.DNS[1]:192.0.2.1\nIP4.DNS[2]:192.0.2.2\nIP6.ADDRESS[1]:fe80::1/64\n\n"
                                                      "GENERAL.DEVICE:eth0\nGENERAL.HWADDR:02:00:5E:10:20:31\n");
        const QVariantMap w = all["wlan0"].toMap();
        QCOMPARE(w["ip4"].toString(), QString("192.0.2.24"));
        QCOMPARE(w["mac"].toString(), QString("02:00:5e:10:20:30"));
        QCOMPARE(w["dns"].toString(), QString("192.0.2.1, 192.0.2.2"));
        QCOMPARE(w["ip6"].toString(), QString("fe80::1"));
        QVERIFY(all.contains("eth0"));
        QVERIFY(!all["eth0"].toMap().contains("ip4"));
    }

    void bluetoothReaders() {
        const QVariantMap show = Bluetooth::parseShow("Controller 02:00:5E:AA:00:01 (public)\n\tAlias: tidepool\n\tPowered: yes\n\tDiscoverable: no\n\tDiscovering: yes\n");
        QCOMPARE(show["available"].toBool(), true);
        QCOMPARE(show["on"].toBool(), true);
        QCOMPARE(show["discoverable"].toBool(), false);
        QCOMPARE(show["name"].toString(), QString("tidepool"));
        QCOMPARE(Bluetooth::parseShow("No default controller available\n")["available"].toBool(), false);
        const QVariantList devices = Bluetooth::parseDevices("Device 02:00:5e:aa:00:10 Pebble Buds\n[NEW] noise\nDevice 02:00:5E:AA:00:11 Driftwood Keys\n");
        QCOMPARE(devices.size(), 2);
        QCOMPARE(devices[0].toMap()["address"].toString(), QString("02:00:5E:AA:00:10"));
        QCOMPARE(devices[1].toMap()["name"].toString(), QString("Driftwood Keys"));
        const QVariantMap info = Bluetooth::parseInfo("\tIcon: audio-headset\n\tPaired: yes\n\tConnected: yes\n\tBattery Percentage: 0x50 (80)\n");
        QCOMPARE(info["kind"].toString(), QString("audio-headset"));
        QCOMPARE(info["battery"].toInt(), 80);
        QCOMPARE(Bluetooth::parseInfo("\tPaired: no\n")["battery"].toInt(), -1);
    }

    void soundReaders() {
        const QByteArray sinks = R"([{"index":1,"name":"out.speaker","description":"Shoreline Audio","mute":false,"balance":-0.25,
            "volume":{"front-left":{"value_percent":"60%"},"front-right":{"value_percent":"45%"}},
            "active_port":"speaker","ports":[{"name":"speaker","description":"Speakers","availability":"availability unknown"}]},
            {"index":2,"name":"out.hdmi","description":"Shoreline Audio","mute":true,"volume":{"mono":{"value_percent":"100%"}},
            "active_port":"hdmi","ports":[{"name":"hdmi","description":"HDMI Output","availability":"not available"}]}])";
        const QVariantList out = Sound::parseDevices(sinks, false);
        QCOMPARE(out.size(), 2);
        QCOMPARE(out[0].toMap()["label"].toString(), QString("Speakers"));
        QCOMPARE(out[0].toMap()["volume"].toInt(), 60);   // the louder side
        QCOMPARE(out[0].toMap()["balance"].toInt(), -25);
        QCOMPARE(out[0].toMap()["stereo"].toBool(), true);
        QCOMPARE(out[1].toMap()["available"].toBool(), false);
        QCOMPARE(out[1].toMap()["stereo"].toBool(), false);
        const QByteArray sources = R"([{"index":3,"name":"out.speaker.monitor","properties":{"device.class":"monitor"}},
            {"index":4,"name":"in.mic","description":"Built-in Microphone","mute":true,"volume":{"mono":{"value_percent":"45%"}}}])";
        const QVariantList in = Sound::parseDevices(sources, true);
        QCOMPARE(in.size(), 1);   // a speaker's monitor is not a microphone
        QCOMPARE(in[0].toMap()["muted"].toBool(), true);
        const QVariantList apps = Sound::parseApps(R"([{"index":9,"mute":false,"volume":{"mono":{"value_percent":"80%"}},
            "properties":{"application.name":"Tide Radio","media.name":"Low Water"}}])");
        QCOMPARE(apps[0].toMap()["name"].toString(), QString("Tide Radio"));
        QCOMPARE(apps[0].toMap()["playing"].toString(), QString("Low Water"));
        const QVariantList cards = Sound::parseCards(R"([{"name":"card","active_profile":"hifi","properties":{"device.description":"Shoreline Audio"},
            "profiles":{"off":{"description":"Off","available":false},"hifi":{"description":"Speakers","available":true},"hdmi":{"description":"HDMI","available":false}}}])");
        QCOMPARE(cards[0].toMap()["profiles"].toList().size(), 2);   // "off" always, and what is plugged in
        QCOMPARE(Privacy::recording(R"([{"properties":{"application.name":"Tide Call"}},{"properties":{"application.name":"Meter","media.name":"Peak detect"}},
            {"properties":{"application.name":"Tide Call"}}])"), QStringList{"Tide Call"});
    }

    void monitors() {
        const QVariantList l = Displays::parseMonitors(R"([{"name":"eDP-1","make":"Tidewater","model":"Panel 14","width":1920,"height":1200,"refreshRate":60.003,
            "x":0,"y":0,"scale":1.25,"transform":0,"vrr":false,"disabled":false,"mirrorOf":"none","focused":true,
            "availableModes":["1920x1200@60.00Hz","1280x800@60.00Hz","1920x1080@60.00Hz","1920x1200@48.00Hz"]},
            {"name":"DP-2","make":"Breakwater","model":"U27","width":2560,"height":1440,"refreshRate":59.95,"x":1536,"y":0,"scale":1.0,"transform":1,
            "vrr":true,"disabled":true,"mirrorOf":"eDP-1","availableModes":["2560x1440@59.95Hz"]}])");
        QCOMPARE(l.size(), 2);
        const QVariantMap a = l[0].toMap(), b = l[1].toMap();
        QCOMPARE(a["label"].toString(), QString("built-in display"));
        QCOMPARE(a["resolutions"].toStringList(), (QStringList{"1920x1200", "1920x1080", "1280x800"}));   // biggest first
        QCOMPARE(a["rates"].toList().size(), 2);
        QCOMPARE(a["rates"].toList()[0].toDouble(), 60.0);
        QVERIFY(a["scales"].toList().contains(1.25));
        QVERIFY(!a["scales"].toList().contains(1.75));   // 1920 / 1.75 is not a whole pixel
        QCOMPARE(b["label"].toString(), QString("Breakwater U27"));
        QCOMPARE(b["enabled"].toBool(), false);
        QCOMPARE(b["mirror"].toString(), QString("eDP-1"));

        const QVariantMap rule = Displays::ruleFor(a);
        QCOMPARE(rule["mode"].toString(), QString("1920x1200@60.00"));
        QCOMPARE(rule["position"].toString(), QString("0x0"));
        QCOMPARE(Displays::rule(rule, false), QString("hl.monitor({ output = \"eDP-1\", mode = \"1920x1200@60.00\", position = \"0x0\", scale = 1.25, transform = 0, vrr = 0 })"));
        QVERIFY(Displays::rule(Displays::ruleFor(b), false).contains("mirror = \"eDP-1\", disabled = true"));
    }

    void monitorsFile() {
        const QVariantMap rules{{"DP-2", QVariantMap{{"output", "DP-2"}, {"mode", "2560x1440@59.95"}, {"position", "1536x0"}, {"scale", 1.0}}}};
        const QString mine = "-- my own screens\nhl.monitor({ output = \"\", mode = \"preferred\" })\n";
        const QString once = Displays::block(mine, rules);
        QVERIFY(once.startsWith(mine));
        QVERIFY(once.contains("-- displays app: begin"));
        QVERIFY(once.contains("hl.monitor({ output = \"DP-2\", mode = \"2560x1440@59.95\", position = \"1536x0\", scale = 1 })"));
        QCOMPARE(Displays::block(once, rules), once);   // writing twice changes nothing
        QCOMPARE(Displays::block(once, {}), mine);      // and no rules leaves the file as it was
    }

    void nightLightFile() {
        const QString byClock = Displays::sunset(true, "20:30", "06:45", 3800);
        QVERIFY(byClock.contains("time = 06:45\n    identity = true"));
        QVERIFY(byClock.contains("time = 20:30\n    temperature = 3800"));
        QVERIFY(!Displays::sunset(false, "20:30", "06:45", 3800).contains("temperature"));
    }

    void battery() {
        const QVariantMap b = Power::parseBattery("Device: /org/freedesktop/UPower/devices/line_power_AC\n  line-power\n    online: no\n\n"
            "Device: /org/freedesktop/UPower/devices/battery_BAT0\n  vendor: Driftwood\n  battery\n    state: discharging\n    energy-full: 54 Wh\n"
            "    energy-full-design: 60 Wh\n    energy-rate: 9.5 W\n    charge-cycles: 120\n    time to empty: 4.2 hours\n    percentage: 72%\n\n"
            "Device: /org/freedesktop/UPower/devices/battery_hidpp_1\n  battery\n    percentage: 10%\n\nDaemon:\n  on-battery: yes\n");
        QCOMPARE(b["present"].toBool(), true);
        QCOMPARE(b["percent"].toInt(), 72);   // the laptop's, not the mouse's
        QCOMPARE(b["health"].toInt(), 90);
        QCOMPARE(b["time"].toString(), QString("4.2 hours"));
        QCOMPARE(b["onBattery"].toBool(), true);
        QCOMPARE(Power::parseBattery("Daemon:\n  on-battery: no\n")["present"].toBool(), false);
        QString now;
        QCOMPARE(Power::parseProfiles("  performance:\n    CpuDriver:\tfake\n\n* balanced:\n    CpuDriver:\tfake\n\n  power-saver:\n", &now),
                 (QStringList{"power-saver", "balanced", "performance"}));
        QCOMPARE(now, QString("balanced"));
    }

    void hyprlandAnswers() {
        const QVariantMap o = Hypr::parse("{\"option\": \"general:gaps_in\", \"css\": \"5 5 5 5\", \"set\": true }\n\n"
                                          "{\"option\": \"decoration:blur:enabled\", \"bool\": true, \"set\": true }\n\nno such option\n\n"
                                          "{\"option\": \"input:accel_profile\", \"str\": \"[[EMPTY]]\", \"set\": false }\n\n"
                                          "{\"option\": \"input:sensitivity\", \"float\": -0.250000, \"set\": true }\n");
        QCOMPARE(o.size(), 4);
        QCOMPARE(o["general:gaps_in"].toInt(), 5);
        QCOMPARE(o["decoration:blur:enabled"].typeId(), int(QMetaType::Bool));
        QCOMPARE(o["input:accel_profile"].toString(), QString());
        QCOMPARE(o["input:sensitivity"].toDouble(), -0.25);
    }

    void hyprlandLua() {
        QCOMPARE(Hypr::nested("decoration:blur:enabled", true), QString("{ decoration = { blur = { enabled = true } } }"));
        QCOMPARE(Hypr::value(5.0), QString("5"));
        QCOMPARE(Hypr::value(0.4), QString("0.4"));
        QCOMPARE(Hypr::value("a \"b\"\nc"), QString("\"a \\\"b\\\" c\""));
        const QString file = Hypr::file({{"general:gaps_in", 7}, {"decoration:blur:enabled", false}, {"decoration:rounding", 4},
                                         {"@cursor", QVariantMap{{"theme", "Tide's"}, {"size", 32}}}, {"@night", QVariantMap{{"scheduled", true}}}});
        QVERIFY(file.contains("gaps_in = 7"));
        QVERIFY(file.contains("enabled = false"));
        QVERIFY(file.contains("hl.env(\"XCURSOR_SIZE\", \"32\")"));
        QVERIFY(file.contains("hyprsunset"));
        QVERIFY(!file.contains("@"));
        // What Hyprland will load has to be Lua, whatever was put in.
        if (QFile::exists("/usr/bin/luac")) {
            QTemporaryFile lua;
            QVERIFY(lua.open());
            lua.write(file.toUtf8());
            lua.close();
            QCOMPARE(QProcess::execute("/usr/bin/luac", {"-p", lua.fileName()}), 0);
        }
        const QString mine = "-- my hyprland.lua\nhl.config({})";
        const QString hooked = Hypr::hook(mine);
        QVERIFY(hooked.startsWith(mine + "\n"));
        QVERIFY(hooked.contains("pcall(dofile"));
        QCOMPARE(Hypr::hook(hooked), QString());   // only ever added once
        QCOMPARE(Hypr::hook(""), QString());       // and never to a file that isn't there
    }

    void keyboard() {
        const QVariantList known = Input::parseLayouts("! model\n  pc105  Generic\n! layout\n  us  English (US)\n  de  German\n! variant\n"
                                                       "  dvorak  us: English (Dvorak)\n  neo  de: German (Neo 2)\n  odd  zz: Nowhere\n! option\n  grp  Switching\n");
        QCOMPARE(known.size(), 4);
        QCOMPARE(known[2].toMap()["value"].toString(), QString("us:dvorak"));
        QCOMPARE(known[2].toMap()["label"].toString(), QString("english (dvorak)"));
        const QVariantList mine = Input::chosen("# mine\nXKBLAYOUT=\"us,de\"\nXKBVARIANT=dvorak,\n", known);
        QCOMPARE(mine.size(), 2);
        QCOMPARE(mine[0].toMap()["label"].toString(), QString("english (dvorak)"));
        QCOMPARE(mine[1].toMap()["label"].toString(), QString("german"));
        QCOMPARE(Input::layoutsFile(mine), QString("XKBLAYOUT=us,de\nXKBVARIANT=dvorak,\n"));
        const QVariantList binds = Input::parseBindings(QString::fromUtf8("SUPER + RETURN                      → Terminal\nnot a binding\nSUPER SHIFT + W   → Close all\n"));
        QCOMPARE(binds.size(), 2);
        QCOMPARE(binds[0].toMap()["keys"].toString(), QString("super + return"));
        QCOMPARE(binds[1].toMap()["what"].toString(), QString("close all"));
    }

    void clockAndSystem() {
        const QVariantMap t = Clock::parseTime("Timezone=Europe/Lisbon\nCanNTP=yes\nNTP=no\nNTPSynchronized=yes\n");
        QCOMPARE(t["zone"].toString(), QString("Europe/Lisbon"));
        QCOMPARE(t["automatic"].toBool(), false);
        QCOMPARE(t["synced"].toBool(), true);
        QCOMPARE(Clock::parseLanguages(QString::fromUtf8("English\ten\tEnglish\nDeutsch\tde\tGerman\nbroken\n")).size(), 2);
        QCOMPARE(Clock::clock24(R"({"bar":{"layout":{"center":[{"id":"omarchy.clock","format":"HH:mm"}]}}})"), 1);
        QCOMPARE(Clock::clock24(R"({"bar":{"layout":{"right":[{"id":"omarchy.clock","format":"h:mm AP"}]}}})"), 0);
        QCOMPARE(Clock::clock24(R"({"bar":{"layout":{"right":[{"id":"omarchy.clock"}]}}})"), -1);
        QCOMPARE(About::cpu("processor\t: 0\nmodel name\t: Driftwood(R) Core(TM) 9 CPU\nprocessor\t: 1\nmodel name\t: Driftwood(R) Core(TM) 9 CPU\n"),
                 QString::fromUtf8("driftwood core 9 × 2"));
        QCOMPARE(About::size(16.0 * 1024 * 1024 * 1024), QString("16.0 gb"));
        QCOMPARE(About::size(512.0 * 1024 * 1024 * 1024), QString("512 gb"));
        QCOMPARE(About::size(2048.0 * 1024 * 1024 * 1024), QString("2.0 tb"));
    }

    void printerList() {
        const QVariantList l = Printers::parse("Dune-Laser\nSandbar-Inkjet\n", "printer Dune-Laser is idle.  enabled since Tue\n",
                                               "device for Dune-Laser: ipp://dune.local/ipp/print\n", "system default destination: Dune-Laser\n");
        QCOMPARE(l.size(), 2);
        QCOMPARE(l[0].toMap()["state"].toString(), QString("ready"));
        QCOMPARE(l[0].toMap()["standard"].toBool(), true);
        QCOMPARE(l[0].toMap()["address"].toString(), QString("ipp://dune.local/ipp/print"));
        QCOMPARE(l[1].toMap()["added"].toBool(), false);
        QCOMPARE(Printers::parse("", "lpstat: No destinations added.\n", "", "no system default destination\n").size(), 0);
    }

    void looks() {
        QCOMPARE(Desktop::slug("Low Tide"), QString("low-tide"));
        const QVariantMap c = Desktop::colors("# a theme\naccent = \"#8fa58b\"\nbackground = '#0f1110'\nforeground = \"#d7dcd3\"\n");
        QCOMPARE(c["accent"].toString(), QString("#8fa58b"));
        QCOMPARE(c["foreground"].toString(), QString("#d7dcd3"));
        const QVariantMap e = Apps::parseEntry("[Desktop Entry]\nType=Application\nName=Tide Browser\nName[de]=Gezeiten\nMimeType=text/html;x-scheme-handler/http;\n"
                                               "[Desktop Action new]\nName=New Window\n");
        QCOMPARE(e["name"].toString(), QString("Tide Browser"));
        QCOMPARE(e["mimes"].toStringList(), (QStringList{"text/html", "x-scheme-handler/http"}));
    }

    // ------------------------------------------------------------ the window

    void opens() {
        d = new Desk;
        QVERIFY2(d->window, "Main.qml didn't load");
        d->window->requestActivate();
        QVERIFY(QTest::qWaitForWindowExposed(d->window));
        QCOMPARE(d->js("pages.length").toInt(), 20);
    }

    void everyPage() {
        QVERIFY(d && d->window);
        const QString shots = qEnvironmentVariable("SHOTS");
        d->js("help = false");
        // Something that can only be on the page if the fake tool's answer got all the way there.
        const QHash<QString, QString> proof{{"wifi", "Lighthouse"}, {"network", "eth0"}, {"bluetooth", "Pebble Buds"}, {"displays", "refresh rate"},
            {"sound", "tide radio"}, {"power", "on battery"}, {"windows", "gap between windows"}, {"appearance", "1-moss"}, {"apps", "pdf documents"},
            {"notifications", "do not disturb"}, {"mouse", "tap to click"}, {"keyboard", "close window"}, {"printers", "Dune-Laser"},
            {"accessibility", "zoom"}, {"privacy", "change disk password…"}, {"sharing", "remote login"}, {"accounts", "github"},
            {"time", "time zone"}, {"language", "formats"}, {"about", "processor"}};
        for (int i = 0; i < 20; ++i) {
            d->js(QString("go(%1)").arg(i));
            const QString id = d->js(QString("pages[%1].id").arg(i)).toString();
            QTRY_VERIFY2_WITH_TIMEOUT(d->js("shown !== null").toBool(), qPrintable(id + " didn't load"), 3000);
            QVERIFY2(proof.contains(id), qPrintable("no check for " + id));
            QTRY_VERIFY2_WITH_TIMEOUT(d->titles().contains(proof[id]), qPrintable(id + " shows: " + d->titles()), 4000);
            // Only this page's part of the system is being watched.
            QCOMPARE(d->js("var on = 0; for (var k in sections) if (sections[k].active) on++; on").toInt(), d->js(QString("pages[%1].uses.length").arg(i)).toInt());
            if (!shots.isEmpty()) {
                QTest::qWait(400);
                QVERIFY(d->window->grabWindow().save(QString("%1/%2-%3.png").arg(shots).arg(i + 1, 2, 10, QChar('0')).arg(id)));
            }
        }
        // The overlays, for a look at them too.
        if (!shots.isEmpty()) {
            auto shot = [&](const QString &name) { QTest::qWait(300); QVERIFY(d->window->grabWindow().save(shots + "/" + name + ".png")); };
            d->js("open('appearance'); enter(); shown.move(3)");
            shot("21-selected-row");
            d->js("pick('time zone', clock.s.zones.map(function(z) { return { value: z, label: z.toLowerCase() } }), 'Europe/Lisbon', function() {})");
            shot("22-picker");
            d->key(Qt::Key_Escape);
            d->js("confirm('forget Lighthouse?', function() {})");
            shot("23-confirm");
            d->key(Qt::Key_Escape);
            d->js("ask('password for Lighthouse', { secret: true, hint: 'empty if it has none' }, function() {})");
            d->type("tide");
            shot("24-ask");
            d->key(Qt::Key_Escape);
            d->js("zone = 'side'; help = true");
            shot("25-keys");
            d->js("help = false");
            d->key(Qt::Key_Slash);
            d->type("scr");
            QTest::qWait(1500);
            shot("26-search");
            d->key(Qt::Key_Escape);
        }
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void keysSwitchWifi() {
        d->js("go(0); zone = 'side'");
        d->key(Qt::Key_L);
        QCOMPARE(d->js("zone").toString(), QString("page"));
        QCOMPARE(d->js("shown.currentLine.title").toString(), QString("wi-fi"));
        QCOMPARE(d->js("network.s.wifi").toBool(), true);
        d->key(Qt::Key_Space);
        QTRY_VERIFY(calls().contains("nmcli radio wifi off"));
        QTRY_COMPARE(d->js("network.s.wifi").toBool(), false);
        QTRY_VERIFY(!d->titles().contains("Tide Pool Guest"));   // no list of networks with wi-fi off
        d->key(Qt::Key_Return);
        QTRY_VERIFY(calls().contains("nmcli radio wifi on"));
        QTRY_COMPARE(d->js("network.s.wifi").toBool(), true);
        d->key(Qt::Key_Escape);
        QCOMPARE(d->js("zone").toString(), QString("side"));
    }

    void keysMoveASlider() {
        d->js("open('sound'); zone = 'side'");
        QTRY_VERIFY(d->titles().contains("volume"));
        d->key(Qt::Key_Return);
        d->key(Qt::Key_J);
        QCOMPARE(d->js("shown.currentLine.title").toString(), QString("volume"));
        d->key(Qt::Key_L);
        QTRY_VERIFY2(calls().contains("pactl set-sink-volume @DEFAULT_SINK@ 65%"), qPrintable(calls().right(400)));
        d->key(Qt::Key_H);
        d->key(Qt::Key_H);
        QTRY_VERIFY(calls().contains("pactl set-sink-volume @DEFAULT_SINK@ 55%"));
        // h on a row with nothing to change goes back to the list of pages.
        d->key(Qt::Key_K);
        d->key(Qt::Key_G);
        d->key(Qt::Key_G);
        QCOMPARE(d->js("shown.currentLine.title").toString(), QString("output device"));
        d->key(Qt::Key_J);
        d->key(Qt::Key_J);
        QCOMPARE(d->js("shown.currentLine.title").toString(), QString("mute"));
        d->key(Qt::Key_H);
        QCOMPARE(d->js("zone").toString(), QString("side"));
    }

    void searchFindsARow() {
        d->js("go(0); zone = 'side'");
        d->key(Qt::Key_Slash);
        d->type("night");
        QTRY_VERIFY2_WITH_TIMEOUT(d->js("found.length > 0 && found[0].title === 'night light'").toBool(),
                                  qPrintable(d->js("found.map(function(f) { return f.title }).join('|')").toString()), 6000);
        d->key(Qt::Key_Return);
        QCOMPARE(d->js("pages[current].id").toString(), QString("displays"));
        QCOMPARE(d->js("zone").toString(), QString("page"));
        QCOMPARE(d->js("shown.currentLine.title").toString(), QString("night light"));
        QCOMPARE(d->js("searching").toBool(), false);
        // A page's own name is found too.
        d->key(Qt::Key_Escape);
        d->key(Qt::Key_Slash);
        d->type("printers");
        QTRY_VERIFY(d->js("found.length > 0 && found[0].title === 'printers'").toBool());
        d->key(Qt::Key_Escape);
        QCOMPARE(d->js("searching").toBool(), false);
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void aChangedGapIsKept() {
        d->js("open('windows')");
        d->js("desktop.set('general:gaps_in', 7)");
        QTRY_VERIFY(slurp(qEnvironmentVariable("FAKE") + "/lua").contains("hl.config({ general = { gaps_in = 7 } })"));
        const QString hypr = home() + "/.config/hypr";
        QTRY_VERIFY_WITH_TIMEOUT(slurp(hypr + "/settings.lua").contains("gaps_in = 7"), 3000);
        QVERIFY(slurp(hypr + "/hyprland.lua").startsWith("-- a made-up hyprland.lua\nhl.config({})\n"));   // theirs, untouched
        QVERIFY(slurp(hypr + "/hyprland.lua").contains("settings.lua"));
        QCOMPARE(slurp(hypr + "/hyprland.lua.bak.before-settings"), QString("-- a made-up hyprland.lua\nhl.config({})\n"));
        if (QFile::exists("/usr/bin/luac")) QCOMPARE(QProcess::execute("/usr/bin/luac", {"-p", hypr + "/settings.lua"}), 0);
    }

    void aScreenChangeAsksFirst() {
        d->js("open('displays'); zone = 'side'");
        QTRY_VERIFY(d->js("displays.s.monitors.length === 2").toBool());
        d->js("displays.change('DP-2', { scale: 2 })");
        QTRY_VERIFY(d->js("displays.s.pending > 0").toBool());
        QVERIFY(slurp(qEnvironmentVariable("FAKE") + "/lua").contains("hl.monitor({ output = \"DP-2\", mode = \"2560x1440@143.97\", position = \"1536x0\", scale = 2"));
        const QString file = home() + "/.config/hypr/monitors.lua";
        d->key(Qt::Key_Escape);   // no: back to how it was, and nothing written
        QTRY_COMPARE(d->js("displays.s.pending").toInt(), 0);
        QCOMPARE(slurp(file), QString("-- a made-up monitors.lua\n"));
        d->js("displays.change('DP-2', { scale: 2 })");
        QTRY_VERIFY(d->js("displays.s.pending > 0").toBool());
        d->key(Qt::Key_Return);   // yes
        QTRY_COMPARE(d->js("displays.s.pending").toInt(), 0);
        QTRY_VERIFY2(slurp(file).contains("scale = 2"), qPrintable(slurp(file)));
        QVERIFY(slurp(file).startsWith("-- a made-up monitors.lua\n"));
        QVERIFY(slurp(file).contains("-- displays app: begin"));
    }

    void theLastGroupCounts() {
        d->js("open('accounts')");
        QTRY_COMPARE(d->js("people.s.admin").toBool(), true);   // "tide wheel\n": wheel is last on the line
        QTRY_COMPARE(d->js("people.s.github").toString(), QString("tidewalker"));
    }

    void lockTimeIsSaved() {
        d->js("open('power')");
        d->js("power.setLock(600)");
        QTRY_VERIFY(QJsonDocument::fromJson(slurp(home() + "/.config/omarchy/shell.json").toUtf8()).object().value("idle").toObject().value("lock").toInt() == 600);
        // The rest of the file is as it was.
        QVERIFY(slurp(home() + "/.config/omarchy/shell.json").contains("\"format\": \"HH:mm\""));
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }
};

QTEST_MAIN(SettingsTests)
#include "settings_tests.moc"
