#include "displays.h"
#include "hypr.h"
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QSize>
#include <cmath>

static const char *BEGIN = "-- displays app: begin (written by the Displays app; edit there)";
static const char *END = "-- displays app: end";
static QString rulesPath() { return Section::home() + "/.local/state/zzdisplays-rules.json"; }
static QString monitorsPath() { return Section::home() + "/.config/hypr/monitors.lua"; }
static QString sunsetPath() { return Section::home() + "/.config/hypr/hyprsunset.conf"; }

Displays::Displays() : Section(3000) {
    // A change that could leave the screen unreadable undoes itself unless it is kept.
    m_countdown.setInterval(1000);
    connect(&m_countdown, &QTimer::timeout, this, [this] {
        const int left = m_s.value("pending").toInt() - 1;
        if (left <= 0) revert();
        else put("pending", left);
    });
}

QVariantList Displays::parseMonitors(const QByteArray &json) {
    QVariantList list;
    static const QRegularExpression mode("^(\\d+)x(\\d+)@([\\d.]+)Hz$");
    for (const auto &v : QJsonDocument::fromJson(json).array()) {
        const QJsonObject o = v.toObject();
        const QString name = o.value("name").toString();
        const bool internal = name.startsWith("eDP") || name.startsWith("LVDS") || name.startsWith("DSI");
        const int w = o.value("width").toInt(), h = o.value("height").toInt();
        const double scale = o.value("scale").toDouble(1);
        QStringList resolutions;
        QVariantList rates, modes;
        for (const auto &mv : o.value("availableModes").toArray()) {
            const auto m = mode.match(mv.toString());
            if (!m.hasMatch()) continue;
            const QString size = m.captured(1) + "x" + m.captured(2);
            const double hz = m.captured(3).toDouble();
            modes << QVariantMap{{"size", size}, {"hz", hz}};
            if (!resolutions.contains(size)) resolutions << size;
            if (size == QString("%1x%2").arg(w).arg(h) && !rates.contains(hz)) rates << hz;
        }
        std::sort(resolutions.begin(), resolutions.end(), [](const QString &a, const QString &b) {
            const long long pa = a.section('x', 0, 0).toLongLong() * a.section('x', 1).toLongLong(), pb = b.section('x', 0, 0).toLongLong() * b.section('x', 1).toLongLong();
            return pa != pb ? pa > pb : a > b;
        });
        std::sort(rates.begin(), rates.end(), [](const QVariant &a, const QVariant &b) { return a.toDouble() > b.toDouble(); });
        // Only sizes that land on whole pixels look sharp, and Hyprland refuses the rest.
        QVariantList scales;
        for (double s : {1.0, 1.25, 1.5, 1.6, 1.75, 2.0, 2.5, 3.0}) {
            const double lw = w / s, lh = h / s;
            const bool whole = std::abs(lw - std::round(lw)) < 0.01 && std::abs(lh - std::round(lh)) < 0.01;
            if ((whole && lw >= 640) || std::abs(s - scale) < 0.005) scales << s;
        }
        if (w > 0 && std::none_of(scales.begin(), scales.end(), [&](const QVariant &s) { return std::abs(s.toDouble() - scale) < 0.005; })) scales << scale;
        QString label = (o.value("make").toString() + " " + o.value("model").toString()).trimmed();
        if (internal || label.isEmpty()) label = internal ? "built-in display" : name;
        const QString mirror = o.value("mirrorOf").toString();
        list << QVariantMap{{"name", name}, {"label", label}, {"internal", internal}, {"enabled", !o.value("disabled").toBool()},
                            {"width", w}, {"height", h}, {"refresh", o.value("refreshRate").toDouble()}, {"scale", scale},
                            {"transform", o.value("transform").toInt()}, {"x", o.value("x").toInt()}, {"y", o.value("y").toInt()},
                            {"vrr", o.value("vrr").toBool()}, {"mirror", mirror == "none" ? QString() : mirror},
                            {"resolution", QString("%1x%2").arg(w).arg(h)}, {"resolutions", resolutions}, {"rates", rates},
                            {"scales", scales}, {"modes", modes}, {"focused", o.value("focused").toBool()}};
    }
    return list;
}

QVariantMap Displays::ruleFor(const QVariantMap &m) {
    QVariantMap r{{"output", m["name"]}, {"scale", m["scale"]}, {"transform", m["transform"]}, {"vrr", m["vrr"].toBool() ? 1 : 0}};
    r["mode"] = m["width"].toInt() > 0 ? QString("%1x%2@%3").arg(m["width"].toInt()).arg(m["height"].toInt()).arg(m["refresh"].toDouble(), 0, 'f', 2) : "preferred";
    r["position"] = QString("%1x%2").arg(m["x"].toInt()).arg(m["y"].toInt());
    if (!m["mirror"].toString().isEmpty()) r["mirror"] = m["mirror"];
    if (!m["enabled"].toBool()) r["disabled"] = true;
    return r;
}

QString Displays::rule(const QVariantMap &r, bool live) {
    QStringList parts;
    for (const QString k : {"output", "mode", "position", "scale", "transform", "vrr", "mirror", "disabled"}) {
        if (!r.contains(k)) continue;
        QVariant v = r[k];
        // A saved rule leaves these out; a live one must say them to switch them off.
        if (k == "mirror" && v.toString().isEmpty()) { if (!live) continue; v = QString(); }
        if (k == "disabled" && !v.toBool() && !live) continue;
        parts << k + " = " + Hypr::value(v);
    }
    return "hl.monitor({ " + parts.join(", ") + " })";
}

QString Displays::block(const QString &text, const QVariantMap &rules) {
    QString out = text;
    static const QRegularExpression old("\\n*" + QRegularExpression::escape(BEGIN) + ".*?" + QRegularExpression::escape(END) + "\\n?",
                                        QRegularExpression::DotMatchesEverythingOption);
    out.replace(old, "\n");
    while (out.endsWith('\n')) out.chop(1);
    out += '\n';
    if (rules.isEmpty()) return out;
    QStringList lines;
    for (auto it = rules.begin(); it != rules.end(); ++it) lines << rule(it.value().toMap(), false);
    return out + "\n" + BEGIN + "\n" + lines.join('\n') + "\n" + END + "\n";
}

QString Displays::sunset(bool scheduled, const QString &from, const QString &to, int kelvin) {
    QString out = "# Written by the settings app (displays, night light).\n"
                  "# By day the screen is left exactly as it is.\n"
                  "profile {\n    time = " + (scheduled ? to : QString("07:00")) + "\n    identity = true\n}\n";
    if (scheduled) out += "\nprofile {\n    time = " + from + "\n    temperature = " + QString::number(kelvin) + "\n}\n";
    return out;
}

QVariantMap Displays::monitor(const QString &output) const {
    for (const QVariant &m : m_s.value("monitors").toList())
        if (m.toMap()["name"] == output) return m.toMap();
    return {};
}

QVariantMap Displays::rules() const { return QJsonDocument::fromJson(read(rulesPath()).toUtf8()).object().toVariantMap(); }

void Displays::refresh() {
    run("hyprctl", {"monitors", "all", "-j"}, [this](int code, const QString &out, const QString &err) {
        put("error", code == 0 ? QString() : code == -1 ? err : QStringLiteral("hyprland isn't answering"));
        if (code == 0) put("monitors", parseMonitors(out.toUtf8()));
    }, 5000);
    run("brightnessctl", {"-m"}, [this](int code, const QString &out, const QString &) {
        const QString p = out.section(',', 3, 3).trimmed();
        put("brightness", code == 0 && p.endsWith('%') ? p.chopped(1).toInt() : -1);
    }, 5000);
    run("omarchy-toggle-nightlight", {"--status"}, [this](int code, const QString &out, const QString &) {
        const QJsonObject o = QJsonDocument::fromJson(out.toUtf8()).object();
        put("nightAvailable", code == 0);
        put("night", o.value("enabled").toBool());
    }, 5000);
    const QVariantMap night = Hypr::saved().value("@night").toMap();
    put("warmth", night.value("temp", 4000).toInt());
    put("scheduled", night.value("scheduled").toBool());
    put("from", night.value("from", "20:00").toString());
    put("to", night.value("to", "07:00").toString());
}

void Displays::apply(const QVariantMap &r, std::function<void(bool)> done) {
    Hypr::eval(this, rule(r, true), [this, done](const QString &error) {
        if (!error.isEmpty()) emit said("the screen didn't take that" + error);
        if (done) done(error.isEmpty());
        refresh();
    });
}

void Displays::save(const QVariantMap &r) {
    QVariantMap all = rules();
    all.insert(r["output"].toString(), r);
    if (!write(rulesPath(), QJsonDocument::fromVariant(all).toJson())) emit said("couldn't save the screen setup");
    const QString text = read(monitorsPath());
    if (!text.isEmpty() && !write(monitorsPath(), block(text, all).toUtf8())) emit said("couldn't save the screen setup");
}

void Displays::change(const QString &output, const QVariantMap &what) {
    const QVariantMap now = monitor(output);
    if (now.isEmpty()) return;
    if (!m_waiting.isEmpty()) keep();
    QVariantMap r = rules().value(output).toMap();
    const QVariantMap live = ruleFor(now);
    // Start from how the screen really is; a saved rule may be older than that.
    for (auto it = live.begin(); it != live.end(); ++it) r.insert(it.key(), it.value());
    r["output"] = output;
    if (now["mirror"].toString().isEmpty()) r.remove("mirror");
    if (now["enabled"].toBool()) r.remove("disabled");

    bool risky = false;
    auto best = [&](const QString &size, double wanted) {
        double pick = 0;
        for (const QVariant &m : now["modes"].toList()) {
            const QVariantMap mm = m.toMap();
            if (mm["size"] != size) continue;
            const double hz = mm["hz"].toDouble();
            if (wanted > 0 ? std::abs(hz - wanted) < std::abs(pick - wanted) : hz > pick) pick = hz;
        }
        return pick;
    };
    if (what.contains("resolution")) {
        const QString size = what["resolution"].toString();
        const double hz = best(size, 0);
        if (hz <= 0) return;
        r["mode"] = size + "@" + QString::number(hz, 'f', 2);
        risky = true;
    }
    if (what.contains("rate")) {
        const double hz = best(now["resolution"].toString(), what["rate"].toDouble());
        if (hz <= 0) return;
        r["mode"] = now["resolution"].toString() + "@" + QString::number(hz, 'f', 2);
        risky = true;
    }
    if (what.contains("scale")) { r["scale"] = qBound(0.5, what["scale"].toDouble(), 4.0); risky = true; }
    if (what.contains("transform")) { r["transform"] = qBound(0, what["transform"].toInt(), 3); risky = true; }
    if (what.contains("vrr")) r["vrr"] = what["vrr"].toBool() ? 1 : 0;
    if (what.contains("position")) r["position"] = what["position"].toString();
    if (what.contains("mirror")) { r["mirror"] = what["mirror"].toString(); risky = true; }
    if (what.contains("disabled")) {
        int others = 0;
        for (const QVariant &m : m_s.value("monitors").toList()) others += m.toMap()["name"] != output && m.toMap()["enabled"].toBool();
        if (what["disabled"].toBool() && !others) { emit said("that is the only screen that is on"); return; }
        r["disabled"] = what["disabled"].toBool();
        risky = true;
    }

    apply(r, [this, r, live, risky](bool ok) {
        if (!ok) return;
        if (!risky) { save(r); return; }
        m_previous = live;
        m_waiting = r;
        put("pending", 15);
        m_countdown.start();
    });
}

void Displays::place(const QString &output, const QString &side, const QString &of) {
    const QVariantMap a = monitor(output), b = monitor(of);
    if (a.isEmpty() || b.isEmpty()) return;
    auto size = [](const QVariantMap &m) {
        const bool turned = m["transform"].toInt() % 2;
        const double s = qMax(0.5, m["scale"].toDouble());
        return QSize(qRound((turned ? m["height"] : m["width"]).toInt() / s), qRound((turned ? m["width"] : m["height"]).toInt() / s));
    };
    const QSize sa = size(a), sb = size(b);
    int x = b["x"].toInt(), y = b["y"].toInt();
    if (side == "left") x -= sa.width();
    else if (side == "right") x += sb.width();
    else if (side == "above") y -= sa.height();
    else if (side == "below") y += sb.height();
    else return;
    change(output, {{"position", QString("%1x%2").arg(x).arg(y)}});
}

void Displays::keep() {
    if (m_waiting.isEmpty()) return;
    m_countdown.stop();
    save(m_waiting);
    m_waiting.clear();
    m_previous.clear();
    put("pending", 0);
}

void Displays::revert() {
    m_countdown.stop();
    put("pending", 0);
    if (m_previous.isEmpty()) return;
    const QVariantMap back = m_previous;
    m_previous.clear();
    m_waiting.clear();
    apply(back, [this](bool ok) { emit said(ok ? "the screen is back as it was" : "couldn't put the screen back"); });
}

void Displays::setBrightness(int percent) {
    percent = qBound(1, percent, 100);
    put("brightness", percent);
    run("brightnessctl", {"-q", "set", QString::number(percent) + "%"});
}

void Displays::setNight(bool on) {
    if (on == m_s.value("night").toBool()) return;
    put("night", on);
    const int kelvin = m_s.value("warmth").toInt();
    act("omarchy-toggle-nightlight", {}, "couldn't switch night light", [this, on, kelvin] {
        if (on && kelvin != 4000) run("hyprctl", {"hyprsunset", "temperature", QString::number(kelvin)});
    });
}

void Displays::setWarmth(int kelvin) {
    kelvin = qBound(2500, kelvin, 6000);
    put("warmth", kelvin);
    QVariantMap night = Hypr::saved().value("@night").toMap();
    night["temp"] = kelvin;
    Hypr::keep("@night", night);
    if (m_s.value("night").toBool()) run("hyprctl", {"hyprsunset", "temperature", QString::number(kelvin)});
    if (night.value("scheduled").toBool()) write(sunsetPath(), sunset(true, night["from"].toString(), night["to"].toString(), kelvin).toUtf8());
}

void Displays::setSchedule(bool on, const QString &from, const QString &to) {
    static const QRegularExpression time("^([01]\\d|2[0-3]):[0-5]\\d$");
    if (!time.match(from).hasMatch() || !time.match(to).hasMatch()) { emit said("times look like 20:00"); return; }
    QVariantMap night = Hypr::saved().value("@night").toMap();
    night["scheduled"] = on;
    night["from"] = from;
    night["to"] = to;
    Hypr::keep("@night", night);
    const QString backup = sunsetPath() + ".bak.before-settings";
    if (QFile::exists(sunsetPath()) && !QFile::exists(backup)) QFile::copy(sunsetPath(), backup);
    if (!write(sunsetPath(), sunset(on, from, to, night.value("temp", 4000).toInt()).toUtf8())) { emit said("couldn't save the schedule"); return; }
    put("scheduled", on);
    put("from", from);
    put("to", to);
    act("omarchy-restart-hyprsunset", {}, "couldn't restart night light");
}
