#include "apps.h"
#include <QDir>
#include <QStandardPaths>

const QList<Apps::Kind> Apps::kinds{
    {"web", "web", {"x-scheme-handler/http", "x-scheme-handler/https", "text/html"}},
    {"mail", "mail", {"x-scheme-handler/mailto"}},
    {"files", "folders", {"inode/directory"}},
    {"photos", "photos", {"image/png", "image/jpeg", "image/webp", "image/gif"}},
    {"video", "video", {"video/mp4", "video/x-matroska", "video/webm", "video/quicktime"}},
    {"music", "music", {"audio/mpeg", "audio/flac", "audio/ogg", "audio/x-wav", "audio/mp4"}},
    {"pdf", "pdf documents", {"application/pdf"}},
    {"text", "plain text", {"text/plain"}},
    {"calendar", "calendar", {"text/calendar"}},
};

QVariantMap Apps::parseEntry(const QString &text) {
    QVariantMap m;
    bool main = false;
    for (const QString &line : text.split('\n')) {
        if (line.startsWith('[')) { main = line.trimmed() == "[Desktop Entry]"; continue; }
        if (!main) continue;
        const QString key = line.section('=', 0, 0).trimmed(), value = line.section('=', 1).trimmed();
        if (key == "Name") m["name"] = value;
        else if (key == "MimeType") m["mimes"] = value.split(';', Qt::SkipEmptyParts);
        else if (key == "NoDisplay" || key == "Hidden") m["hidden"] = m["hidden"].toBool() || value == "true";
        else if (key == "Type") m["type"] = value;
    }
    return m;
}

QHash<QString, QVariantList> Apps::scan(const QStringList &directories, QHash<QString, QString> *names) {
    QHash<QString, QVariantList> byMime;
    QStringList seen;
    for (const QString &dir : directories)
        for (const QFileInfo &f : QDir(dir).entryInfoList({"*.desktop"}, QDir::Files, QDir::Name)) {
            // A user's copy of an entry replaces the system's.
            if (seen.contains(f.fileName())) continue;
            seen << f.fileName();
            const QVariantMap e = parseEntry(read(f.absoluteFilePath()));
            if (e.value("type").toString() != "Application" || e.value("name").toString().isEmpty()) continue;
            if (names) names->insert(f.fileName(), e["name"].toString());
            for (const QString &mime : e.value("mimes").toStringList())
                byMime[mime] << QVariantMap{{"value", f.fileName()}, {"label", e["name"].toString()}};
        }
    return byMime;
}

void Apps::refresh() {
    QStringList dirs = QStandardPaths::standardLocations(QStandardPaths::ApplicationsLocation);
    for (const QString &extra : {home() + "/.local/share/flatpak/exports/share/applications", QStringLiteral("/var/lib/flatpak/exports/share/applications")})
        if (!dirs.contains(extra)) dirs << extra;
    auto names = std::make_shared<QHash<QString, QString>>();
    const QHash<QString, QVariantList> byMime = scan(dirs, names.get());

    QVariantList list;
    for (const Kind &k : kinds) list << QVariantMap{{"key", k.key}, {"label", k.label}, {"options", byMime.value(k.mimes.first())}, {"current", QString()}, {"name", QString()}};
    put("kinds", list);
    for (int i = 0; i < kinds.size(); ++i)
        run("xdg-mime", {"query", "default", kinds[i].mimes.first()}, [this, i, names](int, const QString &out, const QString &) {
            QVariantList all = m_s.value("kinds").toList();
            QVariantMap k = all.value(i).toMap();
            k["current"] = out.trimmed();
            k["name"] = names->value(out.trimmed(), out.trimmed().chopped(out.trimmed().endsWith(".desktop") ? 8 : 0));
            all[i] = k;
            put("kinds", all);
        });

    QStringList terminals, editors;
    for (const QString t : {"alacritty", "foot", "ghostty", "kitty"}) if (has(t)) terminals << t;
    const QList<QPair<QString, QString>> known{{"code", "code"}, {"cursor", "cursor"}, {"zed", "zeditor"}, {"sublime_text", "subl"},
                                               {"helix", "helix"}, {"vim", "vim"}, {"emacs", "emacs"}, {"nvim", "nvim"}};
    for (const auto &e : known) if (has(e.second)) editors << e.first;
    put("terminals", terminals);
    put("editors", editors);
    run("omarchy-default-terminal", {}, [this](int code, const QString &out, const QString &) { put("terminal", code == 0 ? out.trimmed() : QString()); });
    run("omarchy-default-editor", {}, [this](int code, const QString &out, const QString &) {
        const QString e = out.trimmed();
        put("editor", code != 0 ? QString() : e == "zeditor" ? "zed" : e == "subl" ? "sublime_text" : e);
    });
}

void Apps::setDefault(const QString &kind, const QString &id) {
    for (const Kind &k : kinds) {
        if (k.key != kind) continue;
        act("xdg-mime", QStringList{"default", id} + k.mimes, "couldn't change the default");
        // Browsers are also asked for by name, not only by link type.
        if (kind == "web") run("xdg-settings", {"set", "default-web-browser", id});
    }
}

void Apps::setTerminal(const QString &name) { put("terminal", name); act("omarchy-default-terminal", {name}, "couldn't change the terminal"); }
void Apps::setEditor(const QString &name) { put("editor", name); act("omarchy-default-editor", {name}, "couldn't change the editor"); }
void Apps::install() { terminal("omarchy-pkg-install"); }
void Apps::remove() { terminal("omarchy-pkg-remove"); }
