#pragma once
#include <QCoreApplication>
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusContext>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusObjectPath>
#include <QDBusPendingCallWatcher>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QPointer>
#include <QProcess>
#include <QTimer>

struct Rule { uint kind; QString pattern; };
struct Filter { QString name; QList<Rule> rules; };
Q_DECLARE_METATYPE(Rule)
Q_DECLARE_METATYPE(Filter)
inline QDBusArgument &operator<<(QDBusArgument &a, const Rule &r) { a.beginStructure(); a << r.kind << r.pattern; a.endStructure(); return a; }
inline const QDBusArgument &operator>>(const QDBusArgument &a, Rule &r) { a.beginStructure(); a >> r.kind >> r.pattern; a.endStructure(); return a; }
inline QDBusArgument &operator<<(QDBusArgument &a, const Filter &f) { a.beginStructure(); a << f.name << f.rules; a.endStructure(); return a; }
inline const QDBusArgument &operator>>(const QDBusArgument &a, Filter &f) { a.beginStructure(); a >> f.name >> f.rules; a.endStructure(); return a; }

// Lets the app that asked close the window again.
class Request : public QObject {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.impl.portal.Request")
public:
    explicit Request(QProcess *p) : QObject(p), m_picker(p) {}
public slots:
    Q_SCRIPTABLE void Close() { m_picker->terminate(); }
private:
    QProcess *m_picker;
};

// The "choose a file" window of every app. If ours cannot run, the gtk one opens instead.
class Portal : public QObject, protected QDBusContext {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.impl.portal.FileChooser")
public:
    bool start() {
        qDBusRegisterMetaType<Rule>();
        qDBusRegisterMetaType<QList<Rule>>();
        qDBusRegisterMetaType<Filter>();
        qDBusRegisterMetaType<QList<Filter>>();
        m_idle.setSingleShot(true);
        m_idle.setInterval(60000);
        connect(&m_idle, &QTimer::timeout, qApp, &QCoreApplication::quit);
        m_idle.start();
        auto bus = QDBusConnection::sessionBus();
        return bus.registerObject("/org/freedesktop/portal/desktop", this, QDBusConnection::ExportScriptableSlots) && bus.registerService("org.freedesktop.impl.portal.desktop.files");
    }
public slots:
    Q_SCRIPTABLE uint OpenFile(const QDBusObjectPath &handle, const QString &app, const QString &, const QString &title, const QVariantMap &options, QVariantMap &) { return ask("open", handle, app, title, options); }
    Q_SCRIPTABLE uint SaveFile(const QDBusObjectPath &handle, const QString &app, const QString &, const QString &title, const QVariantMap &options, QVariantMap &) { return ask("save", handle, app, title, options); }
    Q_SCRIPTABLE uint SaveFiles(const QDBusObjectPath &handle, const QString &app, const QString &, const QString &title, const QVariantMap &options, QVariantMap &) { return ask("savemany", handle, app, title, options); }
private:
    static QString bytes(const QVariant &v) { QByteArray b = v.toByteArray(); while (b.endsWith('\0')) b.chop(1); return QFile::decodeName(b); }

    uint ask(const QString &mode, const QDBusObjectPath &handle, const QString &app, const QString &title, const QVariantMap &o) {
        setDelayedReply(true);
        const QDBusMessage call = message();
        const QDBusConnection bus = connection();
        ++m_open;
        m_idle.stop();
        // Extra questions some apps put in the window (like a text encoding) are rare: leave those to gtk.
        if (o.contains("choices")) { elsewhere(call, bus); return 2; }

        const QList<Filter> filters = qdbus_cast<QList<Filter>>(o.value("filters"));
        const Filter now = qdbus_cast<Filter>(o.value("current_filter"));
        QJsonArray list, names;
        int chosen = 0;
        for (int i = 0; i < filters.size(); ++i) {
            QJsonArray rules;
            for (const Rule &r : filters[i].rules) rules << QJsonObject{{"mime", r.kind == 1}, {"pattern", r.pattern}};
            list << QJsonObject{{"name", filters[i].name}, {"rules", rules}};
            if (o.contains("current_filter") && filters[i].name == now.name) chosen = i;
        }
        for (const QByteArray &n : qdbus_cast<QList<QByteArray>>(o.value("files"))) names << bytes(n);
        const QJsonObject ask{{"mode", mode == "open" && o.value("directory").toBool() ? "folder" : mode}, {"multiple", o.value("multiple").toBool()}, {"title", title}, {"app", app}, {"accept", o.value("accept_label").toString()},
                              {"folder", bytes(o.value("current_folder"))}, {"file", bytes(o.value("current_file"))}, {"name", o.value("current_name").toString()}, {"filters", list}, {"filter", chosen}, {"names", names}};

        auto *p = new QProcess(this);
        new Request(p);
        QDBusConnection(bus).registerObject(handle.path(), p->findChild<Request *>(), QDBusConnection::ExportScriptableSlots);
        p->setProcessChannelMode(QProcess::ForwardedErrorChannel);
        auto done = [=, this, answered = QSharedPointer<bool>::create(false)](bool failed) {
            if (*answered) return;
            const QByteArray line = p->canReadLine() ? p->readLine() : QByteArray();
            if (line.isEmpty() && p->state() != QProcess::NotRunning) return;
            *answered = true;
            QDBusConnection(bus).unregisterObject(handle.path());
            if (line.isEmpty() && failed) { elsewhere(call, bus); return; }
            const QJsonObject r = QJsonDocument::fromJson(line).object();
            QVariantMap out;
            const QStringList uris = r["uris"].toVariant().toStringList();
            if (uris.size()) {
                out["uris"] = uris;
                if (mode == "open") out["writable"] = true;
                const int f = r["filter"].toInt(-1);
                if (f >= 0 && f < filters.size()) out["current_filter"] = QVariant::fromValue(filters[f]);
            }
            bus.send(call.createReply({uris.isEmpty() ? 1u : 0u, out}));
            closed();
        };
        connect(p, &QProcess::readyReadStandardOutput, this, [done] { done(false); });
        // 15 is our own Close(), so that is a plain "cancelled".
        connect(p, &QProcess::finished, this, [=](int code, QProcess::ExitStatus s) { done(s == QProcess::CrashExit ? code != 15 : code != 0); p->deleteLater(); });
        connect(p, &QProcess::errorOccurred, this, [=](QProcess::ProcessError e) { if (e == QProcess::FailedToStart) { done(true); p->deleteLater(); } });
        p->start(qEnvironmentVariable("FILES_PICKER", QCoreApplication::applicationFilePath()), {"--pick"});
        p->write(QJsonDocument(ask).toJson(QJsonDocument::Compact));
        p->closeWriteChannel();
        return 2;
    }

    void elsewhere(const QDBusMessage &call, const QDBusConnection &bus) {
        QDBusMessage m = QDBusMessage::createMethodCall("org.freedesktop.impl.portal.desktop.gtk", call.path(), call.interface(), call.member());
        m.setArguments(call.arguments());
        auto *w = new QDBusPendingCallWatcher(bus.asyncCall(m, INT_MAX), this);
        connect(w, &QDBusPendingCallWatcher::finished, this, [=, this] {
            w->deleteLater();
            const QDBusMessage r = w->reply();
            bus.send(r.type() == QDBusMessage::ReplyMessage ? call.createReply(r.arguments()) : call.createErrorReply(r.errorName(), r.errorMessage()));
            closed();
        });
    }
    void closed() { if (--m_open == 0) m_idle.start(); }

    int m_open = 0;
    QTimer m_idle;
};
