#include "files.h"
#include "render.h"
#include "theme.h"
#include <QClipboard>
#include <QCollator>
#include <QCryptographicHash>
#include <QDateTime>
#include <QDir>
#include <QGuiApplication>
#include <QImageReader>
#include <QLocale>
#include <QMimeData>
#include <QMimeDatabase>
#include <QStandardPaths>
#include <QStorageInfo>
#include <QImage>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QSaveFile>
#include <algorithm>
#include <cmath>

static bool exists(const QString &p) { const QFileInfo f(p); return f.exists() || f.isSymLink(); }

static bool goodName(const QString &n) { return !n.isEmpty() && n != "." && n != ".." && !n.contains('/') && n.toUtf8().size() < 256; }

static QString sizeText(qint64 n) { return n < 1024 ? QString("%1 b").arg(n) : QLocale::c().formattedDataSize(n, 1, QLocale::DataSizeTraditionalFormat).toLower(); }

static QString dateText(const QDateTime &t) {
    const QDate now = QDate::currentDate();
    const qint64 days = t.date().daysTo(now);
    return (days == 0 ? t.toString("HH:mm") : days == 1 ? QString("yesterday") : QLocale(QLocale::English).toString(t, t.date().year() == now.year() ? "d MMM" : "d MMM yyyy")).toLower();
}

static QString kindOf(const QFileInfo &f) {
    if (f.isDir()) return "folder";
    static const QStringList office{"doc", "docx", "odt", "rtf", "xls", "xlsx", "ods", "ppt", "pptx", "odp"};
    const QString end = f.suffix().toLower();
    if (office.contains(end)) return "office";
    if (end == "html" || end == "htm") return "html";
    static const QMimeDatabase db;
    const QString m = db.mimeTypeForFile(f, QMimeDatabase::MatchExtension).name();
    for (const char *k : {"image", "video", "audio"})
        if (m.startsWith(QLatin1String(k) + '/')) return k;
    if (m == "application/pdf") return "pdf";
    static const QStringList packed{"zip", "gz", "xz", "zst", "bz2", "7z", "rar", "tar", "tgz", "deb", "iso"};
    if (packed.contains(f.suffix().toLower())) return "archive";
    if (db.mimeTypeForName(m).inherits("text/plain")) return "text";
    return "other";
}

Files::Files(QObject *parent) : QAbstractListModel(parent) {
    m_settle.setSingleShot(true);
    m_settle.setInterval(200);
    connect(&m_settle, &QTimer::timeout, this, [this] { if (m_found.isEmpty()) load(currentPath()); });
    connect(&m_watcher, &QFileSystemWatcher::directoryChanged, this, [this] { m_settle.start(); });
    // Plugged-in drives show up by themselves.
    auto drives = [this] { for (const QString &p : {QString("/run/media"), "/run/media/" + qEnvironmentVariable("USER")}) if (QFileInfo(p).isDir()) m_drives.addPath(p); };
    drives();
    connect(&m_drives, &QFileSystemWatcher::directoryChanged, this, [this, drives] { drives(); QTimer::singleShot(700, this, &Files::changed); });
    m_meter.setInterval(250);
    connect(&m_meter, &QTimer::timeout, this, [this] {
        // What the copying program has written so far, as the kernel counts it.
        if (!m_work || m_total <= 0) return;
        QFile io(QString("/proc/%1/io").arg(m_work->processId()));
        if (!io.open(QIODevice::ReadOnly)) return;
        const QByteArray key = m_work->program() == "bsdtar" ? "rchar: " : "wchar: ", all = io.readAll();
        const qint64 n = all.mid(all.indexOf(key) + key.size()).split('\n')[0].toLongLong();
        m_progress = qBound(0.0, double(n) / m_total, 1.0);
        emit progressed();
    });
    QFile v(QDir::homePath() + "/.local/state/files/visits.json");
    if (v.open(QIODevice::ReadOnly)) {
        const QJsonObject o = QJsonDocument::fromJson(v.readAll()).object();
        for (auto i = o.begin(); i != o.end(); ++i) m_visits[i.key()] = {i.value()[0].toInt(), i.value()[1].toInteger()};
    }
}

Files::~Files() {
    // The window only goes when nothing is being copied, so this is just for a search.
    for (QProcess *p : findChildren<QProcess *>()) { p->disconnect(); p->kill(); p->waitForFinished(500); }
}

QHash<int, QByteArray> Files::roleNames() const {
    return {{Name, "name"}, {Path, "filePath"}, {Dir, "dir"}, {Size, "size"}, {Date, "date"}, {Kind, "kind"}, {Marked, "marked"}, {Cut, "cut"}};
}

QVariant Files::data(const QModelIndex &i, int role) const {
    if (!i.isValid() || i.row() >= m_rows.size()) return {};
    const Row &r = m_rows[i.row()];
    switch (role) {
    case Name: return r.name;
    case Path: return r.path;
    case Dir: return r.dir;
    case Size: return r.dir ? QString() : sizeText(r.size);
    case Date: return dateText(QDateTime::fromSecsSinceEpoch(r.time));
    case Kind: return r.kind;
    case Marked: return m_marks.contains(r.path);
    case Cut: return m_cut.contains(r.path);
    }
    return {};
}

QString Files::title() const {
    const QString home = QDir::homePath();
    return m_path == home ? "~" : m_path.startsWith(home + '/') ? "~" + m_path.mid(home.size()) : m_path;
}

QVariantList Files::places() const {
    QVariantList out;
    auto add = [&](const QString &name, const QString &path, const QString &icon) {
        if (QFileInfo(path).isDir()) out << QVariantMap{{"name", name}, {"path", path}, {"icon", icon}};
    };
    const QString home = QDir::homePath();
    add("home", home, "󰋜");
    const QList<std::tuple<const char *, QStandardPaths::StandardLocation, const char *>> known{
        {"downloads", QStandardPaths::DownloadLocation, "󰇚"}, {"documents", QStandardPaths::DocumentsLocation, "󰈙"},
        {"pictures", QStandardPaths::PicturesLocation, "󰋩"}, {"videos", QStandardPaths::MoviesLocation, "󰕧"}};
    for (const auto &[name, where, icon] : known) {
        const QString p = QStandardPaths::writableLocation(where);
        if (p != home) add(name, p, icon);
    }
    add("work", home + "/Work", "󰅩");
    add("trash", home + "/.local/share/Trash/files", "󰩺");
    for (const QStorageInfo &s : QStorageInfo::mountedVolumes())
        if (s.rootPath().startsWith("/run/media/") || s.rootPath().startsWith("/mnt/"))
            add(s.displayName().section('/', -1), s.rootPath(), "󰕓");
    return out;
}

void Files::setCurrent(int row) {
    row = qBound(0, row, qMax(0, int(m_rows.size()) - 1));
    if (row == m_current) return;
    m_current = row;
    emit currentChanged();
}

void Files::setFilter(const QString &f) {
    if (f == m_filter) return;
    m_filter = f;
    if (m_found.isEmpty()) load(currentPath());
}

Files::Row Files::rowFor(const QFileInfo &f, const QString &name) const {
    return {name, f.absoluteFilePath(), kindOf(f), {}, f.isDir(), f.size(), f.lastModified().toSecsSinceEpoch()};
}

QList<Files::Row> Files::read(const QString &path, const QString &filter) const {
    QDir::Filters what = QDir::AllEntries | QDir::System | QDir::NoDotAndDotDot;
    if (m_hidden) what |= QDir::Hidden;
    QList<Row> rows;
    for (const QFileInfo &f : QDir(path).entryInfoList(what, QDir::NoSort))
        if ((filter.isEmpty() || f.fileName().contains(filter, Qt::CaseInsensitive)) && fits(f)) rows << rowFor(f, f.fileName());
    QCollator names(QLocale::English);
    names.setNumericMode(true);
    names.setCaseSensitivity(Qt::CaseInsensitive);
    std::sort(rows.begin(), rows.end(), [&](const Row &a, const Row &b) {
        if (a.dir != b.dir) return a.dir;
        if (m_sort == "newest" && a.time != b.time) return a.time > b.time;
        if (m_sort == "biggest" && a.size != b.size && !a.dir) return a.size > b.size;
        const int c = names.compare(a.name, b.name);
        return c ? c < 0 : a.name < b.name;
    });
    return rows;
}

void Files::load(const QString &select) { show(read(m_path, m_filter), select); }

QVariantList Files::inside(const QString &path) const {
    QVariantList out;
    for (const Row &r : read(path, {}).mid(0, 400)) out << QVariantMap{{"name", r.name}, {"path", r.path}, {"kind", r.kind}, {"dir", r.dir}};
    return out;
}

QVariantList Files::beside() const {
    if (m_path != QDir::homePath() && m_path != "/") return inside(QFileInfo(m_path).absolutePath());
    QVariantList out;
    for (const QVariant &p : places()) { QVariantMap m = p.toMap(); m["kind"] = "place"; m["dir"] = true; out << m; }
    return out;
}

void Files::show(QList<Row> rows, const QString &select) {
    beginResetModel();
    m_rows = std::move(rows);
    QSet<QString> here;
    for (const Row &r : std::as_const(m_rows)) here << r.path;
    m_marks.intersect(here); // a mark nobody can see must never be acted on
    int at = -1;
    if (!select.isEmpty())
        for (int i = 0; i < m_rows.size() && at < 0; ++i)
            if (m_rows[i].path == select) at = i;
    m_current = at >= 0 ? at : qBound(0, m_current, qMax(0, int(m_rows.size()) - 1));
    endResetModel();
    emit changed();
    emit currentChanged();
}

bool Files::go(const QString &path, const QString &select) {
    const QFileInfo f(path);
    if (!f.isDir()) { say("that folder is gone"); return false; }
    if (!f.isReadable() || !f.isExecutable()) { say("you are not allowed in there"); return false; }
    const QString to = QDir::cleanPath(f.absoluteFilePath());
    if (!m_path.isEmpty() && to != m_path) m_history << m_path;
    if (m_search) { m_search->disconnect(); m_search->kill(); m_search->deleteLater(); m_search = nullptr; }
    if (!m_watcher.directories().isEmpty()) m_watcher.removePaths(m_watcher.directories());
    m_path = to;
    m_watcher.addPath(to);
    m_filter.clear();
    m_found.clear();
    m_marks.clear();
    m_current = 0;
    visit(to);
    load(select);
    return true;
}

void Files::up() {
    if (!m_found.isEmpty()) { go(m_path); return; }
    QString parent = QFileInfo(m_path).absolutePath(), from = m_path;
    while (!QFileInfo(parent).isDir() && parent != "/") parent = QFileInfo(parent).absolutePath();
    if (from != "/") go(parent, from);
}

void Files::back() {
    while (!m_history.isEmpty()) {
        const QString to = m_history.takeLast(), from = m_path;
        if (!QFileInfo(to).isDir()) continue;
        if (go(to, from)) m_history.removeLast(); // go() noted where we came from
        return;
    }
}

void Files::open() {
    if (m_rows.isEmpty()) return;
    const Row r = m_rows[m_current];
    if (r.dir) go(r.path);
    else if (!QProcess::startDetached("xdg-open", {r.path}, m_path)) say("could not open it");
}

void Files::mark() {
    if (m_rows.isEmpty()) return;
    const QString p = currentPath();
    if (!m_marks.remove(p)) m_marks << p;
    emit dataChanged(index(m_current), index(m_current));
    emit changed();
    setCurrent(m_current + 1);
}

void Files::markAll() {
    if (m_rows.isEmpty()) return;
    const bool all = m_marks.size() == m_rows.size();
    m_marks.clear();
    if (!all) for (const Row &r : std::as_const(m_rows)) m_marks << r.path;
    emit dataChanged(index(0), index(m_rows.size() - 1));
    emit changed();
}

void Files::clearMarks() { if (m_marks.size()) { m_marks.clear(); emit dataChanged(index(0), index(m_rows.size() - 1)); emit changed(); } }

// The marked ones in the order shown, or the one under the cursor.
QStringList Files::targets() const {
    QStringList out;
    for (const Row &r : m_rows) if (m_marks.contains(r.path)) out << r.path;
    if (out.isEmpty() && !m_rows.isEmpty()) out << currentPath();
    return out;
}

static QString things(int n) { return n == 1 ? "1 thing" : QString("%1 things").arg(n); }

void Files::copy(bool cut) {
    const QStringList t = targets();
    if (t.isEmpty()) return;
    QList<QUrl> urls;
    for (const QString &p : t) urls << QUrl::fromLocalFile(p);
    auto *m = new QMimeData;
    m->setUrls(urls);
    QByteArray gnome = cut ? "cut" : "copy"; // the way nautilus and others say it
    for (const QUrl &u : std::as_const(urls)) gnome += '\n' + u.toEncoded();
    m->setData("x-special/gnome-copied-files", gnome);
    QGuiApplication::clipboard()->setMimeData(m);
    m_cut = cut ? QSet<QString>(t.begin(), t.end()) : QSet<QString>();
    clearMarks();
    if (m_rows.size()) emit dataChanged(index(0), index(m_rows.size() - 1));
    say(things(t.size()) + (cut ? " cut" : " copied") + ". p puts it somewhere");
}

void Files::paste() {
    const QMimeData *m = QGuiApplication::clipboard()->mimeData();
    if (!m) return;
    QList<QUrl> urls = m->urls();
    bool cut = false;
    if (m->hasFormat("x-special/gnome-copied-files")) {
        QList<QByteArray> lines = m->data("x-special/gnome-copied-files").split('\n');
        cut = lines.takeFirst().trimmed() == "cut";
        urls.clear();
        for (const QByteArray &l : std::as_const(lines)) if (!l.trimmed().isEmpty()) urls << QUrl::fromEncoded(l.trimmed());
    }
    QStringList from;
    for (const QUrl &u : std::as_const(urls)) if (u.isLocalFile()) from << QDir::cleanPath(u.toLocalFile());
    if (from.isEmpty()) { say("no files on the clipboard"); return; }
    transfer(from, cut);
    if (cut) { m_cut.clear(); QGuiApplication::clipboard()->clear(); }
}

void Files::drop(const QList<QUrl> &urls) {
    QStringList from;
    for (const QUrl &u : urls)
        if (u.isLocalFile() && QFileInfo(u.toLocalFile()).absolutePath() != m_path) from << QDir::cleanPath(u.toLocalFile());
    if (!from.isEmpty()) transfer(from, false);
}

QString Files::freeName(const QString &folder, const QString &name) const {
    const QString base = (folder == "/" ? "" : folder) + '/';
    auto taken = [&](const QString &p) { return exists(p) || m_reserved.contains(p); };
    if (!taken(base + name)) return base + name;
    const int dot = QFileInfo(base + name).isDir() ? -1 : name.lastIndexOf('.');
    const QString stem = dot > 0 ? name.left(dot) : name, end = dot > 0 ? name.mid(dot) : QString();
    for (int i = 2;; ++i) {
        const QString p = QString("%1%2 %3%4").arg(base, stem, QString::number(i), end);
        if (!taken(p)) return p;
    }
}

void Files::transfer(const QStringList &from, bool cut) {
    if (!m_found.isEmpty()) { say("leave the search first"); return; }
    if (!QFileInfo(m_path).isWritable()) { say("you are not allowed to change this folder"); return; }
    const int group = ++m_group;
    const QString here = QFileInfo(m_path).canonicalFilePath() + '/';
    for (const QString &f : from) {
        const QFileInfo i(f);
        if (!exists(f)) { say(i.fileName() + " is gone"); continue; }
        if (i.isDir() && !i.isSymLink() && here.startsWith(i.canonicalFilePath() + '/')) { say("a folder cannot go inside itself"); continue; }
        if (cut && i.absolutePath() == m_path) continue; // already here
        const QString to = freeName(m_path, i.fileName());
        m_reserved << to;
        m_jobs.enqueue({cut ? "move" : "copy", f, to, group});
    }
    start();
}

void Files::start() { if (!m_work) { m_failed = m_done = 0; next(); } }

// How much there is to do, for the progress line.
void Files::measure(const Job &j) {
    m_total = 0;
    m_progress = -1;
    if (j.what == "empty") return;
    if (j.what == "unzip") { m_total = QFileInfo(j.from).size(); return; }
    auto *du = new QProcess(this);
    du->setStandardErrorFile(QProcess::nullDevice());
    connect(du, &QProcess::finished, this, [=, this] { if (m_work && m_group == j.group) for (const QByteArray &l : du->readAllStandardOutput().split('\n')) m_total += l.split('\t')[0].toLongLong(); du->deleteLater(); });
    connect(du, &QProcess::errorOccurred, du, [du](QProcess::ProcessError e) { if (e == QProcess::FailedToStart) du->deleteLater(); });
    du->start("du", QStringList{"-sb", "--"} + j.from.split('\n'));
}

void Files::next() {
    if (m_jobs.isEmpty()) {
        m_busy.clear();
        m_meter.stop();
        m_progress = -1;
        emit progressed();
        if (m_failed) say(m_failed == 1 ? "that did not work" : things(m_failed) + " did not work");
        else if (m_done) say(m_undo.isEmpty() ? "done" : things(m_done) + " done. u undoes it");
        emit changed();
        return;
    }
    const Job j = m_jobs.dequeue();
    static const QHash<QString, QString> verbs{{"move", "moving "}, {"copy", "copying "}, {"zip", "zipping "}, {"unzip", "unpacking "}, {"empty", "emptying the trash"}};
    m_busy = verbs[j.what] + (j.what == "empty" ? QString() : QFileInfo(j.what == "zip" ? j.to : j.from).fileName()) + (m_jobs.size() ? QString(", %1 more").arg(m_jobs.size()) : QString());
    m_work = new QProcess(this);
    measure(j);
    m_meter.start();
    emit changed();
    auto ended = [this, j](bool ok) {
        if (!m_work) return;
        m_work->deleteLater();
        m_work = nullptr;
        m_reserved.remove(j.to);
        // Half a zip is no use, and this name was free before we started.
        if (!ok && j.what == "zip") QFile::remove(j.to);
        if (!ok && j.what == "unzip") QDir(j.to).removeRecursively();
        if (ok) { ++m_done; if (j.what != "empty") remember({j.what == "move" ? "move" : "copy", j.from, j.to}, j.group); } else ++m_failed;
        if (j.what == "empty") m_undo.clear(); // what it would bring back is gone
        if ((j.what == "empty" || QFileInfo(j.to).absolutePath() == m_path) && m_found.isEmpty()) load(ok && m_jobs.isEmpty() ? j.to : currentPath());
        next();
    };
    connect(m_work, &QProcess::finished, this, [ended](int code, QProcess::ExitStatus s) { ended(code == 0 && s == QProcess::NormalExit); });
    connect(m_work, &QProcess::errorOccurred, this, [ended](QProcess::ProcessError e) { if (e == QProcess::FailedToStart) ended(false); });
    m_work->setStandardInputFile(QProcess::nullDevice());
    m_work->setStandardOutputFile(QProcess::nullDevice());
    m_work->setStandardErrorFile(QProcess::nullDevice());
    // -T and a fresh name: never into or over something that is already there.
    if (j.what == "move") m_work->start("mv", {"-n", "-T", "--", j.from, j.to});
    else if (j.what == "copy") m_work->start("cp", {"-a", "-n", "--reflink=auto", "-T", "--", j.from, j.to});
    else if (j.what == "zip") {
        QStringList a{"--format", "zip", "-cf", j.to, "-C", QFileInfo(j.from.split('\n')[0]).absolutePath()};
        for (const QString &f : j.from.split('\n')) a << "./" + QFileInfo(f).fileName(); // ./ as bsdtar reads @name and -name its own way
        m_work->start("bsdtar", a);
    } else if (j.what == "unzip") {
        if (!QDir().mkdir(j.to)) { ended(false); return; }
        m_work->start("bsdtar", {"-xf", j.from, "-C", j.to});
    } else m_work->start("find", {j.from + "/files", j.from + "/info", "-mindepth", "1", "-delete"}); // does not follow links
}

void Files::zip() {
    const QStringList t = targets();
    if (t.isEmpty() || !m_found.isEmpty()) { say("leave the search first"); return; }
    const QString first = QFileInfo(t[0]).fileName();
    for (const QString &p : t) if (p.contains('\n')) { say("one of these has a line break in its name"); return; }
    const QString to = freeName(m_path, (t.size() > 1 ? QFileInfo(m_path).fileName() : QFileInfo(t[0]).isDir() ? first : QFileInfo(t[0]).completeBaseName()) + ".zip");
    m_reserved << to;
    m_jobs.enqueue({"zip", t.join('\n'), to, ++m_group});
    clearMarks();
    start();
}

void Files::unzip() {
    if (!m_found.isEmpty()) { say("leave the search first"); return; }
    const int group = ++m_group;
    int n = 0;
    for (const QString &p : targets()) {
        if (kindOf(QFileInfo(p)) != "archive") continue;
        QString name = QFileInfo(p).completeBaseName();
        if (name.endsWith(".tar")) name.chop(4);
        const QString to = freeName(m_path, name);
        m_reserved << to;
        m_jobs.enqueue({"unzip", p, to, group});
        ++n;
    }
    if (!n) { say("this is not a zip"); return; }
    clearMarks();
    start();
}

static QString trashDir() { return QDir::homePath() + "/.local/share/Trash"; }
bool Files::inTrash() const { return m_path == trashDir() + "/files"; }

void Files::putBack() {
    if (!inTrash()) { say("this is for things in the trash"); return; }
    const int group = ++m_group;
    int good = 0, bad = 0;
    for (const QString &p : targets()) {
        const QString note = trashDir() + "/info/" + QFileInfo(p).fileName() + ".trashinfo";
        QFile f(note);
        QString to;
        if (f.open(QIODevice::ReadOnly))
            for (const QByteArray &l : f.readAll().split('\n'))
                if (l.startsWith("Path=")) to = QFile::decodeName(QByteArray::fromPercentEncoding(l.mid(5).trimmed()));
        const QFileInfo i(to);
        if (!to.startsWith('/') || !QDir().mkpath(i.absolutePath())) { ++bad; continue; }
        const QString free = freeName(i.absolutePath(), i.fileName());
        if (QProcess::execute("mv", {"-n", "-T", "--", p, free}) || exists(p)) { ++bad; continue; }
        QFile::remove(note);
        remember({"copy", p, free}, group); // undoing puts it in the trash again
        ++good;
    }
    m_marks.clear();
    load();
    say(bad ? things(bad) + " could not be put back" : things(good) + " put back");
}

void Files::emptyTrash() {
    if (!inTrash()) return;
    m_jobs.enqueue({"empty", trashDir(), m_path, ++m_group});
    start();
}

void Files::eject() {
    const QStorageInfo s(m_path.startsWith("/run/media/") ? m_path : currentPath());
    if (!s.isValid() || !s.rootPath().startsWith("/run/media/")) { say("this is not on a drive"); return; }
    if (m_work) { say("wait until it is done"); return; }
    const QString device = s.device(), name = QFileInfo(s.rootPath()).fileName();
    go(QDir::homePath());
    say("ejecting " + name);
    auto *p = new QProcess(this);
    p->setStandardInputFile(QProcess::nullDevice());
    connect(p, &QProcess::finished, this, [=, this](int code) {
        p->deleteLater();
        if (code) { say(name + " is still in use"); return; }
        QProcess::startDetached("udisksctl", {"power-off", "--no-user-interaction", "-b", device});
        say(name + " can be unplugged");
        emit changed();
    });
    p->start("udisksctl", {"unmount", "--no-user-interaction", "-b", device});
}

// --- jump ---------------------------------------------------------------------

void Files::visit(const QString &path) {
    auto &v = m_visits[path];
    ++v.first;
    v.second = QDateTime::currentSecsSinceEpoch();
    QJsonObject o;
    for (auto i = m_visits.cbegin(); i != m_visits.cend(); ++i)
        if (m_visits.size() < 500 || i->first > 1 || v.second - i->second < 30 * 86400) o[i.key()] = QJsonArray{i->first, i->second};
    const QString dir = QDir::homePath() + "/.local/state/files";
    QDir().mkpath(dir);
    QSaveFile f(dir + "/visits.json");
    if (f.open(QIODevice::WriteOnly)) { f.write(QJsonDocument(o).toJson(QJsonDocument::Compact)); f.commit(); }
}

void Files::gather() {
    if (m_gather) return;
    auto *p = m_gather = new QProcess(this);
    p->setStandardErrorFile(QProcess::nullDevice());
    auto end = [this, p] { if (m_gather != p) return; m_gather = nullptr; p->deleteLater(); };
    connect(p, &QProcess::finished, this, [this, p, end] {
        m_folders.clear();
        for (const QByteArray &l : p->readAllStandardOutput().split('\0')) if (!l.isEmpty()) m_folders << QDir::cleanPath(QFile::decodeName(l));
        end();
        emit listed();
    });
    connect(p, &QProcess::errorOccurred, this, [end](QProcess::ProcessError e) { if (e == QProcess::FailedToStart) end(); });
    p->start("fd", {"--type", "d", "--max-depth", "7", "--max-results", "60000", "--exclude", "node_modules", "--print0", ".", QDir::homePath()});
}

static bool letters(const QString &q, const QString &in) { int i = 0; for (const QChar c : in) if (i < q.size() && c == q[i]) ++i; return i == q.size(); }

QVariantList Files::jump(const QString &text) const {
    const QString home = QDir::homePath();
    const qint64 now = QDateTime::currentSecsSinceEpoch();
    const QStringList words = text.toLower().split(' ', Qt::SkipEmptyParts);
    QList<QPair<double, QString>> found;
    auto weigh = [&](const QString &p) {
        const QString full = (p.startsWith(home + '/') ? p.mid(home.size() + 1) : p == home ? "home" : p).toLower(), name = full.section('/', -1);
        double score = 0;
        for (const QString &w : words) {
            const int at = name.indexOf(w);
            if (name == w) score += 130;
            else if (at == 0) score += 100;
            else if (at > 0) score += name[at - 1].isLetterOrNumber() ? 55 : 80;
            else if (full.contains(w)) score += 25;
            else if (letters(w, name)) score += 15;
            else return;
        }
        const auto v = m_visits.value(p);
        score += qMin(45.0, 12 * std::log2(1 + v.first)) + (v.first && now - v.second < 3 * 86400 ? 10 : 0) - 3 * full.count('/');
        found << qMakePair(score, p);
    };
    QSet<QString> seen;
    for (auto i = m_visits.cbegin(); i != m_visits.cend(); ++i) if (QFileInfo(i.key()).isDir() && i.key() != m_path) { seen << i.key(); weigh(i.key()); }
    if (!words.isEmpty()) for (const QString &p : m_folders) if (!seen.contains(p) && p != m_path) weigh(p);
    const int n = qMin(9, int(found.size()));
    std::partial_sort(found.begin(), found.begin() + n, found.end(), [](const auto &a, const auto &b) { return a.first != b.first ? a.first > b.first : a.second < b.second; });
    QVariantList out;
    auto add = [&](const QString &p) {
        const QString in = QFileInfo(p).absolutePath();
        out << QVariantMap{{"id", p}, {"name", p == home ? "home" : p == "/" ? "/" : QFileInfo(p).fileName()}, {"note", p == home || p == "/" ? "" : in == home ? "~" : in.startsWith(home + '/') ? "~" + in.mid(home.size()) : in}, {"icon", "󰉋"}};
    };
    // A typed path works too.
    const QString typed = text.startsWith('~') ? home + text.mid(1) : text;
    if (typed.startsWith('/') && QFileInfo(typed).isDir()) add(QDir::cleanPath(typed));
    for (int i = 0; i < n; ++i) add(found[i].second);
    return out;
}

// --- open with ----------------------------------------------------------------

QVariantList Files::apps(const QString &text) {
    const QString path = currentPath();
    const QMimeType mime = QMimeDatabase().mimeTypeForFile(path);
    QStringList kinds{mime.name()};
    kinds << mime.allAncestors();
    struct App { int rank; QString id, name; };
    QList<App> found;
    QSet<QString> seen;
    for (const QString &dir : QStandardPaths::standardLocations(QStandardPaths::ApplicationsLocation)) {
        for (const QFileInfo &f : QDir(dir).entryInfoList({"*.desktop"}, QDir::Files)) {
            if (seen.contains(f.fileName())) continue;
            seen << f.fileName();
            QFile file(f.absoluteFilePath());
            if (!file.open(QIODevice::ReadOnly)) continue;
            QHash<QString, QString> v;
            bool in = false;
            for (const QString &l : QString::fromUtf8(file.readAll()).split('\n')) {
                if (l.startsWith('[')) in = l.trimmed() == "[Desktop Entry]";
                else if (in && l.contains('=') && !v.contains(l.section('=', 0, 0).trimmed())) v[l.section('=', 0, 0).trimmed()] = l.section('=', 1).trimmed();
            }
            static const QRegularExpression takes("%[fFuU]");
            if (v["Hidden"] == "true" || v["NoDisplay"] == "true" || v["Type"] != "Application" || !v["Exec"].contains(takes)) continue;
            if (!text.isEmpty() && !v["Name"].contains(text, Qt::CaseInsensitive)) continue;
            int rank = 99;
            for (const QString &m : v["MimeType"].split(';', Qt::SkipEmptyParts)) { const int i = kinds.indexOf(m); if (i >= 0) rank = qMin(rank, i); }
            found << App{rank, f.completeBaseName(), v["Name"]};
        }
    }
    std::sort(found.begin(), found.end(), [](const App &a, const App &b) { return a.rank != b.rank ? a.rank < b.rank : a.name.compare(b.name, Qt::CaseInsensitive) < 0; });
    QVariantList out;
    for (const App &a : found.mid(0, 9)) out << QVariantMap{{"id", a.id}, {"name", a.name}, {"note", a.rank < 99 ? "made for this" : ""}, {"icon", "󰘔"}};
    return out;
}

void Files::openWith(const QString &app, bool always) {
    const QStringList t = targets();
    if (t.isEmpty()) return;
    if (always) QProcess::startDetached("xdg-mime", {"default", app + ".desktop", QMimeDatabase().mimeTypeForFile(currentPath()).name()});
    if (!QProcess::startDetached("gtk-launch", QStringList{app} + t, m_path)) say("could not open it");
    else if (always) say("these always open with that now");
    clearMarks();
}

// --- choosing for another app ---------------------------------------------------

bool Files::fits(const QFileInfo &f) const {
    if (m_pick.isEmpty() || f.isDir()) return true;
    const QString mode = m_pick["mode"].toString();
    if (mode == "folder" || mode == "savemany") return false;
    const QVariantList filters = m_pick["filters"].toList();
    if (m_kind >= filters.size()) return true;
    static const QMimeDatabase db;
    for (const QVariant &r : filters[m_kind].toMap()["rules"].toList()) {
        const QString pattern = r.toMap()["pattern"].toString();
        if (r.toMap()["mime"].toBool()) {
            const QMimeType m = db.mimeTypeForFile(f, QMimeDatabase::MatchExtension);
            if (pattern.endsWith("/*") ? m.name().startsWith(pattern.chopped(1)) : m.inherits(pattern)) return true;
        } else if (QRegularExpression(QRegularExpression::wildcardToRegularExpression(pattern), QRegularExpression::CaseInsensitiveOption).match(f.fileName()).hasMatch()) return true;
    }
    return false;
}

static QString lastFile() { return QDir::homePath() + "/.local/state/files/last.json"; }

bool Files::startPick(const QVariantMap &ask) {
    m_pick = ask;
    QVariantList filters = ask["filters"].toList();
    m_kind = filters.isEmpty() ? 0 : ask["filter"].toInt();
    m_pick["kind"] = filters.isEmpty() ? "" : filters.value(m_kind).toMap()["name"].toString().toLower();
    QFile f(lastFile());
    const QJsonObject last = f.open(QIODevice::ReadOnly) ? QJsonDocument::fromJson(f.readAll()).object() : QJsonObject();
    const QString file = ask["file"].toString();
    if (m_pick["name"].toString().isEmpty()) m_pick["name"] = QFileInfo(file).fileName();
    m_pick["name"] = QFileInfo(m_pick["name"].toString()).fileName();
    for (const QString &p : {file.isEmpty() ? QString() : QFileInfo(file).absolutePath(), ask["folder"].toString(), last[ask["app"].toString()].toString(), QStandardPaths::writableLocation(QStandardPaths::DownloadLocation), QDir::homePath()})
        if (!p.isEmpty() && QFileInfo(p).isDir() && QFileInfo(p).isReadable()) return go(p, file);
    return false;
}

void Files::nextFilter() {
    const QVariantList filters = m_pick["filters"].toList();
    if (filters.isEmpty()) return;
    m_kind = (m_kind + 1) % (filters.size() + 1); // the last one is everything
    m_pick["kind"] = m_kind < filters.size() ? filters[m_kind].toMap()["name"].toString().toLower() : "all files";
    load(currentPath());
}

bool Files::choose(const QString &name, bool replace) {
    const QString mode = m_pick["mode"].toString(), base = (m_path == "/" ? "" : m_path) + '/';
    if (mode == "save") {
        if (!goodName(name)) { say("give it a name"); return false; }
        const QFileInfo to(base + name);
        if (to.isDir()) { say("that is a folder"); return false; }
        if (!QFileInfo(m_path).isWritable()) { say("you are not allowed to save here"); return false; }
        if (exists(to.absoluteFilePath()) && !replace) { emit replaceAsked(name); return false; }
        answer({to.absoluteFilePath()});
    } else if (mode == "savemany") {
        if (!QFileInfo(m_path).isWritable()) { say("you are not allowed to save here"); return false; }
        QStringList out;
        for (const QVariant &n : m_pick["names"].toList()) { out << freeName(m_path, QFileInfo(n.toString()).fileName()); m_reserved << out.last(); }
        answer(out);
    } else if (mode == "folder") {
        QStringList out = m_marks.isEmpty() ? QStringList{m_path} : targets();
        if (!m_pick["multiple"].toBool() && out.size() > 1) { say("only one can be chosen"); return false; }
        answer(out);
    } else {
        QStringList out;
        for (const QString &p : targets()) if (!QFileInfo(p).isDir()) out << p;
        if (out.isEmpty()) { say("choose a file"); return false; }
        if (!m_pick["multiple"].toBool() && out.size() > 1) { say("only one can be chosen"); return false; }
        answer(out);
    }
    return true;
}

void Files::cancel() { if (m_pick["answered"].toBool()) return; answer({}); }

void Files::answer(const QStringList &paths) {
    m_pick["answered"] = true;
    QJsonArray uris;
    for (const QString &p : paths) uris << QString::fromLatin1(QUrl::fromLocalFile(p).toEncoded());
    const QByteArray line = QJsonDocument(QJsonObject{{"uris", uris}, {"filter", m_kind}}).toJson(QJsonDocument::Compact) + '\n';
    if (!paths.isEmpty()) {
        QFile f(lastFile());
        QJsonObject last = f.open(QIODevice::ReadOnly) ? QJsonDocument::fromJson(f.readAll()).object() : QJsonObject();
        last[m_pick["app"].toString()] = m_path;
        QSaveFile out(lastFile());
        if (out.open(QIODevice::WriteOnly)) { out.write(QJsonDocument(last).toJson(QJsonDocument::Compact)); out.commit(); }
    }
    fwrite(line.constData(), 1, line.size(), stdout);
    fflush(stdout);
    emit finished();
}

void Files::remember(const Step &s, int group) {
    if (m_undo.isEmpty() || m_undo.last().first != group) m_undo << qMakePair(group, QList<Step>());
    m_undo.last().second << s;
    if (m_undo.size() > 50) m_undo.removeFirst();
}

void Files::trash() {
    const QStringList t = targets();
    if (t.isEmpty()) return;
    const QString bin = QDir::homePath() + "/.local/share/Trash";
    if (m_path.startsWith(bin)) { say("this is the trash already"); return; }
    const int group = ++m_group;
    int n = 0;
    for (const QString &p : t) {
        QString where;
        if (QFile::moveToTrash(p, &where)) { ++n; remember({"trash", p, where}, group); }
    }
    m_marks.clear();
    const QStringList gone = t;
    if (m_found.isEmpty()) load();
    else { QList<Row> left; for (const Row &r : std::as_const(m_rows)) if (exists(r.path)) left << r; show(left, {}); }
    say(n == gone.size() ? things(n) + " in the trash. u brings it back" : things(gone.size() - n) + " could not go to the trash");
}


bool Files::rename(const QString &name) {
    if (m_rows.isEmpty()) return false;
    const QString from = currentPath(), to = QFileInfo(from).absolutePath() + '/' + name;
    if (to == from) return true;
    if (!goodName(name)) { say("that name does not work"); return false; }
    if (exists(to)) { say("that name is taken"); return false; }
    if (!QFile::rename(from, to)) { say("could not rename it"); return false; }
    remember({"move", from, to}, ++m_group);
    if (m_found.isEmpty()) load(to);
    else { m_rows[m_current] = rowFor(QFileInfo(to), QDir(m_path).relativeFilePath(to)); emit dataChanged(index(m_current), index(m_current)); }
    return true;
}

bool Files::make(const QString &name, bool folder) {
    const QString to = m_path + '/' + name;
    if (!goodName(name)) { say("that name does not work"); return false; }
    if (exists(to)) { say("that name is taken"); return false; }
    QFile f(to);
    if (folder ? !QDir().mkdir(to) : !f.open(QIODevice::WriteOnly | QIODevice::NewOnly)) { say("could not make it"); return false; }
    f.close();
    remember({folder ? "folder" : "file", {}, to}, ++m_group);
    m_filter.clear();
    load(to);
    return true;
}

void Files::undo() {
    if (m_work) { say("wait until it is done"); return; }
    if (m_undo.isEmpty()) { say("nothing to undo"); return; }
    const QList<Step> steps = m_undo.takeLast().second;
    int bad = 0;
    QString select;
    for (auto s = steps.rbegin(); s != steps.rend(); ++s) {
        bool ok = false;
        if (s->what == "move" || s->what == "trash") {
            // mv also works between disks, which a plain rename does not.
            ok = exists(s->to) && !exists(s->from) && QFileInfo(QFileInfo(s->from).absolutePath()).isDir() && QProcess::execute("mv", {"-n", "-T", "--", s->to, s->from}) == 0;
            if (ok && s->what == "trash") QFile::remove(QFileInfo(QFileInfo(s->to).absolutePath()).absolutePath() + "/info/" + QFileInfo(s->to).fileName() + ".trashinfo");
            select = s->from;
        } else if (s->what == "folder") ok = QDir().rmdir(s->to); // only if still empty
        else ok = exists(s->to) && (s->what != "file" || QFileInfo(s->to).size() == 0) && QFile::moveToTrash(s->to);
        if (!ok) ++bad;
    }
    if (m_found.isEmpty()) load(select.isEmpty() ? currentPath() : select);
    say(bad ? things(bad) + " could not be undone" : "undone");
}

void Files::find(const QString &text) {
    if (m_search) { m_search->disconnect(); m_search->kill(); m_search->deleteLater(); m_search = nullptr; }
    if (text.trimmed().isEmpty()) return;
    m_found = text.trimmed();
    m_filter.clear();
    m_marks.clear();
    m_current = 0;
    show({}, {});
    auto *p = m_search = new QProcess(this);
    QStringList a{"--fixed-strings", "--ignore-case", "--print0", "--max-results", "500", "--absolute-path"};
    if (m_hidden) a << "--hidden";
    p->setStandardErrorFile(QProcess::nullDevice());
    connect(p, &QProcess::errorOccurred, this, [this, p](QProcess::ProcessError e) { if (e == QProcess::FailedToStart && p == m_search) { m_search = nullptr; say("searching needs fd"); } });
    connect(p, &QProcess::finished, this, [this, p] {
        if (p != m_search) return;
        QList<Row> rows;
        for (const QByteArray &l : p->readAllStandardOutput().split('\0'))
            if (!l.isEmpty()) { const QFileInfo f(QDir::cleanPath(QFile::decodeName(l))); rows << rowFor(f, QDir(m_path).relativeFilePath(f.absoluteFilePath())); }
        std::stable_sort(rows.begin(), rows.end(), [](const Row &x, const Row &y) { return x.name.count('/') < y.name.count('/'); });
        m_search = nullptr;
        p->deleteLater();
        show(rows, {});
        say(rows.isEmpty() ? "found nothing" : rows.size() == 500 ? "the first 500" : things(rows.size()) + " found");
    });
    p->start("fd", a << "--" << m_found << m_path);
}

void Files::nextSort() { m_sort = m_sort == "name" ? "newest" : m_sort == "newest" ? "biggest" : "name"; if (m_found.isEmpty()) load(currentPath()); say("sorted by " + m_sort); }
void Files::toggleHidden() { m_hidden = !m_hidden; if (m_found.isEmpty()) load(currentPath()); say(m_hidden ? "showing hidden files" : "hidden files are hidden"); emit changed(); }
void Files::terminal() { if (!QProcess::startDetached("xdg-terminal-exec", {}, m_path)) say("could not open a terminal"); }
void Files::copyPath() { if (m_rows.size()) { QGuiApplication::clipboard()->setText(targets().join('\n')); say("path copied"); } }

QString Files::uris(int row) const {
    QStringList p;
    if (row >= 0 && row < m_rows.size()) p = m_marks.contains(m_rows[row].path) ? targets() : QStringList{m_rows[row].path};
    QString out;
    for (const QString &x : std::as_const(p)) out += QString::fromLatin1(QUrl::fromLocalFile(x).toEncoded()) + "\r\n";
    return out;
}

// Runs a program and shows what it prints. A lot of output is cut off.
void Files::dress(const QString &path, bool big, const QString &program, const QStringList &args) {
    auto *p = new QProcess(this);
    p->setStandardErrorFile(QProcess::nullDevice());
    p->setStandardInputFile(QProcess::nullDevice());
    const Theme none, &t = theme ? *theme : none;
    const Render::Look l{t.foreground, t.dim, t.accent, t.raised, big ? 14 : 11, 0};
    auto out = QSharedPointer<QByteArray>::create();
    connect(p, &QProcess::readyReadStandardOutput, this, [=] { *out += p->readAllStandardOutput(); if (out->size() > 400000) p->kill(); });
    connect(p, &QProcess::finished, this, [=, this] { p->deleteLater(); if (!out->isEmpty()) emit dressed(path, big, Render::colored(*out, l)); });
    connect(p, &QProcess::errorOccurred, p, [p](QProcess::ProcessError e) { if (e == QProcess::FailedToStart) p->deleteLater(); });
    QTimer::singleShot(8000, p, &QProcess::kill);
    p->start(program, args);
}

// Documents and web pages are drawn by programs that could call home, so they get no network.
static QStringList offline(const QStringList &writable) {
    QStringList a{"--unshare-net", "--die-with-parent", "--new-session", "--ro-bind", "/", "/", "--dev-bind", "/dev", "/dev", "--proc", "/proc", "--tmpfs", "/var/tmp", "--tmpfs", "/run/user", "--setenv", "HOME", "/var/tmp", "--setenv", "TMPDIR", "/var/tmp", "--setenv", "XDG_CONFIG_HOME", "/var/tmp", "--setenv", "XDG_CACHE_HOME", "/var/tmp", "--setenv", "XDG_RUNTIME_DIR", "/var/tmp"};
    for (const QString &w : writable) a << "--bind" << w << w;
    return a << "--";
}

void Files::toPdf(const QString &path) {
    if (m_office && m_office->objectName() == path) return;
    if (m_office) { m_office->disconnect(); m_office->kill(); m_office->deleteLater(); }
    const QString profile = QDir::homePath() + "/.cache/files/office", dir = m_temp.filePath("pdf" + QString::number(++m_made));
    QDir().mkpath(profile);
    QDir().mkpath(dir);
    auto *p = m_office = new QProcess(this);
    p->setObjectName(path);
    p->setStandardOutputFile(QProcess::nullDevice());
    p->setStandardErrorFile(QProcess::nullDevice());
    connect(p, &QProcess::finished, this, [=, this] {
        m_office = nullptr;
        p->deleteLater();
        const QFileInfoList made = QDir(dir).entryInfoList({"*.pdf"}, QDir::Files);
        if (made.isEmpty()) return;
        m_pdfs[path + QString::number(QFileInfo(path).lastModified().toMSecsSinceEpoch())] = made[0].absoluteFilePath();
        picture(path, 1);
    });
    QTimer::singleShot(40000, p, &QProcess::kill);
    p->start("bwrap", offline({profile, m_temp.path()}) + QStringList{"soffice", "-env:UserInstallation=" + QUrl::fromLocalFile(profile).toString(), "--headless", "--norestore", "--convert-to", "pdf", "--outdir", dir, path});
}

QVariantMap Files::look(const QString &path, bool big, int width) {
    const QFileInfo f(path);
    QVariantMap m{{"path", path}, {"name", f.fileName()}, {"url", QUrl::fromLocalFile(path)}, {"text", ""}, {"note", ""}, {"size", f.isDir() ? QString() : sizeText(f.size())}, {"date", dateText(f.lastModified())}};
    QString kind = path.isEmpty() ? "none" : kindOf(f);
    if (kind == "folder") {
        const int n = QDir(path).entryList(QDir::AllEntries | QDir::System | QDir::NoDotAndDotDot).size();
        m["note"] = n ? things(n) : QString("empty");
    } else if (kind == "image") {
        const QSize s = QImageReader(path).size();
        if (s.isValid()) m["w"] = s.width(), m["h"] = s.height(), m["note"] = QString("%1 x %2").arg(s.width()).arg(s.height());
    } else if ((kind == "text" || kind == "other") && f.isFile()) { // never a pipe or a device
        QFile t(path);
        if (t.open(QIODevice::ReadOnly)) {
            const QByteArray b = t.read(256 * 1024);
            kind = b.contains('\0') ? "other" : "text";
            if (kind == "text") {
                const QString text = QString::fromUtf8(b), end = f.suffix().toLower();
                m["text"] = text;
                const Theme none, &t = theme ? *theme : none;
                const Render::Look l{t.foreground, t.dim, t.accent, t.raised, big ? 15 : 12, qMax(100, width)};
                if (end == "md" || end == "markdown") m["html"] = Render::markdown(big ? text : text.left(5000), f.absolutePath(), l);
                else if (end == "csv" || end == "tsv") m["html"] = Render::table(big ? text : text.left(4000), end == "tsv" ? '\t' : text.section('\n', 0, 0).count(';') > text.section('\n', 0, 0).count(',') ? ';' : ',', l);
                else if (end != "txt" && end != "log") dress(path, big, "bat", {"--no-config", "--color=always", "--theme=base16", "--style=plain", "--paging=never", "--wrap=never", "--tabs=4", "--line-range", big ? ":3000" : ":60", "--", path});
            }
        }
    }
    m["kind"] = kind;
    if (kind == "video" || kind == "pdf" || kind == "html") picture(path, 1);
    if (kind == "office") { if (m_pdfs.contains(path + QString::number(f.lastModified().toMSecsSinceEpoch()))) picture(path, 1); else QTimer::singleShot(big ? 0 : 500, this, [=, this] { if (currentPath() == path) toPdf(path); }); }
    if (kind == "archive") dress(path, big, "bsdtar", {"-tf", path});
    return m;
}

void Files::picture(const QString &path, int page) {
    const QFileInfo f(path);
    const QString key = QCryptographicHash::hash((path + QString::number(f.lastModified().toMSecsSinceEpoch()) + QString::number(page)).toUtf8(), QCryptographicHash::Sha1).toHex();
    const QString out = m_temp.filePath(key), file = out + ".png";
    if (page < 1) return;
    if (m_drawing.contains(file)) return; // both previews hear the same answer
    if (QFile::exists(file)) { QTimer::singleShot(0, this, [=, this] { emit pictured(path, page, QUrl::fromLocalFile(file)); }); return; }
    auto *p = new QProcess(this);
    p->setStandardOutputFile(QProcess::nullDevice());
    p->setStandardErrorFile(QProcess::nullDevice());
    connect(p, &QProcess::errorOccurred, this, [=, this](QProcess::ProcessError e) { if (e == QProcess::FailedToStart) { m_drawing.remove(file); p->deleteLater(); } });
    m_drawing << file;
    QTimer::singleShot(15000, p, &QProcess::kill);
    const QString n = QString::number(page), kind = kindOf(f);
    auto announce = [=, this] {
        connect(p, &QProcess::finished, this, [=, this](int code, QProcess::ExitStatus how) { p->deleteLater(); m_drawing.remove(file); if (code || how != QProcess::NormalExit || !QImageReader(file).canRead()) QFile::remove(file); else emit pictured(path, page, QUrl::fromLocalFile(file)); });
    };
    if (kind != "html") announce();
    if (kind == "html") {
        connect(p, &QProcess::finished, p, [file] {
            // Cut the empty rest below a short page.
            QImage im(file);
            int y = im.height() - 1;
            for (; y > 300; --y) { bool same = true; for (int x = 0; same && x < im.width(); x += 3) same = im.pixel(x, y) == im.pixel(0, im.height() - 1); if (!same) break; }
            if (y >= 300 && y < im.height() - 40) im.copy(0, 0, im.width(), y + 30).save(file);
        });
        announce();
        // A locked frame: the page shows, its scripts do not run.
        QFile frame(out + ".html");
        if (frame.open(QIODevice::WriteOnly)) frame.write("<body style='margin:0;background:#fff'><iframe sandbox src=\"" + QUrl::fromLocalFile(path).toEncoded().replace('"', "%22").replace('&', "&amp;") + "\" style='border:0;width:100vw;height:100vh'></iframe>");
        frame.close();
        p->start("bwrap", offline({m_temp.path()}) + QStringList{"/usr/lib/chromium/chromium", "--headless", "--disable-gpu", "--no-first-run", "--hide-scrollbars", "--disable-setuid-sandbox", "--user-data-dir=/var/tmp/web", "--window-size=1100,2400", "--screenshot=" + file, QUrl::fromLocalFile(out + ".html").toString(QUrl::FullyEncoded)});
        return;
    }
    if (kind == "office") { p->start("pdftoppm", {"-png", "-singlefile", "-f", n, "-l", n, "-scale-to", "1600", m_pdfs.value(path + QString::number(f.lastModified().toMSecsSinceEpoch())), out}); return; }
    if (kind == "pdf") p->start("pdftoppm", {"-png", "-singlefile", "-f", n, "-l", n, "-scale-to", "1600", path, out});
    else p->start("ffmpegthumbnailer", {"-i", path, "-o", file, "-s", "960"});
}
