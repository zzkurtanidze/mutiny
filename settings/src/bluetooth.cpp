#include "bluetooth.h"
#include <QRegularExpression>
#include <memory>

Bluetooth::Bluetooth() : Section(2500) {
    // Looking for new devices costs battery, so it only runs while the page is open.
    m_again.setInterval(13000);
    connect(&m_again, &QTimer::timeout, this, &Bluetooth::look);
}

void Bluetooth::activated() { look(); m_again.start(); }

void Bluetooth::deactivated() {
    m_again.stop();
    if (m_scan.state() != QProcess::NotRunning) { m_scan.kill(); m_scan.waitForFinished(500); }
    put("scanning", false);
}

void Bluetooth::look() {
    if (!m_s.value("on").toBool() || m_scan.state() != QProcess::NotRunning) return;
    m_scan.start("bluetoothctl", {"--timeout", "10", "scan", "on"});
}

QVariantMap Bluetooth::parseShow(const QString &out) {
    QVariantMap m{{"available", out.contains("Controller ")}};
    for (const QString &line : out.split('\n')) {
        const QString key = line.section(':', 0, 0).trimmed(), text = line.section(':', 1).trimmed();
        if (key == "Powered") m["on"] = text == "yes";
        else if (key == "Discoverable") m["discoverable"] = text == "yes";
        else if (key == "Discovering") m["scanning"] = text == "yes";
        else if (key == "Alias") m["name"] = text;
    }
    return m;
}

QVariantList Bluetooth::parseDevices(const QString &out) {
    QVariantList list;
    static const QRegularExpression line("^Device ((?:[0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}) (.*)$", QRegularExpression::MultilineOption);
    auto it = line.globalMatch(out);
    while (it.hasNext()) {
        const auto m = it.next();
        list << QVariantMap{{"address", m.captured(1).toUpper()}, {"name", m.captured(2).trimmed()}};
    }
    return list;
}

QVariantMap Bluetooth::parseInfo(const QString &out) {
    QVariantMap m{{"battery", -1}};
    for (const QString &line : out.split('\n')) {
        const QString key = line.section(':', 0, 0).trimmed(), text = line.section(':', 1).trimmed();
        if (key == "Icon") m["kind"] = text;
        else if (key == "Paired") m["paired"] = text == "yes";
        else if (key == "Connected") m["connected"] = text == "yes";
        else if (key == "Battery Percentage") m["battery"] = text.section('(', 1).section(')', 0, 0).toInt();
    }
    return m;
}

void Bluetooth::refresh() {
    run("bluetoothctl", {"show"}, [this](int code, const QString &out, const QString &err) {
        const QVariantMap m = parseShow(out);
        put("error", code == -1 ? err : QString());
        put("available", m.value("available").toBool());
        put("on", m.value("on").toBool());
        put("discoverable", m.value("discoverable").toBool());
        put("scanning", m.value("scanning").toBool());
        put("name", m.value("name"));
    }, 4000);

    // Three short lists say which devices exist, which are ours, and which are connected.
    struct Lists { QVariantList all, paired, connected; int waiting = 3; };
    auto lists = std::make_shared<Lists>();
    auto done = [this, lists] {
        if (--lists->waiting) return;
        auto addresses = [](const QVariantList &l) { QStringList a; for (const QVariant &d : l) a << d.toMap()["address"].toString(); return a; };
        const QStringList paired = addresses(lists->paired), connected = addresses(lists->connected);
        static const QRegularExpression nameless("^([0-9A-Fa-f]{2}-){5}[0-9A-Fa-f]{2}$");
        QVariantList mine, near;
        for (const QVariant &d : lists->all) {
            QVariantMap m = d.toMap();
            const QString address = m["address"].toString();
            m["paired"] = paired.contains(address);
            m["connected"] = connected.contains(address);
            const QVariantMap info = m_info.value(address).toMap();
            m["kind"] = info.value("kind");
            m["battery"] = info.value("battery", -1);
            if (m["paired"].toBool()) {
                mine << m;
                run("bluetoothctl", {"info", address}, [this, address](int, const QString &out, const QString &) { m_info.insert(address, parseInfo(out)); }, 4000);
            } else if (!nameless.match(m["name"].toString()).hasMatch()) {
                near << m;
            }
        }
        put("devices", mine);
        put("nearby", near);
    };
    run("bluetoothctl", {"devices"}, [lists, done](int, const QString &out, const QString &) { lists->all = parseDevices(out); done(); }, 4000);
    run("bluetoothctl", {"devices", "Paired"}, [lists, done](int, const QString &out, const QString &) { lists->paired = parseDevices(out); done(); }, 4000);
    run("bluetoothctl", {"devices", "Connected"}, [lists, done](int, const QString &out, const QString &) { lists->connected = parseDevices(out); done(); }, 4000);
}

void Bluetooth::setOn(bool on) {
    put("on", on);
    auto then = [this, on] { if (on) QTimer::singleShot(1500, this, &Bluetooth::look); };
    // Omarchy's switch survives a reboot; plain bluetoothctl does not.
    if (has("omarchy-bluetooth-power")) act("omarchy-bluetooth-power", {on ? "on" : "off"}, "couldn't switch bluetooth", then);
    else act("bluetoothctl", {"power", on ? "on" : "off"}, "couldn't switch bluetooth", then);
}

void Bluetooth::setDiscoverable(bool on) { act("bluetoothctl", {"discoverable", on ? "on" : "off"}, "couldn't change it"); }

void Bluetooth::device(const QString &what, const QString &address) {
    static const QRegularExpression valid("^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$");
    if (!valid.match(address).hasMatch() || !QStringList{"pair", "connect", "disconnect", "forget"}.contains(what)) return;
    put("busy", address);
    auto check = [this, what, address](int, const QString &, const QString &) {
        // The helper never fails out loud, so look at what came of it.
        run("bluetoothctl", {"info", address}, [this, what, address](int, const QString &out, const QString &) {
            const QVariantMap info = parseInfo(out);
            put("busy", QString());
            if (what == "pair" && !info.value("paired").toBool()) emit said("couldn't pair with it: is it in pairing mode?");
            else if (what == "connect" && !info.value("connected").toBool()) emit said("couldn't connect: is it on and close by?");
            refresh();
        }, 4000);
    };
    if (has("omarchy-bluetooth-device")) run("omarchy-bluetooth-device", {what, address}, check, 60000);
    else run("bluetoothctl", {what == "forget" ? "remove" : what, address}, check, 45000);
}
