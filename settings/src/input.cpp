#include "input.h"
#include "hypr.h"
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>

const QStringList Input::options{"input:sensitivity", "input:accel_profile", "input:natural_scroll", "input:left_handed", "input:scroll_factor",
                                 "input:touchpad:natural_scroll", "input:touchpad:tap_to_click", "input:touchpad:clickfinger_behavior",
                                 "input:touchpad:disable_while_typing", "input:touchpad:scroll_factor", "input:touchpad:tap_and_drag",
                                 "input:touchpad:drag_3fg", "input:touchpad:middle_button_emulation", "input:repeat_rate", "input:repeat_delay",
                                 "input:numlock_by_default", "cursor:hide_on_key_press", "cursor:inactive_timeout"};

static QString layoutsPath() { return Section::home() + "/.config/omarchy/keyboard-layouts"; }

QVariantList Input::parseLayouts(const QString &list) {
    QVariantList out;
    QHash<QString, QString> names;
    QString part;
    static const QRegularExpression entry("^\\s+(\\S+)\\s+(.*)$");
    for (const QString &line : list.split('\n')) {
        if (line.startsWith('!')) { part = line.mid(1).trimmed(); continue; }
        const auto m = entry.match(line);
        if (!m.hasMatch()) continue;
        if (part == "layout") {
            names.insert(m.captured(1), m.captured(2).trimmed());
            out << QVariantMap{{"code", m.captured(1)}, {"variant", QString()}, {"label", m.captured(2).trimmed().toLower()},
                               {"value", m.captured(1)}, {"note", m.captured(1)}};
        } else if (part == "variant") {
            // "plisi  al: Albanian (Plisi)"
            const QString code = m.captured(2).section(':', 0, 0).trimmed(), label = m.captured(2).section(':', 1).trimmed();
            if (!names.contains(code)) continue;
            out << QVariantMap{{"code", code}, {"variant", m.captured(1)}, {"label", label.toLower()},
                               {"value", code + ":" + m.captured(1)}, {"note", code + " " + m.captured(1)}};
        }
    }
    return out;
}

QVariantList Input::parseBindings(const QString &out) {
    QVariantList list;
    for (const QString &line : out.split('\n', Qt::SkipEmptyParts)) {
        const QString keys = line.section(QChar(0x2192), 0, 0).simplified(), what = line.section(QChar(0x2192), 1).trimmed();
        if (!keys.isEmpty() && !what.isEmpty()) list << QVariantMap{{"keys", keys.toLower()}, {"what", what.toLower()}};
    }
    return list;
}

// The layouts picked in ~/.config/omarchy/keyboard-layouts, in order.
QVariantList Input::chosen(const QString &file, const QVariantList &known) {
    QString layouts, variants;
    static const QRegularExpression line("^\\s*(XKBLAYOUT|XKBVARIANT)\\s*=\\s*\"?([^\"\\n]*)\"?\\s*$", QRegularExpression::MultilineOption);
    auto it = line.globalMatch(file);
    while (it.hasNext()) {
        const auto m = it.next();
        (m.captured(1) == "XKBLAYOUT" ? layouts : variants) = m.captured(2).trimmed();
    }
    QVariantList out;
    const QStringList codes = layouts.split(',', Qt::SkipEmptyParts), vars = variants.split(',');
    for (int i = 0; i < codes.size(); ++i) {
        const QString code = codes[i].trimmed(), variant = vars.value(i).trimmed();
        QString label = variant.isEmpty() ? code : code + " " + variant;
        for (const QVariant &k : known)
            if (k.toMap()["code"] == code && k.toMap()["variant"] == variant) label = k.toMap()["label"].toString();
        out << QVariantMap{{"code", code}, {"variant", variant}, {"label", label}};
    }
    return out;
}

QString Input::layoutsFile(const QVariantList &layouts) {
    QStringList codes, variants;
    for (const QVariant &l : layouts) { codes << l.toMap()["code"].toString(); variants << l.toMap()["variant"].toString(); }
    return "XKBLAYOUT=" + codes.join(',') + "\nXKBVARIANT=" + variants.join(',') + "\n";
}

void Input::activated() {
    if (m_known.isEmpty()) {
        m_known = parseLayouts(read("/usr/share/X11/xkb/rules/evdev.lst"));
        put("allLayouts", m_known);
        refresh();
    }
    run("omarchy-menu-keybindings", {"--print"}, [this](int, const QString &out, const QString &) { put("bindings", parseBindings(out)); });
}

void Input::refresh() {
    Hypr::read(this, options, [this](const QVariantMap &o) {
        if (o.isEmpty()) { put("error", "hyprland isn't answering"); return; }
        put("error", QString());
        m_o = o;
        put("o", m_o);
    });
    run("hyprctl", {"devices", "-j"}, [this](int, const QString &out, const QString &) {
        const QJsonObject d = QJsonDocument::fromJson(out.toUtf8()).object();
        bool touchpad = false;
        for (const auto &m : d.value("mice").toArray()) touchpad = touchpad || m.toObject().value("name").toString().contains("touchpad");
        put("touchpad", touchpad);
        // With no file of our own, the layouts are whatever the keyboard has now.
        if (!QFile::exists(layoutsPath())) {
            const QJsonObject k = d.value("keyboards").toArray().first().toObject();
            put("layouts", chosen("XKBLAYOUT=" + k.value("layout").toString() + "\nXKBVARIANT=" + k.value("variant").toString(), m_known));
        }
    }, 5000);
    if (QFile::exists(layoutsPath())) put("layouts", chosen(read(layoutsPath()), m_known));
    put("touchpadOn", !QFile::exists(home() + "/.local/state/omarchy/toggles/hypr/touchpad-disabled-name"));
    run("brightnessctl", {"-l", "-m"}, [this](int, const QString &out, const QString &) { put("keyboardLight", out.contains("kbd_backlight")); }, 5000);
}

void Input::set(const QString &option, const QVariant &value) {
    m_o.insert(option, value);
    put("o", m_o);
    Hypr::set(this, option, value, [this](const QString &error) {
        if (!error.isEmpty()) { emit said("hyprland didn't take that" + error); refresh(); }
    });
}

void Input::reset() {
    Hypr::forget({"input:", "cursor:hide_on_key_press", "cursor:inactive_timeout"});
    Hypr::flush();
    act("hyprctl", {"reload"}, "couldn't reload hyprland");
}

void Input::setTouchpad(bool on) {
    put("touchpadOn", on);
    act("omarchy-toggle-touchpad", {on ? "on" : "off"}, "couldn't switch the touchpad");
}

void Input::applyLayouts(const QVariantList &layouts) {
    if (layouts.isEmpty()) return;
    if (!write(layoutsPath(), layoutsFile(layouts).toUtf8())) { emit said("couldn't save the layouts"); return; }
    put("layouts", layouts);
    QStringList codes, variants;
    for (const QVariant &l : layouts) { codes << l.toMap()["code"].toString(); variants << l.toMap()["variant"].toString(); }
    Hypr::eval(this, "hl.config({ input = { kb_layout = " + Hypr::value(codes.join(',')) + ", kb_variant = " + Hypr::value(variants.join(',')) + " } })",
               [this](const QString &error) {
                   if (!error.isEmpty()) emit said("saved, but hyprland didn't switch yet" + error);
                   refresh();
               });
}

void Input::addLayout(const QString &code, const QString &variant) {
    QVariantList layouts = m_s.value("layouts").toList();
    for (const QVariant &l : layouts)
        if (l.toMap()["code"] == code && l.toMap()["variant"] == variant) { emit said("that layout is already there"); return; }
    if (layouts.size() >= 4) { emit said("four layouts is the most a keyboard can hold"); return; }
    layouts << chosen("XKBLAYOUT=" + code + "\nXKBVARIANT=" + variant, m_known).value(0);
    applyLayouts(layouts);
}

void Input::removeLayout(int index) {
    QVariantList layouts = m_s.value("layouts").toList();
    if (index < 0 || index >= layouts.size()) return;
    if (layouts.size() == 1) { emit said("the keyboard needs at least one layout"); return; }
    layouts.removeAt(index);
    applyLayouts(layouts);
}

void Input::firstLayout(int index) {
    QVariantList layouts = m_s.value("layouts").toList();
    if (index <= 0 || index >= layouts.size()) return;
    layouts.move(index, 0);
    applyLayouts(layouts);
}

void Input::editBindings() {
    const QString file = home() + "/.config/hypr/bindings.lua";
    if (has("omarchy-launch-editor")) detached("omarchy-launch-editor", {file});
    else detached("xdg-open", {file});
}

void Input::inputMethods() { terminal("omarchy-setup-input"); }
