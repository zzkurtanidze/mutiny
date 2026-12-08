#include "network.h"
#include <QDir>

Network::Network() : Section(4000) {
    m_scan.setInterval(12000);
    connect(&m_scan, &QTimer::timeout, this, &Network::scan);
}

void Network::activated() { scan(); m_scan.start(); extras(); }
void Network::deactivated() { m_scan.stop(); put("password", QString()); put("passwordFor", QString()); }

QString Network::band(int mhz) { return mhz <= 0 ? QString() : mhz < 3000 ? "2.4" : mhz < 5925 ? "5" : "6"; }

// One row per name: the one in use, or else the strongest.
QVariantList Network::parseWifi(const QString &out) {
    QList<QVariantMap> list;
    for (const QString &line : out.split('\n', Qt::SkipEmptyParts)) {
        const QStringList f = fields(line);
        if (f.size() < 5 || f[1].isEmpty()) continue;
        const QString security = f[3] == "--" ? QString() : f[3];
        QVariantMap n{{"ssid", f[1]}, {"signal", f[2].toInt()}, {"security", security.toLower()}, {"secure", !security.isEmpty()},
                      {"band", band(f[4].section(' ', 0, 0).toInt())}, {"active", f[0] == "*"}, {"rate", f.value(5)}};
        bool merged = false;
        for (QVariantMap &old : list) {
            if (old["ssid"] != n["ssid"]) continue;
            merged = true;
            if (n["active"].toBool() || (!old["active"].toBool() && n["signal"].toInt() > old["signal"].toInt())) old = n;
        }
        if (!merged) list << n;
    }
    std::stable_sort(list.begin(), list.end(), [](const QVariantMap &a, const QVariantMap &b) {
        if (a["active"] != b["active"]) return a["active"].toBool();
        return a["signal"].toInt() > b["signal"].toInt();
    });
    QVariantList out2;
    for (const auto &n : list) out2 << n;
    return out2;
}

// Real adapters only: containers and bridges are not something to set up here.
QVariantList Network::parseDevices(const QString &out) {
    QVariantList list;
    for (const QString &line : out.split('\n', Qt::SkipEmptyParts)) {
        const QStringList f = fields(line);
        if (f.size() < 4 || (f[1] != "wifi" && f[1] != "ethernet") || f[2] == "unmanaged" || f[0].startsWith("veth")) continue;
        list << QVariantMap{{"device", f[0]}, {"type", f[1]}, {"state", f[2]}, {"connection", f[3]}, {"connected", f[2].startsWith("connected")}};
    }
    return list;
}

QVariantList Network::parseSaved(const QString &out) {
    QVariantList list;
    for (const QString &line : out.split('\n', Qt::SkipEmptyParts)) {
        const QStringList f = fields(line);
        if (f.size() < 5) continue;
        const QString type = f[2] == "802-11-wireless" ? "wifi" : f[2] == "802-3-ethernet" ? "ethernet" : f[2];
        if (type != "wifi" && type != "vpn" && type != "wireguard") continue;
        list << QVariantMap{{"name", f[0]}, {"uuid", f[1]}, {"type", type}, {"auto", f[3] == "yes"}, {"active", f[4] == "yes"}};
    }
    return list;
}

QVariantMap Network::parseDetails(const QString &out) {
    QVariantMap all, one;
    QStringList dns;
    auto close = [&] {
        if (one.contains("device")) { one["dns"] = dns.join(", "); all.insert(one["device"].toString(), one); }
        one.clear();
        dns.clear();
    };
    for (const QString &line : out.split('\n')) {
        if (line.trimmed().isEmpty()) { close(); continue; }
        const QStringList f = fields(line);
        const QString key = f[0].section('[', 0, 0), text = f.mid(1).join(':');
        if (key == "GENERAL.DEVICE") { close(); one["device"] = text; }
        else if (key == "GENERAL.HWADDR") one["mac"] = text.toLower();
        else if (key == "IP4.ADDRESS" && !one.contains("ip4")) one["ip4"] = text.section('/', 0, 0);
        else if (key == "IP6.ADDRESS" && !one.contains("ip6")) one["ip6"] = text.section('/', 0, 0);
        else if (key == "IP4.GATEWAY") one["gateway"] = text;
        else if (key == "IP4.DNS") dns << text;
    }
    close();
    return all;
}

void Network::refresh() {
    run("nmcli", {"-t", "-f", "WIFI", "general"}, [this](int code, const QString &out, const QString &err) {
        put("error", code == 0 ? QString() : code == -1 ? err : reason(out, err).mid(2));
        put("wifi", out.trimmed() == "enabled");
    });
    run("nmcli", {"-t", "-f", "DEVICE,TYPE,STATE,CONNECTION", "device"}, [this](int, const QString &out, const QString &) {
        m_devices = parseDevices(out);
        combine();
    });
    run("nmcli", {"-t", "-f", "NAME,UUID,TYPE,AUTOCONNECT,ACTIVE", "connection", "show"}, [this](int, const QString &out, const QString &) {
        m_saved = parseSaved(out);
        combine();
    });
    run("nmcli", {"-t", "-f", "IN-USE,SSID,SIGNAL,SECURITY,FREQ,RATE", "device", "wifi", "list", "--rescan", "no"},
        [this](int, const QString &out, const QString &) {
            m_networks = parseWifi(out);
            combine();
        });
    run("nmcli", {"-t", "-f", "GENERAL.DEVICE,GENERAL.HWADDR,IP4.ADDRESS,IP4.GATEWAY,IP4.DNS,IP6.ADDRESS", "device", "show"},
        [this](int, const QString &out, const QString &) {
            m_details = parseDetails(out);
            combine();
        });
    // Airplane mode is every radio switched off.
    const QDir rf("/sys/class/rfkill");
    const QStringList radios = rf.entryList({"rfkill*"}, QDir::Dirs);
    bool all = !radios.isEmpty();
    for (const QString &r : radios) all = all && read(rf.filePath(r + "/soft")).trimmed() == "1";
    put("airplane", all);
}

void Network::combine() {
    QString wifiDevice;
    QVariantList wired;
    for (const QVariant &d : m_devices) {
        QVariantMap m = d.toMap();
        const QVariantMap more = m_details.value(m["device"].toString()).toMap();
        for (auto it = more.begin(); it != more.end(); ++it) m.insert(it.key(), it.value());
        if (m["type"] == "wifi") { if (wifiDevice.isEmpty()) wifiDevice = m["device"].toString(); }
        else wired << m;
    }
    QStringList names;
    QVariantList saved, vpns;
    QString activeUuid;
    for (const QVariant &c : m_saved) {
        const QVariantMap m = c.toMap();
        if (m["type"] == "wifi") {
            names << m["name"].toString();
            saved << m;
            if (m["active"].toBool()) activeUuid = m["uuid"].toString();
        } else {
            vpns << m;
        }
    }
    QVariantList networks;
    QVariantMap current;
    for (const QVariant &n : m_networks) {
        QVariantMap m = n.toMap();
        m["saved"] = names.contains(m["ssid"].toString());
        if (m["active"].toBool()) {
            current = m;
            const QVariantMap more = m_details.value(wifiDevice).toMap();
            for (auto it = more.begin(); it != more.end(); ++it) current.insert(it.key(), it.value());
            current["uuid"] = activeUuid;
        }
        networks << m;
    }
    put("device", wifiDevice);
    put("wired", wired);
    put("saved", saved);
    put("vpns", vpns);
    put("networks", networks);
    put("current", current);
}

// Slower things that rarely change: asked when the page opens and after a change.
void Network::extras() {
    if (has("omarchy-dns"))
        run("omarchy-dns", {}, [this](int code, const QString &out, const QString &) { put("dns", code == 0 ? out.trimmed() : QString()); });
    if (has("omarchy-network-band"))
        run("omarchy-network-band", {}, [this](int, const QString &out, const QString &) {
            QVariantMap b;
            for (const QString &line : out.split('\n', Qt::SkipEmptyParts)) b.insert(line.section('\t', 0, 0), line.section('\t', 1));
            b["options"] = QStringList{"auto"} + b.value("available").toString().split(' ', Qt::SkipEmptyParts);
            put("band", b);
        });
}

void Network::scan() {
    if (!m_s.value("wifi").toBool()) return;
    run("nmcli", {"device", "wifi", "rescan"}, [this](int, const QString &, const QString &) { QTimer::singleShot(2500, this, [this] { refresh(); }); });
}

void Network::setWifi(bool on) {
    put("wifi", on);
    act("nmcli", {"radio", "wifi", on ? "on" : "off"}, "couldn't switch wi-fi", [this, on] { if (on) QTimer::singleShot(1500, this, &Network::scan); });
}

void Network::setAirplane(bool on) {
    act("nmcli", {"radio", "wifi", on ? "off" : "on"}, "couldn't switch wi-fi");
    if (has("omarchy-bluetooth-power")) act("omarchy-bluetooth-power", {on ? "off" : "on"});
    else act("rfkill", {on ? "block" : "unblock", "bluetooth"});
}

void Network::join(const QString &ssid, const QString &password, bool hidden) {
    bool known = false;
    for (const QVariant &c : m_saved) known = known || (c.toMap()["type"] == "wifi" && c.toMap()["name"] == ssid);
    QStringList args = known && password.isEmpty() ? QStringList{"connection", "up", "id", ssid} : QStringList{"device", "wifi", "connect", ssid};
    if (!password.isEmpty()) args << "password" << password;
    if (hidden) args << "hidden" << "yes";
    put("joining", ssid);
    run("nmcli", args, [this, ssid, known](int code, const QString &out, const QString &err) {
        put("joining", QString());
        if (code != 0) {
            emit said("couldn't join " + ssid + reason(out, err));
            // A first try that fails leaves a profile with the wrong password behind.
            if (!known) run("nmcli", {"connection", "delete", "id", ssid});
        }
        refresh();
        extras();
    }, 60000);
}

void Network::leave() {
    const QString device = m_s.value("device").toString();
    if (!device.isEmpty()) act("nmcli", {"device", "disconnect", device}, "couldn't disconnect");
}

void Network::forget(const QString &uuid) { act("nmcli", {"connection", "delete", "uuid", uuid}, "couldn't forget it"); }

void Network::setAuto(const QString &uuid, bool on) {
    act("nmcli", {"connection", "modify", "uuid", uuid, "connection.autoconnect", on ? "yes" : "no"}, "couldn't change it");
}

void Network::reveal(const QString &uuid) {
    run("nmcli", {"-s", "-g", "802-11-wireless-security.psk", "connection", "show", "uuid", uuid}, [this, uuid](int code, const QString &out, const QString &err) {
        if (code != 0 || out.trimmed().isEmpty()) { emit said("no password to show" + reason({}, err)); return; }
        put("password", out.trimmed());
        put("passwordFor", uuid);
    });
}

void Network::setVpn(const QString &uuid, bool on) {
    act("nmcli", {"connection", on ? "up" : "down", "uuid", uuid}, on ? "couldn't connect the vpn" : "couldn't disconnect the vpn", {}, 60000);
}

void Network::importVpn(const QString &file) {
    const QString type = file.endsWith(".ovpn") ? "openvpn" : "wireguard";
    act("nmcli", {"connection", "import", "type", type, "file", file}, "couldn't add that vpn");
}

void Network::setDns(const QString &provider) {
    if (provider == "Custom") { terminal("omarchy-dns Custom"); return; }
    act("omarchy-dns", {provider}, "couldn't change dns", [this] { extras(); }, 60000);
}

void Network::setBand(const QString &b) { act("omarchy-network-band", {b}, "couldn't change the band", [this] { extras(); }); }
