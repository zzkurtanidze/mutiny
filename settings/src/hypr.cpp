#include "hypr.h"
#include "section.h"
#include <QCoreApplication>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QTimer>

namespace {
QString storePath() { return Section::home() + "/.local/state/settings/hypr.json"; }
QString luaPath() { return Section::home() + "/.config/hypr/settings.lua"; }
QString mainPath() { return Section::home() + "/.config/hypr/hyprland.lua"; }

struct Store {
    QVariantMap map;
    bool loaded = false, dirty = false;
    QTimer timer;
    Store() {
        // A dragged slider changes a value many times a second; the files
        // are written once it rests.
        timer.setSingleShot(true);
        timer.setInterval(500);
        QObject::connect(&timer, &QTimer::timeout, [] { Hypr::flush(); });
        if (qApp) QObject::connect(qApp, &QCoreApplication::aboutToQuit, [] { Hypr::flush(); });
    }
    void load() {
        if (loaded) return;
        loaded = true;
        map = QJsonDocument::fromJson(Section::read(storePath()).toUtf8()).object().toVariantMap();
    }
};
Store &store() {
    static Store s;
    s.load();
    return s;
}

QString key(const QString &name) {
    static const QRegularExpression plain("^[A-Za-z_][A-Za-z0-9_]*$");
    return plain.match(name).hasMatch() ? name : "[" + Hypr::value(name) + "]";
}

void insert(QVariantMap &tree, const QStringList &path, int at, const QVariant &v) {
    if (at == path.size() - 1) { tree.insert(path[at], v); return; }
    QVariantMap child = tree.value(path[at]).toMap();
    insert(child, path, at + 1, v);
    tree.insert(path[at], child);
}

void table(QString &out, const QVariantMap &tree, int depth) {
    const QString pad(depth * 2, ' ');
    for (auto it = tree.begin(); it != tree.end(); ++it) {
        if (it.value().typeId() == QMetaType::QVariantMap) {
            out += pad + key(it.key()) + " = {\n";
            table(out, it.value().toMap(), depth + 1);
            out += pad + "},\n";
        } else {
            out += pad + key(it.key()) + " = " + Hypr::value(it.value()) + ",\n";
        }
    }
}
}

QVariantMap Hypr::parse(const QString &batch) {
    QVariantMap out;
    static const QRegularExpression object("\\{[^{}]*\\}");
    auto it = object.globalMatch(batch);
    while (it.hasNext()) {
        const QJsonObject o = QJsonDocument::fromJson(it.next().captured(0).toUtf8()).object();
        const QString name = o.value("option").toString();
        if (name.isEmpty()) continue;
        QVariant v;
        if (o.contains("int")) v = o.value("int").toInt();
        else if (o.contains("float")) v = o.value("float").toDouble();
        else if (o.contains("bool")) v = o.value("bool").toBool();
        // Gaps come as "top right bottom left"; the app keeps them equal.
        else if (o.contains("css")) v = o.value("css").toString().section(' ', 0, 0).toInt();
        else if (o.contains("str")) v = o.value("str").toString() == "[[EMPTY]]" ? QString() : o.value("str").toString();
        else continue;
        out.insert(name, v);
    }
    return out;
}

QString Hypr::value(const QVariant &v) {
    switch (v.typeId()) {
    case QMetaType::Bool: return v.toBool() ? "true" : "false";
    case QMetaType::Int: case QMetaType::UInt: case QMetaType::LongLong: case QMetaType::ULongLong: return QString::number(v.toLongLong());
    case QMetaType::Double: case QMetaType::Float: {
        const double d = v.toDouble();
        return d == qRound64(d) ? QString::number(qRound64(d)) : QString::number(d, 'g', 6);
    }
    default: break;
    }
    QString s = v.toString();
    s.replace('\\', "\\\\").replace('"', "\\\"").replace('\n', ' ').replace('\r', ' ');
    return '"' + s + '"';
}

QString Hypr::nested(const QString &option, const QVariant &v) {
    const QStringList path = option.split(':');
    QString out, close;
    for (const QString &part : path.mid(0, path.size() - 1)) { out += "{ " + key(part) + " = "; close += " }"; }
    return out + "{ " + key(path.last()) + " = " + value(v) + " }" + close;
}

void Hypr::eval(QObject *owner, const QString &lua, Result done) {
    Section::run(owner, "hyprctl", {"eval", lua}, [done](int code, const QString &out, const QString &err) {
        const bool ok = code == 0 && out.trimmed() == "ok";
        if (done) done(ok ? QString() : Section::reason(out, err).isEmpty() ? QStringLiteral(": hyprland didn't answer") : Section::reason(out, err));
    }, 5000);
}

void Hypr::read(QObject *owner, const QStringList &options, std::function<void(const QVariantMap &)> done) {
    QStringList asks;
    for (const QString &o : options) asks << "j/getoption " + o;
    Section::run(owner, "hyprctl", {"--batch", asks.join(" ; ")}, [done](int, const QString &out, const QString &) { done(parse(out)); }, 5000);
}

void Hypr::set(QObject *owner, const QString &option, const QVariant &v, Result done) {
    eval(owner, "hl.config(" + nested(option, v) + ")", [option, v, done](const QString &error) {
        if (error.isEmpty()) keep(option, v);
        if (done) done(error);
    });
}

QVariantMap Hypr::saved() { return store().map; }

void Hypr::keep(const QString &k, const QVariant &v) {
    Store &s = store();
    if (v.isValid()) s.map.insert(k, v);
    else s.map.remove(k);
    s.dirty = true;
    s.timer.start();
}

void Hypr::forget(const QStringList &prefixes) {
    Store &s = store();
    for (const QString &k : s.map.keys())
        for (const QString &p : prefixes)
            if (k.startsWith(p)) { s.map.remove(k); s.dirty = true; }
    if (s.dirty) s.timer.start();
}

QString Hypr::file(const QVariantMap &saved) {
    QString out = "-- Written by the settings app, which rewrites this file: change things there.\n"
                  "-- hyprland.lua loads it last, so what is set here wins.\n";
    QVariantMap tree;
    for (auto it = saved.begin(); it != saved.end(); ++it)
        if (!it.key().startsWith('@')) insert(tree, it.key().split(':'), 0, it.value());
    if (!tree.isEmpty()) {
        out += "hl.config({\n";
        table(out, tree, 1);
        out += "})\n";
    }
    const QVariantMap cursor = saved.value("@cursor").toMap();
    if (!cursor.isEmpty()) {
        const QString theme = cursor.value("theme").toString(), size = QString::number(qBound(8, cursor.value("size").toInt(), 128));
        out += "hl.env(\"XCURSOR_THEME\", " + value(theme) + ")\nhl.env(\"XCURSOR_SIZE\", \"" + size + "\")\nhl.env(\"HYPRCURSOR_SIZE\", \"" + size + "\")\n"
               "hl.on(\"hyprland.start\", function() hl.exec_cmd(" + value("hyprctl setcursor '" + QString(theme).remove('\'') + "' " + size) + ") end)\n";
    }
    // A night light that follows the clock needs hyprsunset running from login.
    if (saved.value("@night").toMap().value("scheduled").toBool())
        out += "hl.on(\"hyprland.start\", function() hl.exec_cmd(\"pgrep -x hyprsunset || uwsm-app -- hyprsunset\") end)\n";
    return out;
}

QString Hypr::hook(const QString &text) {
    if (text.isEmpty() || text.contains("hypr/settings.lua")) return {};
    return text + (text.endsWith('\n') ? "" : "\n") +
           "\n-- settings app: what is changed there is kept in hypr/settings.lua, loaded last so it wins.\n"
           "do\n"
           "  local ok, err = pcall(dofile, os.getenv(\"HOME\") .. \"/.config/hypr/settings.lua\")\n"
           "  if not ok then print(\"settings.lua: \" .. tostring(err)) end\n"
           "end\n";
}

void Hypr::flush() {
    Store &s = store();
    if (!s.dirty) return;
    s.dirty = false;
    Section::write(storePath(), QJsonDocument::fromVariant(s.map).toJson());
    Section::write(luaPath(), file(s.map).toUtf8());
    // The first change adds one line to hyprland.lua, after a copy is kept.
    const QString main = Section::read(mainPath()), hooked = hook(main);
    if (hooked.isEmpty()) return;
    const QString backup = mainPath() + ".bak.before-settings";
    if (!QFile::exists(backup)) QFile::copy(mainPath(), backup);
    Section::write(mainPath(), hooked.toUtf8());
}
