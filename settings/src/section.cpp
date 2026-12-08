#include "section.h"
#include <QDir>
#include <QFile>
#include <QJsonDocument>
#include <QProcess>
#include <QSaveFile>
#include <QStandardPaths>

Section::Section(int everyMs, QObject *parent) : QObject(parent) {
    m_poll.setInterval(everyMs);
    connect(&m_poll, &QTimer::timeout, this, [this] { refresh(); });
    // Several values usually change together; the pages hear about it once.
    m_emit.setSingleShot(true);
    m_emit.setInterval(0);
    connect(&m_emit, &QTimer::timeout, this, &Section::changed);
}

void Section::setActive(bool on) {
    if (on == m_active) return;
    m_active = on;
    if (on) {
        refresh();
        if (m_poll.interval() > 0) m_poll.start();
        activated();
    } else {
        m_poll.stop();
        deactivated();
    }
    emit activeChanged();
}

void Section::put(const QString &key, const QVariant &value) {
    const auto it = m_s.constFind(key);
    if (it != m_s.constEnd() && *it == value) return;
    m_s.insert(key, value);
    m_emit.start();
}

void Section::run(QObject *owner, const QString &program, const QStringList &args, Done done, int timeoutMs, const QByteArray &input) {
    auto *p = new QProcess(owner);
    // Tools are read by their English output, whatever language the desktop is in.
    auto env = QProcessEnvironment::systemEnvironment();
    env.insert("LC_ALL", "C.UTF-8");
    p->setProcessEnvironment(env);
    QObject::connect(p, &QProcess::finished, owner, [p, done](int code, QProcess::ExitStatus status) {
        const QString out = QString::fromUtf8(p->readAllStandardOutput()), err = QString::fromUtf8(p->readAllStandardError());
        const bool late = p->property("late").toBool();
        p->deleteLater();
        if (done) done(status == QProcess::NormalExit && !late ? code : -1, out, late ? QStringLiteral("it took too long") : err);
    });
    QObject::connect(p, &QProcess::errorOccurred, owner, [p, done, program](QProcess::ProcessError e) {
        if (e != QProcess::FailedToStart) return;
        p->deleteLater();
        if (done) done(-1, {}, program + " is not installed");
    });
    if (timeoutMs > 0) QTimer::singleShot(timeoutMs, p, [p] { p->setProperty("late", true); p->kill(); });
    p->start(program, args);
    if (!input.isEmpty()) p->write(input);
    p->closeWriteChannel();
}

void Section::detached(const QString &program, const QStringList &args) { QProcess::startDetached(program, args); }

void Section::act(const QString &program, const QStringList &args, const QString &failed, std::function<void()> then, int timeoutMs) {
    run(program, args, [this, failed, then](int code, const QString &out, const QString &err) {
        if (code != 0 && !failed.isEmpty()) emit said(failed + reason(out, err));
        if (then) then();
        refresh();
    }, timeoutMs);
}

// The first thing a tool said about why, short enough for one line.
QString Section::reason(const QString &out, const QString &err) {
    for (const QString &text : {err, out})
        for (const QString &line : text.split('\n')) {
            QString t = line.trimmed();
            if (t.startsWith("Error: ")) t = t.mid(7);
            if (!t.isEmpty()) return ": " + t.left(110).toLower();
        }
    return {};
}

void Section::terminal(const QString &command) {
    if (has("omarchy-launch-floating-terminal-with-presentation"))
        detached("omarchy-launch-floating-terminal-with-presentation", {command});
    else if (has("xdg-terminal-exec"))
        detached("xdg-terminal-exec", {"-e", "bash", "-c", command});
    else
        emit said("no terminal to run this in: " + command);
}

QString Section::read(const QString &path) {
    QFile f(path);
    return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()) : QString();
}

// Written beside the file and moved into place, so it is never half there.
bool Section::write(const QString &path, const QByteArray &data) {
    QDir().mkpath(QFileInfo(path).absolutePath());
    QSaveFile f(path);
    return f.open(QIODevice::WriteOnly) && f.write(data) == data.size() && f.commit();
}

QString Section::home() { return QDir::homePath(); }

bool Section::has(const QString &program) { return !QStandardPaths::findExecutable(program).isEmpty(); }

QStringList Section::fields(const QString &line) {
    QStringList out;
    QString cur;
    for (int i = 0; i < line.size(); ++i) {
        const QChar c = line[i];
        if (c == '\\' && i + 1 < line.size()) cur += line[++i];
        else if (c == ':') { out << cur; cur.clear(); }
        else cur += c;
    }
    return out << cur;
}

QString Section::json(const QVariant &value) {
    const QByteArray list = QJsonDocument::fromVariant(QVariantList{value}).toJson(QJsonDocument::Compact);
    return QString::fromUtf8(list.mid(1, list.size() - 2));
}

void Section::shellEdit(const QString &filter, std::function<void()> then) {
    const QString path = home() + "/.config/omarchy/shell.json";
    // jq keeps the order and the look of everything it does not touch.
    run("jq", {filter, path}, [this, path, then](int code, const QString &out, const QString &err) {
        if (code != 0 || out.trimmed().isEmpty()) emit said("couldn't change shell.json" + reason({}, err));
        else if (!write(path, out.toUtf8())) emit said("couldn't save shell.json");
        if (then) then();
        refresh();
    });
}
