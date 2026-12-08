#include "theme.h"
#include <QDir>
#include <QFile>
#include <QProcess>
#include <QRegularExpression>

Theme::Theme(const QString &directory, QObject *parent) : QObject(parent), m_dir(directory) {
    if (m_dir.isEmpty()) m_dir = QDir::homePath() + "/.local/state/omarchy/current";
    m_debounce.setSingleShot(true);
    m_debounce.setInterval(150);
    connect(&m_debounce, &QTimer::timeout, this, &Theme::reload);
    auto poke = [this] { m_debounce.start(); };
    connect(&m_watcher, &QFileSystemWatcher::fileChanged, this, poke);
    connect(&m_watcher, &QFileSystemWatcher::directoryChanged, this, poke);

    // Match the windows' corners, within what suits rows and panels.
    auto *p = new QProcess(this);
    connect(p, &QProcess::finished, this, [this, p] {
        static const QRegularExpression re("int:\\s*(\\d+)");
        const auto m = re.match(p->readAll());
        if (m.hasMatch()) { radius = qMin(16, m.captured(1).toInt()); emit changed(); }
        p->deleteLater();
    });
    p->start("hyprctl", {"getoption", "decoration:rounding"});
    reload();
}

void Theme::reload() {
    const QString path = m_dir + "/theme/colors.toml";
    QFile f(path);
    if (f.open(QIODevice::ReadOnly)) {
        const QString text = f.readAll();
        auto read = [&](const char *key, QColor &into) {
            const QRegularExpression re(QString("^%1\\s*=\\s*\"(#[0-9a-fA-F]{6})\"").arg(key), QRegularExpression::MultilineOption);
            const auto m = re.match(text);
            if (m.hasMatch()) into = QColor(m.captured(1));
        };
        read("accent", accent);
        read("background", background);
        read("lighter_background", raised);
        read("selection", selection);
        read("foreground", foreground);
        read("red", red);
        // Halfway between text and background: readable, but quiet.
        dim = QColor((foreground.red() * 3 + background.red() * 2) / 5, (foreground.green() * 3 + background.green() * 2) / 5,
                     (foreground.blue() * 3 + background.blue() * 2) / 5);
    }
    // A theme switch replaces files and links, so arm the watcher again.
    for (const QString &p : {m_dir, m_dir + "/theme", path})
        if (QFile::exists(p)) m_watcher.addPath(p);
    emit changed();
}
