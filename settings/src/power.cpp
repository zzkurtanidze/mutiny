#include "power.h"
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>

static QString state() { return Section::home() + "/.local/state/omarchy"; }

QVariantMap Power::parseBattery(const QString &dump) {
    QVariantMap b{{"present", false}};
    bool inBattery = false;
    for (const QString &line : dump.split('\n')) {
        if (line.startsWith("Device:")) {
            // The first real battery; mice and headsets report theirs elsewhere.
            if (b["present"].toBool()) inBattery = false;
            else if (line.contains("/battery_")) { inBattery = true; b["present"] = true; }
            continue;
        }
        if (line.startsWith("Daemon:")) inBattery = false;
        const QString key = line.section(':', 0, 0).trimmed(), text = line.section(':', 1).trimmed();
        if (key == "on-battery") b["onBattery"] = text == "yes";
        if (!inBattery) continue;
        if (key == "state") b["state"] = text;
        else if (key == "percentage") b["percent"] = qRound(text.chopped(text.endsWith('%') ? 1 : 0).toDouble());
        else if (key == "time to empty" || key == "time to full") b["time"] = text;
        else if (key == "energy-full") b["full"] = text.section(' ', 0, 0).toDouble();
        else if (key == "energy-full-design") b["design"] = text.section(' ', 0, 0).toDouble();
        else if (key == "energy-rate") b["rate"] = text.section(' ', 0, 0).toDouble();
        else if (key == "charge-cycles") b["cycles"] = text.toInt();
        else if (key == "model") b["model"] = text;
        else if (key == "vendor") b["vendor"] = text;
    }
    if (b.value("design").toDouble() > 0) b["health"] = qMin(100, qRound(b["full"].toDouble() / b["design"].toDouble() * 100));
    return b;
}

QStringList Power::parseProfiles(const QString &out, QString *current) {
    QStringList names;
    for (const QString &line : out.split('\n')) {
        if (line.startsWith("    ") || !line.trimmed().endsWith(':')) continue;
        const QString name = line.trimmed().chopped(1).remove('*').trimmed();
        if (line.trimmed().startsWith('*') && current) *current = name;
        names << name;
    }
    // From gentle to fast, however the tool happens to list them.
    QStringList ordered;
    for (const QString n : {"power-saver", "balanced", "performance"})
        if (names.contains(n)) ordered << n;
    return ordered;
}

void Power::refresh() {
    run("upower", {"-d"}, [this](int code, const QString &out, const QString &) {
        const QVariantMap b = parseBattery(out);
        put("battery", b);
        put("onBattery", code == 0 && b.value("onBattery").toBool());
    });
    run("powerprofilesctl", {"list"}, [this](int code, const QString &out, const QString &) {
        QString current;
        const QStringList names = code == 0 ? parseProfiles(out, &current) : QStringList();
        put("profiles", names);
        put("profile", current);
        // What Omarchy switches to when the charger goes in or out.
        const QString ac = read(state() + "/powerprofiles/ac").trimmed(), battery = read(state() + "/powerprofiles/battery").trimmed();
        put("profileAc", names.contains(ac) ? ac : names.contains("performance") ? "performance" : "balanced");
        put("profileBattery", names.contains(battery) ? battery : "balanced");
    });
    const QJsonObject idle = QJsonDocument::fromJson(read(home() + "/.config/omarchy/shell.json").toUtf8()).object().value("idle").toObject();
    put("lock", idle.value("lock").toInt(300));
    put("screensaver", idle.value("screensaver").toInt(150));
    put("stayAwake", QFile::exists(state() + "/indicators/stay-awake"));
    put("suspend", !QFile::exists(state() + "/toggles/suspend-off"));
}

void Power::setProfile(const QString &source, const QString &profile) {
    if ((source != "ac" && source != "battery") || !m_s.value("profiles").toStringList().contains(profile)) return;
    put(source == "ac" ? "profileAc" : "profileBattery", profile);
    const bool now = (source == "battery") == m_s.value("onBattery").toBool();
    // The other one is only remembered; it takes over when the charger changes.
    if (!now) { write(state() + "/powerprofiles/" + source, (profile + "\n").toUtf8()); return; }
    if (has("omarchy-powerprofiles-set")) act("omarchy-powerprofiles-set", {source, profile}, "couldn't switch the power mode");
    else act("powerprofilesctl", {"set", profile}, "couldn't switch the power mode");
    write(state() + "/powerprofiles/" + source, (profile + "\n").toUtf8());
}

void Power::setLock(int seconds) { put("lock", seconds); shellEdit(QString(".idle.lock = %1").arg(qMax(0, seconds))); }
void Power::setScreensaver(int seconds) { put("screensaver", seconds); shellEdit(QString(".idle.screensaver = %1").arg(qMax(0, seconds))); }

void Power::setStayAwake(bool on) {
    put("stayAwake", on);
    act("omarchy-toggle-idle", {on ? "stay-awake" : "allow-idle"}, "couldn't change it");
}

void Power::setSuspend(bool offered) {
    put("suspend", offered);
    act("omarchy-toggle", {"suspend-off", offered ? "off" : "on"}, "couldn't change it");
}
