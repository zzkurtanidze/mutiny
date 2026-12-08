#include "desktop.h"
#include "hypr.h"
#include <QDir>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>

const QStringList Desktop::options{"general:gaps_in", "general:gaps_out", "general:border_size", "decoration:rounding",
                                   "decoration:blur:enabled", "decoration:shadow:enabled", "decoration:dim_inactive",
                                   "decoration:dim_strength", "animations:enabled", "input:follow_mouse", "cursor:zoom_factor"};

static QString omarchy() { return qEnvironmentVariable("OMARCHY_PATH", "/usr/share/omarchy"); }
static QString current() { return Section::home() + "/.local/state/omarchy/current"; }

QString Desktop::slug(const QString &name) { return name.trimmed().toLower().replace(' ', '-'); }

QVariantMap Desktop::colors(const QString &toml) {
    QVariantMap m;
    static const QRegularExpression line("^(accent|background|foreground)\\s*=\\s*\"(#[0-9a-fA-F]{6})\"", QRegularExpression::MultilineOption);
    auto it = line.globalMatch(toml);
    while (it.hasNext()) { const auto x = it.next(); m.insert(x.captured(1), x.captured(2)); }
    return m;
}

void Desktop::refresh() {
    Hypr::read(this, options, [this](const QVariantMap &o) {
        // Hyprland not answering leaves the last known values rather than zeros.
        if (o.isEmpty()) { put("error", "hyprland isn't answering"); return; }
        put("error", QString());
        m_o = o;
        put("o", m_o);
    });
    run("omarchy-theme-current", {}, [this](int, const QString &out, const QString &) { put("theme", out.trimmed()); });
    run("omarchy-font-current", {}, [this](int, const QString &out, const QString &) { put("font", out.trimmed()); });
    run("omarchy-display-text-size", {}, [this](int code, const QString &out, const QString &) {
        static const QRegularExpression px("text size:\\s*(\\d+)");
        const auto m = px.match(out);
        put("textSize", code == 0 && m.hasMatch() ? m.captured(1).toInt() : 0);
    });
    run("omarchy-hyprland-window-transparency", {}, [this](int, const QString &out, const QString &) { put("transparency", out.trimmed()); });
    run("omarchy-hyprland-workspace-layout-default", {}, [this](int, const QString &out, const QString &) { put("layout", out.trimmed()); });
    run("pgrep", {"-x", "orca"}, [this](int code, const QString &, const QString &) { put("reader", code == 0); });

    const QJsonObject shell = QJsonDocument::fromJson(read(home() + "/.config/omarchy/shell.json").toUtf8()).object();
    const QJsonObject bar = shell.value("bar").toObject(), dock = shell.value("dock").toObject();
    put("barPosition", bar.value("position").toString("top"));
    put("barBackground", bar.contains("background") ? bar.value("background").toString() : bar.value("transparent").toBool() ? "none" : "opaque");
    put("dockPosition", dock.value("position").toString("bottom"));
    put("dockAutohide", dock.value("autohide").toBool());
    put("background", QFileInfo(current() + "/background").symLinkTarget());

    const QVariantMap cursor = Hypr::saved().value("@cursor").toMap();
    put("cursor", cursor.value("theme", qEnvironmentVariable("XCURSOR_THEME", "default")).toString());
    put("cursorSize", cursor.value("size", qEnvironmentVariableIntValue("XCURSOR_SIZE") > 0 ? qEnvironmentVariableIntValue("XCURSOR_SIZE") : 24).toInt());
}

// Lists that take a moment and seldom change: read when a page opens.
void Desktop::extras() {
    run("omarchy-theme-list", {}, [this](int, const QString &out, const QString &) {
        QVariantList themes;
        for (const QString &name : out.split('\n', Qt::SkipEmptyParts)) {
            QVariantMap t{{"value", name.trimmed()}, {"label", name.trimmed().toLower()}};
            for (const QString &dir : {home() + "/.config/omarchy/themes/", omarchy() + "/themes/"}) {
                const QVariantMap c = colors(read(dir + slug(name) + "/colors.toml"));
                if (c.isEmpty()) continue;
                t.insert(c);
                break;
            }
            themes << t;
        }
        put("themes", themes);
        // The pictures that come with the theme, and the ones added for it.
        QVariantList pictures;
        const QString theme = slug(m_s.value("theme").toString());
        for (const QString &dir : {home() + "/.config/omarchy/backgrounds/" + theme, current() + "/theme/backgrounds"})
            for (const QFileInfo &f : QDir(dir).entryInfoList(QDir::Files, QDir::Name))
                pictures << QVariantMap{{"path", f.absoluteFilePath()}, {"name", f.completeBaseName().toLower()},
                                        {"still", QStringList{"jpg", "jpeg", "png", "webp", "bmp"}.contains(f.suffix().toLower())}};
        put("backgrounds", pictures);
    });
    run("omarchy-font-list", {}, [this](int, const QString &out, const QString &) { put("fonts", out.split('\n', Qt::SkipEmptyParts)); });
    QStringList cursors;
    for (const QString &dir : {home() + "/.local/share/icons", home() + "/.icons", QStringLiteral("/usr/share/icons")})
        for (const QString &name : QDir(dir).entryList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name))
            if (QFileInfo::exists(dir + "/" + name + "/cursors") && !cursors.contains(name)) cursors << name;
    put("cursors", cursors);
}

void Desktop::set(const QString &option, const QVariant &value) {
    m_o.insert(option, value);
    put("o", m_o);
    Hypr::set(this, option, value, [this](const QString &error) {
        if (!error.isEmpty()) { emit said("hyprland didn't take that" + error); refresh(); }
    });
}

void Desktop::reset() {
    Hypr::forget({"general:", "decoration:", "animations:", "input:follow_mouse", "cursor:zoom_factor"});
    Hypr::flush();
    act("hyprctl", {"reload"}, "couldn't reload hyprland");
}

void Desktop::setTheme(const QString &name) {
    put("theme", name);
    act("omarchy-theme-set", {name}, "couldn't switch the theme", [this] { extras(); }, 90000);
}

void Desktop::setBackground(const QString &path) {
    put("background", path);
    act("omarchy-theme-bg-set", {path}, "couldn't set the background");
}

void Desktop::addBackground(const QString &file) {
    const QFileInfo from(file);
    const QString dir = home() + "/.config/omarchy/backgrounds/" + slug(m_s.value("theme").toString()), to = dir + "/" + from.fileName();
    QDir().mkpath(dir);
    if (!from.isFile() || (!QFile::exists(to) && !QFile::copy(file, to))) { emit said("couldn't add that picture"); return; }
    setBackground(to);
    extras();
}

void Desktop::setFont(const QString &name) {
    put("font", name);
    act("omarchy-font-set", {name}, "couldn't switch the font", {}, 90000);
}

void Desktop::setTextSize(int px) {
    act("omarchy-display-text-size", {px > 0 ? QString::number(qBound(9, px, 20)) : QStringLiteral("reset")}, "couldn't change the text size", {}, 60000);
}

void Desktop::setTransparency(const QString &mode) {
    put("transparency", mode);
    act("omarchy-hyprland-window-transparency", {mode}, "couldn't change it");
}

void Desktop::setLayout(const QString &name) {
    put("layout", name);
    act("omarchy-hyprland-workspace-layout-default", {name}, "couldn't change the layout");
}

void Desktop::setBar(const QString &what, const QString &value) {
    put(what == "position" ? "barPosition" : "barBackground", value);
    act("omarchy-bar", {what, value}, "couldn't change the bar");
}

void Desktop::setDock(const QString &what, const QString &value) {
    if (what == "position") put("dockPosition", value);
    else put("dockAutohide", value == "on");
    act("omarchy-dock", {what, value}, "couldn't change the dock");
}

void Desktop::setCursor(const QString &theme, int size) {
    size = qBound(16, size, 96);
    put("cursor", theme);
    put("cursorSize", size);
    Hypr::keep("@cursor", QVariantMap{{"theme", theme}, {"size", size}});
    act("hyprctl", {"setcursor", theme, QString::number(size)}, "couldn't change the pointer");
    // Apps drawn with GTK ask their own settings for the pointer.
    run("gsettings", {"set", "org.gnome.desktop.interface", "cursor-theme", theme});
    run("gsettings", {"set", "org.gnome.desktop.interface", "cursor-size", QString::number(size)});
}

void Desktop::setReader(bool on) {
    put("reader", on);
    if (on) {
        if (!has("orca")) { emit said("the screen reader (orca) is not installed"); put("reader", false); return; }
        detached("orca", {});
        QTimer::singleShot(1500, this, [this] { refresh(); });
    } else {
        act("pkill", {"-x", "orca"});
    }
}
