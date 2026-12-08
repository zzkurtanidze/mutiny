#include "system.h"
#include <QDir>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QStorageInfo>
#include <QSysInfo>

static QString shellPath() { return Section::home() + "/.config/omarchy/shell.json"; }
static QString stateDir() { return Section::home() + "/.local/state/omarchy"; }

// ---------------------------------------------------------------- about

QString About::cpu(const QString &info) {
    QString model;
    int threads = 0;
    for (const QString &line : info.split('\n')) {
        if (line.startsWith("processor")) ++threads;
        else if (model.isEmpty() && (line.startsWith("model name") || line.startsWith("Model"))) model = line.section(':', 1).trimmed();
    }
    model.remove("(R)").remove("(TM)").remove(" CPU");
    return model.simplified().toLower() + (threads > 1 ? QString(" × %1").arg(threads) : QString());
}

QString About::size(double bytes) {
    const double gb = bytes / (1024.0 * 1024 * 1024);
    return gb >= 1000 ? QString::number(gb / 1024, 'f', 1) + " tb" : QString::number(gb, 'f', gb >= 100 ? 0 : 1) + " gb";
}

void About::activated() {
    // Asking the servers takes a moment, so it happens once per visit.
    put("update", "checking…");
    run("omarchy-update-available", {}, [this](int code, const QString &out, const QString &) {
        put("update", code == 0 ? "update available" : code == 1 ? "up to date" : "couldn't check");
        put("updateDetail", code == 0 ? out.trimmed().section('\n', 0, 0).toLower() : QString());
    }, 45000);
}

void About::refresh() {
    run("hostnamectl", {"--json=short"}, [this](int, const QString &out, const QString &) {
        const QJsonObject o = QJsonDocument::fromJson(out.toUtf8()).object();
        QString name = o.value("StaticHostname").toString();
        if (name.isEmpty()) name = o.value("Hostname").toString(QSysInfo::machineHostName());
        put("device", name);
        put("model", (o.value("HardwareVendor").toString() + " " + o.value("HardwareModel").toString()).simplified().toLower());
        put("kind", o.value("Chassis").toString());
        put("firmware", o.value("FirmwareVersion").toString().toLower());
    });
    run("hyprctl", {"version"}, [this](int, const QString &out, const QString &) {
        put("desktop", out.section('\n', 0, 0).section(' ', 0, 1).toLower());
    }, 5000);
    run("lspci", {}, [this](int, const QString &out, const QString &) {
        QStringList cards;
        static const QRegularExpression card("(?:VGA compatible|3D|Display) controller: (.*?)(?: \\(rev .*\\))?$", QRegularExpression::MultilineOption);
        auto it = card.globalMatch(out);
        while (it.hasNext()) cards << it.next().captured(1).remove("Corporation ").toLower();
        put("graphics", cards.join(", "));
    });
    put("processor", cpu(read("/proc/cpuinfo")));
    static const QRegularExpression total("MemTotal:\\s+(\\d+) kB");
    put("memory", size(total.match(read("/proc/meminfo")).captured(1).toDouble() * 1024));
    const QStorageInfo disk(QStringLiteral("/"));
    put("disk", size(disk.bytesTotal()) + ", " + size(disk.bytesAvailable()) + " free");
    QString os = "linux", version;
    for (const QString &line : read("/etc/os-release").split('\n')) {
        if (line.startsWith("PRETTY_NAME=")) os = line.section('=', 1).remove('"').toLower();
        else if (line.startsWith("VERSION_ID=")) version = line.section('=', 1).remove('"');
    }
    put("os", (os + " " + version).trimmed());
    put("kernel", QSysInfo::kernelVersion());
    const int minutes = read("/proc/uptime").section(' ', 0, 0).toDouble() / 60;
    put("uptime", minutes >= 2880 ? QString("%1 days").arg(minutes / 1440) : minutes >= 120 ? QString("%1 hours").arg(minutes / 60) : QString("%1 minutes").arg(minutes));
}

void About::rename(const QString &name) {
    static const QRegularExpression valid("^[A-Za-z0-9]([A-Za-z0-9-]{0,62})$");
    if (!valid.match(name).hasMatch()) { emit said("a name is letters, numbers and dashes"); return; }
    act("hostnamectl", {"set-hostname", name}, "couldn't rename the computer", {}, 120000);
}

void About::update() { terminal("omarchy-update"); }

QString About::summary() const {
    QStringList lines;
    for (const QString k : {"device", "model", "processor", "memory", "graphics", "disk", "os", "kernel", "desktop"})
        if (!m_s.value(k).toString().isEmpty()) lines << k + ": " + m_s.value(k).toString();
    return lines.join('\n');
}

// ---------------------------------------------------------------- date, time, language

QVariantMap Clock::parseTime(const QString &show) {
    QVariantMap m;
    for (const QString &line : show.split('\n')) {
        const QString key = line.section('=', 0, 0), value = line.section('=', 1).trimmed();
        if (key == "Timezone") m["zone"] = value;
        else if (key == "NTP") m["automatic"] = value == "yes";
        else if (key == "NTPSynchronized") m["synced"] = value == "yes";
        else if (key == "CanNTP") m["canAutomatic"] = value == "yes";
    }
    return m;
}

// "Dansk<tab>da<tab>Danish"
QVariantList Clock::parseLanguages(const QString &out) {
    QVariantList list;
    for (const QString &line : out.split('\n', Qt::SkipEmptyParts)) {
        const QStringList f = line.split('\t');
        if (f.size() >= 2) list << QVariantMap{{"value", f[1].trimmed()}, {"label", f[0].trimmed()}, {"note", f.value(2).trimmed().toLower()}};
    }
    return list;
}

int Clock::clock24(const QByteArray &json) {
    const QJsonObject layout = QJsonDocument::fromJson(json).object().value("bar").toObject().value("layout").toObject();
    for (const auto &section : layout)
        for (const auto &w : section.toArray()) {
            const QJsonObject o = w.toObject();
            if (!o.value("id").toString().endsWith(".clock") || !o.value("format").isString()) continue;
            const QString f = o.value("format").toString();
            if (f.contains('H')) return 1;
            if (f.contains('h')) return 0;
        }
    return -1;
}

void Clock::activated() {
    run("timedatectl", {"list-timezones"}, [this](int, const QString &out, const QString &) { put("zones", out.split('\n', Qt::SkipEmptyParts)); });
    run("omarchy-language", {"list"}, [this](int, const QString &out, const QString &) { put("languages", parseLanguages(out)); });
    run("localectl", {"list-locales"}, [this](int, const QString &out, const QString &) { put("locales", out.split('\n', Qt::SkipEmptyParts)); });
}

void Clock::refresh() {
    run("timedatectl", {"show"}, [this](int code, const QString &out, const QString &err) {
        const QVariantMap m = parseTime(out);
        put("error", code == -1 ? err : QString());
        put("zone", m.value("zone"));
        put("automatic", m.value("automatic").toBool());
        put("canAutomatic", m.value("canAutomatic", true).toBool());
        put("synced", m.value("synced").toBool());
    });
    run("omarchy-language", {}, [this](int code, const QString &out, const QString &) { put("language", code == 0 ? out.trimmed() : QString()); });
    run("omarchy-language", {"locale"}, [this](int code, const QString &out, const QString &) {
        put("locale", code == 0 ? out.trimmed() : qEnvironmentVariable("LANG"));
    });
    put("hours24", clock24(read(shellPath()).toUtf8()));
}

void Clock::setZone(const QString &zone) {
    // Changing the system clock asks for the password in its own little window.
    act("timedatectl", {"set-timezone", zone}, "couldn't change the time zone", [this] { run("omarchy-shell", {"-q", "omarchy.clock", "refresh"}); }, 120000);
}

void Clock::setAutomatic(bool on) {
    put("automatic", on);
    act("timedatectl", {"set-ntp", on ? "true" : "false"}, "couldn't change it", {}, 120000);
}

void Clock::setLanguage(const QString &code) { put("language", code); act("omarchy-language", {code}, "couldn't switch the language", {}, 60000); }
void Clock::setLocale(const QString &locale) { put("locale", locale); act("omarchy-language", {"locale", locale}, "couldn't change the formats", {}, 60000); }

void Clock::set24(bool on) {
    put("hours24", on ? 1 : 0);
    const QString swap = on ? "gsub(\"h{1,2}:mm( ?[aA][pP])?\"; \"HH:mm\")" : "gsub(\"H{1,2}:mm\"; \"h:mm AP\")";
    shellEdit("(.bar.layout[]?[]? | select(((.id? // \"\") | endswith(\".clock\")) and (.format | type) == \"string\") | .format) |= " + swap);
}

// ---------------------------------------------------------------- people

void People::refresh() {
    const QString user = qEnvironmentVariable("USER");
    put("user", user);
    run("getent", {"passwd", user}, [this](int, const QString &out, const QString &) { put("name", out.section(':', 4, 4).section(',', 0, 0)); });
    run("id", {"-nG"}, [this](int, const QString &out, const QString &) {
        // simplified(): the last group otherwise carries the line's end with it.
        const QStringList groups = out.simplified().split(' ');
        put("admin", groups.contains("wheel") || groups.contains("sudo"));
    });
    run("git", {"config", "--global", "user.name"}, [this](int, const QString &out, const QString &) { put("gitName", out.trimmed()); });
    run("git", {"config", "--global", "user.email"}, [this](int, const QString &out, const QString &) { put("gitEmail", out.trimmed()); });
    run("gh", {"auth", "status"}, [this](int code, const QString &out, const QString &err) {
        static const QRegularExpression who("account (\\S+)");
        const auto m = who.match(out + err);
        put("github", code == 0 && m.hasMatch() ? m.captured(1) : QString());
        put("githubAvailable", code != -1);
    }, 10000);
    run("systemctl", {"is-active", "sshd"}, [this](int, const QString &out, const QString &) { put("remoteLogin", out.trimmed() == "active"); });
    put("localsend", has("localsend"));
    put("tailscale", has("tailscale"));
    put("sunshine", has("sunshine"));
}

void People::setName(const QString &name) {
    static const QRegularExpression unsafe("['\"\\\\:,=\\x00-\\x1f]");
    if (name.trimmed().isEmpty() || unsafe.match(name).hasMatch()) { emit said("a name can't hold quotes, commas or colons"); return; }
    terminal("chfn -f '" + name.trimmed() + "'");
}

void People::password() { terminal("passwd"); }

void People::setGit(const QString &key, const QString &value) {
    if (key != "user.name" && key != "user.email") return;
    act("git", {"config", "--global", key, value.trimmed()}, "couldn't save it");
}

void People::github() { terminal(has("omarchy-setup-git") ? "omarchy-setup-git" : "gh auth login"); }
void People::setRemoteLogin(bool on) { terminal(on ? "omarchy-setup-security-sshd" : "omarchy-remove-security-sshd"); }

void People::localsend() {
    if (has("uwsm-app")) detached("uwsm-app", {"--", "localsend"});
    else detached("localsend", {});
}

void People::install(const QString &what) {
    if (what == "tailscale") terminal("omarchy-install-service-tailscale");
    else if (what == "sunshine") terminal("omarchy-install-service-sunshine");
    else if (what == "localsend") terminal("omarchy-pkg-add localsend");
}

// ---------------------------------------------------------------- privacy

QStringList Privacy::recording(const QByteArray &json) {
    QStringList apps;
    for (const auto &v : QJsonDocument::fromJson(json).array()) {
        const QJsonObject props = v.toObject().value("properties").toObject();
        QString name = props.value("application.name").toString();
        if (name.isEmpty()) name = props.value("application.process.binary").toString();
        // Level meters and the sound server itself listen without recording.
        if (name.isEmpty() || props.value("media.name").toString().contains("Peak detect") || apps.contains(name)) continue;
        apps << name;
    }
    return apps;
}

void Privacy::refresh() {
    const QJsonObject idle = QJsonDocument::fromJson(read(shellPath()).toUtf8()).object().value("idle").toObject();
    put("lock", idle.value("lock").toInt(300));
    const QString ufw = read("/etc/ufw/ufw.conf");
    put("firewallAvailable", has("ufw"));
    if (!ufw.isEmpty()) put("firewall", ufw.contains(QRegularExpression("^ENABLED=yes", QRegularExpression::MultilineOption)));
    else run("systemctl", {"is-active", "ufw"}, [this](int, const QString &out, const QString &) { put("firewall", out.trimmed() == "active"); });
    run("pactl", {"-f", "json", "list", "source-outputs"}, [this](int, const QString &out, const QString &) { put("recording", recording(out.toUtf8())); });
    run("omarchy-shell", {"notifications", "isDnd"}, [this](int code, const QString &out, const QString &) {
        put("quietAvailable", code == 0);
        put("quiet", out.trimmed() == "on");
    }, 4000);
    run("lsblk", {"-no", "FSTYPE"}, [this](int, const QString &out, const QString &) { put("encrypted", out.contains("crypto_LUKS")); });
    put("crashReports", !QFile::exists(stateDir() + "/toggles/crash-capture-off"));
    put("clipboard", QJsonDocument::fromJson(read(stateDir() + "/clipboard-history.json").toUtf8()).array().size());
    put("recent", QFile::exists(home() + "/.local/share/recently-used.xbel"));
    int trash = 0;
    trash = QDir(home() + "/.local/share/Trash/files").entryList(QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Hidden).size();
    put("trash", trash);
}

void Privacy::lockNow() {
    if (has("omarchy-system-lock")) detached("omarchy-system-lock", {});
    else detached("loginctl", {"lock-session"});
}

void Privacy::setFirewall(bool on) {
    put("firewall", on);
    act("pkexec", on ? QStringList{"ufw", "--force", "enable"} : QStringList{"ufw", "disable"}, "the firewall stayed as it was", {}, 120000);
}

void Privacy::setCrashReports(bool on) {
    if (on == m_s.value("crashReports").toBool()) return;
    put("crashReports", on);
    act("omarchy-toggle-crash-capture", {}, "couldn't change it");
}

void Privacy::setQuiet(bool on) {
    put("quiet", on);
    act("omarchy-shell", {"notifications", "setDnd", on ? "on" : "off"}, "couldn't change it", [this] { run("omarchy-shell", {"-q", "omarchy.indicators", "refresh"}); });
}

void Privacy::testNotification() { run("notify-send", {"-a", "settings", "hello", "this is what a notification looks like"}); }

void Privacy::notifications(const QString &what) {
    if (what == "dismissAll" || what == "showHistory") act("omarchy-shell", {"notifications", what}, "couldn't do that");
}

void Privacy::clearClipboard() {
    if (!write(stateDir() + "/clipboard-history.json", "[]\n")) { emit said("couldn't clear it"); return; }
    QDir images(stateDir() + "/clipboard-images");
    for (const QString &f : images.entryList(QDir::Files)) images.remove(f);
    emit said("clipboard history is empty");
    refresh();
}

void Privacy::clearRecent() {
    QFile::remove(home() + "/.local/share/recently-used.xbel");
    emit said("the list of recent files is empty");
    refresh();
}

void Privacy::emptyTrash() { act("gio", {"trash", "--empty"}, "couldn't empty the trash", [this] { emit said("the trash is empty"); }); }

void Privacy::setup(const QString &what) {
    const QHash<QString, QString> helpers{{"fingerprint", "omarchy-setup-security-fingerprint"}, {"fingerprint-off", "omarchy-remove-security-fingerprint"},
                                          {"fido2", "omarchy-setup-security-fido2"}, {"fido2-off", "omarchy-remove-security-fido2"},
                                          {"drive", "omarchy-drive-password"}};
    if (helpers.contains(what)) terminal(helpers.value(what));
}

// ---------------------------------------------------------------- printers

QVariantList Printers::parse(const QString &all, const QString &states, const QString &devices, const QString &defaultLine) {
    const QString standard = defaultLine.contains(": ") ? defaultLine.section(": ", 1).trimmed() : QString();
    QHash<QString, QString> state, uri;
    static const QRegularExpression printer("^printer (\\S+) (is idle|now printing|disabled)", QRegularExpression::MultilineOption);
    auto it = printer.globalMatch(states);
    while (it.hasNext()) {
        const auto m = it.next();
        state.insert(m.captured(1), m.captured(2) == "is idle" ? "ready" : m.captured(2) == "now printing" ? "printing" : "paused");
    }
    static const QRegularExpression device("^device for (\\S+): (.*)$", QRegularExpression::MultilineOption);
    it = device.globalMatch(devices);
    while (it.hasNext()) { const auto m = it.next(); uri.insert(m.captured(1), m.captured(2).trimmed()); }
    QVariantList list;
    for (const QString &name : all.split('\n', Qt::SkipEmptyParts)) {
        const QString n = name.trimmed();
        // A printer found on the network works without being added first.
        list << QVariantMap{{"name", n}, {"state", state.value(n, "found on the network")}, {"added", state.contains(n)},
                            {"address", uri.value(n)}, {"standard", n == standard}};
    }
    return list;
}

void Printers::combine() { put("printers", parse(m_all, m_states, m_devices, m_default)); }

void Printers::refresh() {
    run("lpstat", {"-e"}, [this](int code, const QString &out, const QString &err) {
        put("error", code == -1 ? err : QString());
        m_all = code == 0 ? out : QString();
        combine();
    }, 8000);
    run("lpstat", {"-p"}, [this](int code, const QString &out, const QString &) { m_states = code == 0 ? out : QString(); combine(); }, 8000);
    run("lpstat", {"-v"}, [this](int code, const QString &out, const QString &) { m_devices = code == 0 ? out : QString(); combine(); }, 8000);
    run("lpstat", {"-d"}, [this](int, const QString &out, const QString &) { m_default = out.section('\n', 0, 0); combine(); }, 8000);
    run("lpstat", {"-o"}, [this](int, const QString &out, const QString &) { put("jobs", out.split('\n', Qt::SkipEmptyParts).size()); }, 8000);
}

void Printers::setDefault(const QString &name) { act("lpoptions", {"-d", name}, "couldn't make it the default"); }

void Printers::test(const QString &name) {
    act("lp", {"-d", name, "/usr/share/cups/data/testprint"}, "couldn't print the test page", [this] { emit said("sent a test page"); });
}

void Printers::remove(const QString &name) { act("lpadmin", {"-x", name}, "couldn't remove it"); }
void Printers::cancelJobs(const QString &name) { act("cancel", {"-a", name}, "couldn't cancel"); }

void Printers::add(const QString &name, const QString &address) {
    static const QRegularExpression valid("^[A-Za-z0-9_-]{1,60}$");
    if (!valid.match(name).hasMatch()) { emit said("a printer name is letters, numbers, dashes"); return; }
    const QString uri = address.contains("://") ? address.trimmed() : "ipp://" + address.trimmed() + "/ipp/print";
    act("lpadmin", {"-p", name, "-E", "-v", uri, "-m", "everywhere"}, "couldn't add the printer", {}, 60000);
}
