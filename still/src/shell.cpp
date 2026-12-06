#include "shell.h"
#include <LayerShellQt/Window>
#include <QBuffer>
#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusUnixFileDescriptor>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QRegion>
#include <QRegularExpression>
#include <QSaveFile>
#include <QScreen>
#include <QStandardPaths>
#include <QTimer>
#include <QUrl>
#include <ctime>

Shell::Shell(const Options &options, QQmlApplicationEngine *engine, QObject *parent)
    // The plain constructor is right here: the map has no properties of its own.
    : QObject(parent), m_options(options), m_engine(engine), m_store(QSettings::IniFormat, QSettings::UserScope, "still", "still") {
    const QVariantMap defaults{
        {"color", "#48ff00"}, {"size", 4}, {"dimming", 0.6}, {"magnifier", true},
        {"copyOnSave", true}, {"saveOnCopy", false}, {"rememberArea", false}, {"keepHistory", true},
        {"folder", QStandardPaths::writableLocation(QStandardPaths::PicturesLocation) + "/Screenshots"},
        {"name", "%Y-%m-%d_%H-%M-%S"}, {"imgurClientId", ""}, {"ocrLanguage", "eng"}, {"lastArea", QRect()}};
    for (auto it = defaults.begin(); it != defaults.end(); ++it) {
        QVariant v = m_store.value(it.key(), it.value());
        v.convert(it.value().metaType()); // ini files hold only text
        m_settings.insert(it.key(), v);
    }
    connect(&m_settings, &QQmlPropertyMap::valueChanged, this, [this](const QString &k, const QVariant &v) { m_store.setValue(k, v); });
    m_history = QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + "/still";
}

// ---- capturing -------------------------------------------------------------

QString Shell::focusedOutput() {
    QProcess p;
    p.start("hyprctl", {"monitors", "-j"});
    p.waitForFinished(2000);
    for (const QJsonValue &m : QJsonDocument::fromJson(p.readAllStandardOutput()).array())
        if (m["focused"].toBool()) return m["name"].toString();
    return {};
}

QImage Shell::grab(const QString &output, bool cursor, QString *error) {
    QStringList args{"-t", "ppm"};
    if (cursor) args << "-c";
    if (!output.isEmpty()) args << "-o" << output;
    QProcess p;
    p.start("grim", args << "-");
    if (!p.waitForFinished(8000) || p.exitCode() != 0) {
        *error = p.error() == QProcess::FailedToStart ? QString("grim is not installed") : QString::fromUtf8(p.readAllStandardError()).trimmed();
        if (error->isEmpty()) *error = "grim did not answer";
        return {};
    }
    const QImage image = QImage::fromData(p.readAllStandardOutput(), "PPM");
    if (image.isNull()) *error = "the capture was empty";
    return image;
}

int Shell::runHeadless() {
    QString error;
    QImage image = grab(m_options.mode == "screen" ? focusedOutput() : QString(), m_options.cursor, &error);
    if (image.isNull()) {
        fail(error);
        return 1;
    }
    QRect area = image.rect();
    if (m_options.region.isValid()) area &= m_options.region;
    if (area.isEmpty()) {
        fail("that area is outside the screen");
        return 1;
    }
    image = image.copy(area);
    keep(image);
    const bool plain = !m_options.clipboard && m_options.path.isEmpty() && !m_options.raw && !m_options.geometry;
    if ((m_options.clipboard || plain) && !toClipboard(png(image), "image/png")) {
        fail("could not copy: is wl-clipboard installed?");
        return 1;
    }
    if (!m_options.path.isEmpty() || plain) {
        const QString path = newPath(m_options.path);
        error = write(image, path);
        if (!error.isEmpty()) {
            fail("could not save: " + error);
            return 1;
        }
        notify(plain ? "saved and copied" : "saved", path, path);
    }
    QFile out;
    (void)out.open(stdout, QIODevice::WriteOnly);
    if (m_options.raw) out.write(png(image));
    if (m_options.geometry) out.write(QString("%1x%2+%3+%4\n").arg(area.width()).arg(area.height()).arg(area.x()).arg(area.y()).toUtf8());
    return 0;
}

// ---- windows ---------------------------------------------------------------

bool Shell::start() {
    // A second press of the shortcut must not stack a second overlay.
    const QString lockDir = qEnvironmentVariable("XDG_RUNTIME_DIR", QDir::tempPath());
    m_lock = std::make_unique<QLockFile>(lockDir + "/still.lock");
    m_lock->setStaleLockTime(0);
    if (!m_lock->tryLock(0)) return false;

    if (m_options.mode == "history") {
        m_engine->load(QUrl("qrc:/History.qml"));
        return !m_engine->rootObjects().isEmpty();
    }
    QString error;
    if (m_options.mode == "open") {
        m_image = QImage(m_options.file);
        m_isFile = true;
        if (m_image.isNull()) error = "could not open " + m_options.file;
    } else {
        m_image = grab(focusedOutput(), m_options.cursor, &error);
    }
    if (m_image.isNull()) {
        fail(error);
        return false;
    }
    m_engine->load(QUrl("qrc:/Main.qml"));
    return !m_engine->rootObjects().isEmpty();
}

void Shell::overlay(QQuickWindow *window, bool keyboard, const QString &scope) {
    const QString output = focusedOutput();
    for (QScreen *s : QGuiApplication::screens())
        if (s->name() == output) window->setScreen(s);
    if (!QGuiApplication::platformName().startsWith("wayland")) return; // tests
    using L = LayerShellQt::Window;
    L *l = L::get(window);
    l->setScope(scope);
    l->setLayer(L::LayerOverlay);
    l->setAnchors(L::Anchors(L::AnchorTop) | L::AnchorBottom | L::AnchorLeft | L::AnchorRight);
    l->setExclusiveZone(-1); // also cover the bar
    l->setKeyboardInteractivity(keyboard ? L::KeyboardInteractivityExclusive : L::KeyboardInteractivityNone);
}

void Shell::ready(Editor *editor, QQuickWindow *window) {
    m_editor = editor;
    m_window = window;
    // Omarchy already turns animations off for this name. A fade would show the screen twice.
    overlay(window, true, "omasnap");
    window->resize(window->screen()->size());
    editor->setImage(m_image, m_isFile);
    const QRect last = m_settings.value("lastArea").toRect();
    if (m_options.region.isValid()) editor->setRegion(m_options.region);
    else if (!m_isFile && last.isValid() && (m_options.lastRegion || m_settings.value("rememberArea").toBool())) editor->setRegion(last);
    window->show();
}

void Shell::readyPin(QQuickWindow *window) {
    m_window = window;
    overlay(window, false, "omasnap");
    window->resize(window->screen()->size());
    setPinMask(window, m_pinArea);
    window->show();
}

void Shell::readyHistory(QQuickWindow *window) {
    m_window = window;
    overlay(window, true, "omasnap");
    window->resize(window->screen()->size());
    window->show();
}

void Shell::setPinMask(QQuickWindow *window, const QRectF &r) {
    // Only the pin itself takes clicks. The rest of its window lets them through.
    window->setMask(QRegion(r.toAlignedRect()));
}

void Shell::done(int code) {
    if (m_window) m_window->hide();
    QTimer::singleShot(0, qApp, [code] { QCoreApplication::exit(code); });
}

void Shell::cancel() { done(m_options.raw || m_options.geometry ? 1 : 0); }

// ---- files and clipboard ---------------------------------------------------

QByteArray Shell::png(const QImage &image) {
    QByteArray data;
    QBuffer b(&data);
    b.open(QIODevice::WriteOnly);
    image.save(&b, "PNG", 70); // a light squeeze: fast, still lossless
    return data;
}

bool Shell::toClipboard(const QByteArray &data, const QString &type) {
    // wl-copy stays behind to serve the clipboard after this app is gone.
    QProcess p;
    p.setStandardOutputFile(QProcess::nullDevice());
    p.setStandardErrorFile(QProcess::nullDevice());
    p.start("wl-copy", {"--type", type});
    if (!p.waitForStarted(2000)) return false;
    p.write(data);
    p.closeWriteChannel();
    return p.waitForFinished(5000) && p.exitStatus() == QProcess::NormalExit && p.exitCode() == 0;
}

bool Shell::copyText(const QString &text) { return toClipboard(text.toUtf8(), "text/plain;charset=utf-8"); }

QString Shell::newPath(const QString &wanted) const {
    QString folder = m_settings.value("folder").toString(), name;
    if (!wanted.isEmpty()) {
        const QFileInfo f(wanted);
        if (f.isDir() || wanted.endsWith('/')) folder = wanted;
        else { folder = f.path(); name = f.fileName(); }
    }
    if (folder == "~" || folder.startsWith("~/")) folder.replace(0, 1, QDir::homePath());
    if (name.isEmpty()) {
        char buffer[256] = {};
        const std::time_t now = std::time(nullptr);
        const QByteArray pattern = m_settings.value("name").toString().toUtf8();
        if (pattern.isEmpty() || !std::strftime(buffer, sizeof buffer, pattern.constData(), std::localtime(&now)))
            std::strftime(buffer, sizeof buffer, "%Y-%m-%d_%H-%M-%S", std::localtime(&now));
        name = QString::fromUtf8(buffer).replace('/', '-');
    }
    static const QRegularExpression known("\\.(png|jpe?g|webp|bmp)$", QRegularExpression::CaseInsensitiveOption);
    if (!known.match(name).hasMatch()) name += ".png";
    const qsizetype dot = name.lastIndexOf('.');
    QString path = QDir(folder).absoluteFilePath(name);
    for (int i = 2; QFile::exists(path); ++i) path = QDir(folder).absoluteFilePath(QString("%1_%2%3").arg(name.left(dot)).arg(i).arg(name.mid(dot)));
    return path;
}

QString Shell::write(const QImage &image, const QString &path) {
    if (!QDir().mkpath(QFileInfo(path).path())) return "cannot make the folder";
    QSaveFile f(path);
    if (!f.open(QIODevice::WriteOnly)) return f.errorString();
    const QString suffix = QFileInfo(path).suffix().toLower();
    const bool ok = suffix == "png" || suffix.isEmpty() ? f.write(png(image)) > 0 : image.save(&f, suffix.toLatin1().constData(), 92);
    if (!ok) return "this file type does not work, try .png";
    return f.commit() ? QString() : f.errorString();
}

QStringList Shell::history() const {
    QStringList out;
    for (const QFileInfo &f : QDir(m_history).entryInfoList({"*.png"}, QDir::Files, QDir::Name | QDir::Reversed)) out << f.absoluteFilePath();
    return out;
}

QString Shell::keep(const QImage &image) {
    if (!m_settings.value("keepHistory").toBool()) return {};
    QDir().mkpath(m_history);
    // Screenshots can hold anything, so only the user may read them.
    QFile::setPermissions(m_history, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
    const QString path = m_history + "/" + QDateTime::currentDateTime().toString("yyyyMMdd-HHmmss-zzz") + ".png";
    if (!write(image, path).isEmpty()) return {};
    const QStringList all = history();
    for (int i = 24; i < all.size(); ++i) QFile::remove(all[i]);
    return path;
}

void Shell::notify(const QString &title, const QString &body, const QString &icon) {
    QStringList args{"-a", "still"};
    if (!icon.isEmpty()) args << "-i" << icon;
    QProcess::startDetached("notify-send", args << "--" << title << body);
}

void Shell::fail(const QString &what) {
    fprintf(stderr, "still: %s\n", qPrintable(what));
    if (m_window && m_window->isVisible()) emit toast(what);
    else notify("screenshot failed", what);
}

// ---- actions ---------------------------------------------------------------

QImage Shell::finish() {
    const QImage image = m_editor->result();
    if (!m_isFile && m_editor->hasArea()) m_settings.insert("lastArea", m_editor->region()), m_store.setValue("lastArea", m_editor->region());
    return image;
}

void Shell::selected() {
    if (m_options.onSelect) accept();
}

void Shell::accept() {
    const bool asked = m_options.clipboard || !m_options.path.isEmpty() || m_options.raw || m_options.geometry || m_options.pin;
    if (!asked) return copy();
    const QImage image = finish();
    if (m_options.clipboard && !toClipboard(png(image), "image/png")) return fail("could not copy: is wl-clipboard installed?");
    if (!m_options.path.isEmpty()) {
        const QString path = newPath(m_options.path), error = write(image, path);
        if (!error.isEmpty()) return fail("could not save: " + error);
        notify("saved", path, path);
    }
    QFile out;
    (void)out.open(stdout, QIODevice::WriteOnly);
    if (m_options.raw) out.write(png(image));
    const QRect r = m_editor->hasArea() ? m_editor->region() : m_image.rect();
    if (m_options.geometry) out.write(QString("%1x%2+%3+%4\n").arg(r.width()).arg(r.height()).arg(r.x()).arg(r.y()).toUtf8());
    out.close();
    if (m_options.pin) return pin();
    keep(image);
    done();
}

void Shell::copy() {
    const QImage image = finish();
    if (!toClipboard(png(image), "image/png")) return fail("could not copy: is wl-clipboard installed?");
    const QString kept = keep(image);
    if (m_settings.value("saveOnCopy").toBool()) {
        const QString path = newPath(), error = write(image, path);
        if (!error.isEmpty()) return fail("copied, but could not save: " + error);
        notify("copied and saved", path, path);
    } else {
        notify("copied", QString("%1 × %2").arg(image.width()).arg(image.height()), kept);
    }
    done();
}

void Shell::save() {
    const QImage image = finish();
    const QString path = newPath(m_options.path), error = write(image, path);
    if (!error.isEmpty()) return fail("could not save: " + error);
    const bool copied = m_settings.value("copyOnSave").toBool() && toClipboard(png(image), "image/png");
    keep(image);
    notify(copied ? "saved and copied" : "saved", path, path);
    done();
}

void Shell::portal(const QString &interface, const QString &method, QVariantList args, QVariantMap options,
                   std::function<void(uint, QVariantMap)> then) {
    QDBusConnection bus = QDBusConnection::sessionBus();
    const QString token = "still" + QString::number(QDateTime::currentMSecsSinceEpoch());
    const QString path = "/org/freedesktop/portal/desktop/request/" + bus.baseService().mid(1).replace('.', '_') + "/" + token;
    auto *reply = new PortalReply;
    reply->then = std::move(then);
    if (!bus.isConnected()) return reply->response(2, {}); // a call on a dead bus never answers
    bus.connect({}, path, "org.freedesktop.portal.Request", "Response", reply, SLOT(response(uint, QVariantMap)));
    options["handle_token"] = token;
    QDBusMessage m = QDBusMessage::createMethodCall("org.freedesktop.portal.Desktop", "/org/freedesktop/portal/desktop", interface, method);
    m.setArguments(args << options);
    auto *w = new QDBusPendingCallWatcher(bus.asyncCall(m), reply);
    connect(w, &QDBusPendingCallWatcher::finished, reply, [reply, w] {
        if (w->isError()) reply->response(2, {{"error", w->error().message()}});
    });
}

void Shell::saveAs() {
    const QImage image = finish();
    const QFileInfo suggested(newPath());
    QDir().mkpath(suggested.path());
    m_window->hide(); // the overlay would cover the dialog
    portal("org.freedesktop.portal.FileChooser", "SaveFile", {QString(), QString("save screenshot")},
           {{"current_name", suggested.fileName()}, {"current_folder", QFile::encodeName(suggested.path()) + '\0'}},
           [this, image](uint code, const QVariantMap &r) {
               const QString path = QUrl(r.value("uris").toStringList().value(0)).toLocalFile();
               m_window->show();
               if (code == 2) return fail("the save window did not open");
               if (code != 0 || path.isEmpty()) return; // canceled: back to the drawing
               const QString target = QFileInfo(path).suffix().isEmpty() ? newPath(path) : path;
               const QString error = write(image, target);
               if (!error.isEmpty()) return fail("could not save: " + error);
               if (m_settings.value("copyOnSave").toBool()) toClipboard(png(image), "image/png");
               keep(image);
               notify("saved", target, target);
               done();
           });
}

void Shell::openWith() {
    const QImage image = finish();
    // The other app gets a real file, in the screenshots folder, so its changes are kept.
    const QString path = newPath(), error = write(image, path);
    if (!error.isEmpty()) return fail("could not save: " + error);
    QFile f(path);
    if (!f.open(QIODevice::ReadWrite)) return fail(f.errorString());
    m_window->hide();
    portal("org.freedesktop.portal.OpenURI", "OpenFile", {QString(), QVariant::fromValue(QDBusUnixFileDescriptor(f.handle()))},
           {{"ask", true}, {"writable", true}}, [this, path](uint code, const QVariantMap &) {
               if (code == 0) return done();
               QFile::remove(path);
               m_window->show();
               if (code == 2) fail("the app list did not open");
           });
}

void Shell::pin() {
    m_pin = finish();
    const qreal k = m_editor->width() / qMax(1, m_image.width());
    m_pinArea = m_editor->hasArea() ? m_editor->area() : QRectF(QPointF(), QSizeF(m_image.size()) * k);
    keep(m_pin);
    m_window->hide();
    m_lock.reset(); // new screenshots work while this one stays up
    m_engine->load(QUrl("qrc:/Pin.qml"));
}

void Shell::copyPin() {
    if (toClipboard(png(m_pin), "image/png")) notify("copied");
    else fail("could not copy: is wl-clipboard installed?");
}

void Shell::savePin() {
    const QString path = newPath(), error = write(m_pin, path);
    if (error.isEmpty()) notify("saved", path, path);
    else fail("could not save: " + error);
}

void Shell::readText() {
    if (m_working) return;
    m_working = true;
    emit toast("reading the text…");
    QImage image = finish();
    // Screen text is small for tesseract, which was made for scans.
    if (image.width() < 3000) image = image.scaled(image.size() * 2, Qt::KeepAspectRatio, Qt::SmoothTransformation);
    auto *p = new QProcess(this);
    connect(p, &QProcess::errorOccurred, this, [this, p](QProcess::ProcessError e) {
        if (e != QProcess::FailedToStart) return;
        m_working = false;
        p->deleteLater();
        fail("tesseract is not installed");
    });
    connect(p, &QProcess::finished, this, [this, p](int code) {
        m_working = false;
        p->deleteLater();
        const QString text = QString::fromUtf8(p->readAllStandardOutput()).trimmed();
        if (code != 0) return fail("could not read the text");
        if (text.isEmpty()) return (void)emit toast("no text found here");
        if (!copyText(text)) return fail("could not copy: is wl-clipboard installed?");
        notify("text copied", text.left(120));
        done();
    });
    p->start("tesseract", {"-", "-", "-l", m_settings.value("ocrLanguage").toString(), "--psm", "6"});
    p->write(png(image));
    p->closeWriteChannel();
}

void Shell::upload() {
    static const QRegularExpression safe("^[0-9A-Za-z]{5,40}$");
    const QString id = m_settings.value("imgurClientId").toString().trimmed();
    if (!safe.match(id).hasMatch()) return (void)emit toast("add your imgur client id in settings first");
    if (m_working) return;
    m_working = true;
    emit toast("uploading…");
    auto *p = new QProcess(this);
    connect(p, &QProcess::errorOccurred, this, [this, p](QProcess::ProcessError e) {
        if (e != QProcess::FailedToStart) return;
        m_working = false;
        p->deleteLater();
        fail("curl is not installed");
    });
    const QImage image = finish();
    connect(p, &QProcess::finished, this, [this, p, image] {
        m_working = false;
        p->deleteLater();
        const QJsonObject data = QJsonDocument::fromJson(p->readAllStandardOutput())["data"].toObject();
        const QString link = data["link"].toString();
        if (link.isEmpty()) return fail("the upload failed");
        // The delete link is the only way to take the picture down again.
        const QString dir = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + "/still";
        QDir().mkpath(dir);
        QFile log(dir + "/uploads.txt");
        if (log.open(QIODevice::Append)) {
            log.setPermissions(QFile::ReadOwner | QFile::WriteOwner);
            log.write(QString("%1  %2  delete: https://imgur.com/delete/%3\n").arg(QDateTime::currentDateTime().toString(Qt::ISODate), link, data["deletehash"].toString()).toUtf8());
        }
        keep(image);
        const bool copied = copyText(link);
        notify(copied ? "uploaded, link copied" : "uploaded", link);
        done();
    });
    p->start("curl", {"-sS", "--max-time", "60", "-H", "Authorization: Client-ID " + id, "-F", "image=@-;filename=still.png;type=image/png", "https://api.imgur.com/3/image"});
    p->write(png(image));
    p->closeWriteChannel();
}

void Shell::copyFile(const QString &path) {
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly) || !toClipboard(f.readAll(), "image/png")) return fail("could not copy");
    notify("copied", {}, path);
    done();
}

void Shell::editFile(const QString &path) {
    m_image = QImage(path);
    if (m_image.isNull()) return fail("could not open it");
    m_isFile = true;
    QPointer<QQuickWindow> old = m_window;
    m_engine->load(QUrl("qrc:/Main.qml"));
    if (old) old->hide();
}

void Shell::removeFile(const QString &path) {
    if (history().contains(path)) QFile::remove(path);
    emit historyChanged();
}

void Shell::clearHistory() {
    for (const QString &p : history()) QFile::remove(p);
    emit historyChanged();
}
