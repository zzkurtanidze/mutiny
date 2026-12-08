#include <csignal>
#include <sys/prctl.h>
#include "sound.h"
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>

Sound::Sound() {
    // pactl tells us when anything changes, so nothing is asked on a timer.
    m_soon.setSingleShot(true);
    m_soon.setInterval(80);
    connect(&m_soon, &QTimer::timeout, this, [this] { refresh(); });
    connect(&m_events, &QProcess::readyReadStandardOutput, this, [this] { m_events.readAllStandardOutput(); m_soon.start(); });
    // If the app is killed, the listener goes with it instead of living on alone.
    m_events.setChildProcessModifier([] { ::prctl(PR_SET_PDEATHSIG, SIGTERM); });
}

void Sound::activated() { m_events.start("pactl", {"subscribe"}); }
void Sound::deactivated() {
    if (m_events.state() != QProcess::NotRunning) { m_events.kill(); m_events.waitForFinished(500); }
}

static int loudest(const QJsonObject &volume) {
    int best = 0;
    for (const auto &channel : volume) best = qMax(best, channel.toObject().value("value_percent").toString().remove('%').trimmed().toInt());
    return best;
}

QVariantList Sound::parseDevices(const QByteArray &json, bool sources) {
    QVariantList list;
    for (const auto &v : QJsonDocument::fromJson(json).array()) {
        const QJsonObject o = v.toObject(), props = o.value("properties").toObject();
        // Every speaker also shows up as something to record from; that is not a microphone.
        if (sources && (props.value("device.class").toString() == "monitor" || o.value("name").toString().endsWith(".monitor"))) continue;
        QString label = o.value("description").toString(), port;
        bool available = true;
        for (const auto &p : o.value("ports").toArray()) {
            const QJsonObject po = p.toObject();
            if (po.value("name") != o.value("active_port")) continue;
            port = po.value("description").toString();
            available = po.value("availability").toString() != "not available";
        }
        list << QVariantMap{{"id", o.value("index").toInt()}, {"name", o.value("name").toString()}, {"label", port.isEmpty() ? label : port},
                            {"device", label}, {"volume", loudest(o.value("volume").toObject())}, {"muted", o.value("mute").toBool()},
                            {"balance", qRound(o.value("balance").toDouble() * 100)}, {"stereo", o.value("volume").toObject().size() == 2},
                            {"available", available}};
    }
    return list;
}

QVariantList Sound::parseApps(const QByteArray &json) {
    QVariantList list;
    for (const auto &v : QJsonDocument::fromJson(json).array()) {
        const QJsonObject o = v.toObject(), props = o.value("properties").toObject();
        QString name = props.value("application.name").toString();
        if (name.isEmpty()) name = props.value("media.name").toString();
        if (name.isEmpty()) name = props.value("application.process.binary").toString();
        list << QVariantMap{{"id", o.value("index").toInt()}, {"name", name}, {"playing", props.value("media.name").toString()},
                            {"volume", loudest(o.value("volume").toObject())}, {"muted", o.value("mute").toBool()}};
    }
    return list;
}

QVariantList Sound::parseCards(const QByteArray &json) {
    QVariantList list;
    for (const auto &v : QJsonDocument::fromJson(json).array()) {
        const QJsonObject o = v.toObject(), props = o.value("properties").toObject();
        QVariantList profiles;
        const QJsonValue raw = o.value("profiles");
        auto add = [&](const QString &name, const QJsonObject &p) {
            if (name != "off" && !p.value("available").toBool(true)) return;
            profiles << QVariantMap{{"value", name}, {"label", p.value("description").toString(name).toLower()}};
        };
        // Kept in a variable: begin() and end() of two temporaries never meet.
        const QJsonObject named = raw.toObject();
        if (raw.isObject()) for (auto it = named.begin(); it != named.end(); ++it) add(it.key(), it.value().toObject());
        else for (const auto &p : raw.toArray()) add(p.toObject().value("name").toString(), p.toObject());
        QString label = props.value("device.description").toString();
        if (label.isEmpty()) label = props.value("alsa.card_name").toString();
        list << QVariantMap{{"name", o.value("name").toString()}, {"label", label}, {"profile", o.value("active_profile").toString()}, {"profiles", profiles}};
    }
    return list;
}

void Sound::refresh() {
    run("pactl", {"-f", "json", "info"}, [this](int code, const QString &out, const QString &err) {
        const QJsonObject o = QJsonDocument::fromJson(out.toUtf8()).object();
        put("error", code == 0 ? QString() : code == -1 ? err : QStringLiteral("the sound service isn't answering"));
        m_output = o.value("default_sink_name").toString();
        m_input = o.value("default_source_name").toString();
        combine();
    });
    run("pactl", {"-f", "json", "list", "sinks"}, [this](int, const QString &out, const QString &) { m_outputs = parseDevices(out.toUtf8(), false); combine(); });
    run("pactl", {"-f", "json", "list", "sources"}, [this](int, const QString &out, const QString &) { m_inputs = parseDevices(out.toUtf8(), true); combine(); });
    run("pactl", {"-f", "json", "list", "sink-inputs"}, [this](int, const QString &out, const QString &) { put("apps", parseApps(out.toUtf8())); });
    run("pactl", {"-f", "json", "list", "cards"}, [this](int, const QString &out, const QString &) { put("cards", parseCards(out.toUtf8())); });
}

void Sound::combine() {
    put("outputs", m_outputs);
    put("inputs", m_inputs);
    put("output", m_output);
    put("input", m_input);
    for (const QVariant &d : m_outputs) {
        const QVariantMap m = d.toMap();
        if (m["name"] != m_output) continue;
        put("volume", m["volume"]);
        put("muted", m["muted"]);
        put("balance", m["balance"]);
        put("stereo", m["stereo"]);
    }
    for (const QVariant &d : m_inputs) {
        const QVariantMap m = d.toMap();
        if (m["name"] != m_input) continue;
        put("micVolume", m["volume"]);
        put("micMuted", m["muted"]);
    }
}

static QString percent(int v, int most = 100) { return QString::number(qBound(0, v, most)) + "%"; }

void Sound::setVolume(int v) {
    put("volume", qBound(0, v, 100));
    // Moving the level un-mutes, as the volume keys do.
    if (m_s.value("muted").toBool() && v > 0) setMuted(false);
    run("pactl", {"set-sink-volume", "@DEFAULT_SINK@", percent(v)});
}

void Sound::setMuted(bool on) {
    put("muted", on);
    run("pactl", {"set-sink-mute", "@DEFAULT_SINK@", on ? "1" : "0"});
}

void Sound::setBalance(int b) {
    b = qBound(-100, b, 100);
    put("balance", b);
    const int v = m_s.value("volume").toInt();
    run("pactl", {"set-sink-volume", "@DEFAULT_SINK@", percent(b > 0 ? v * (100 - b) / 100 : v), percent(b < 0 ? v * (100 + b) / 100 : v)});
}

void Sound::setOutput(const QString &name) {
    put("output", name);
    // What is already playing follows to the new speakers.
    const QVariantList apps = m_s.value("apps").toList();
    act("pactl", {"set-default-sink", name}, "couldn't switch the output", [this, name, apps] {
        for (const QVariant &a : apps) run("pactl", {"move-sink-input", QString::number(a.toMap()["id"].toInt()), name});
    });
}

void Sound::setMicVolume(int v) {
    put("micVolume", qBound(0, v, 100));
    run("pactl", {"set-source-volume", "@DEFAULT_SOURCE@", percent(v)});
}

void Sound::setMicMuted(bool on) {
    put("micMuted", on);
    run("pactl", {"set-source-mute", "@DEFAULT_SOURCE@", on ? "1" : "0"});
}

void Sound::setInput(const QString &name) {
    put("input", name);
    act("pactl", {"set-default-source", name}, "couldn't switch the microphone");
}

void Sound::setAppVolume(int id, int v) { run("pactl", {"set-sink-input-volume", QString::number(id), percent(v)}); }
void Sound::setAppMuted(int id, bool on) { act("pactl", {"set-sink-input-mute", QString::number(id), on ? "1" : "0"}); }
void Sound::setProfile(const QString &card, const QString &profile) { act("pactl", {"set-card-profile", card, profile}, "couldn't switch the profile"); }

void Sound::test() {
    emit said("left, then right");
    run("speaker-test", {"-t", "wav", "-c", "2", "-l", "1"}, [this](int code, const QString &out, const QString &err) {
        if (code != 0) emit said("couldn't play the test" + reason(code == -1 ? QString() : out, err));
    }, 15000);
}
