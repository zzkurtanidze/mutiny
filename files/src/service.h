#pragma once
#include <QCoreApplication>
#include <QDBusConnection>
#include <QFileInfo>
#include <QProcess>
#include <QTimer>
#include <QUrl>

// What browsers and other apps call for "show in folder". Started on demand, gone soon after.
class Service : public QObject {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.FileManager1")
public:
    bool start() {
        m_idle.setSingleShot(true);
        connect(&m_idle, &QTimer::timeout, qApp, &QCoreApplication::quit);
        m_idle.start(10000);
        auto bus = QDBusConnection::sessionBus();
        return bus.registerObject("/org/freedesktop/FileManager1", this, QDBusConnection::ExportScriptableSlots) && bus.registerService("org.freedesktop.FileManager1");
    }
public slots:
    Q_SCRIPTABLE void ShowFolders(const QStringList &uris, const QString &) { show(uris, false); }
    Q_SCRIPTABLE void ShowItems(const QStringList &uris, const QString &) { show(uris, true); }
    Q_SCRIPTABLE void ShowItemProperties(const QStringList &uris, const QString &) { show(uris, true); }
private:
    // One window per folder, and never a flood of them.
    void show(const QStringList &uris, bool item) {
        m_idle.start(10000);
        QStringList seen;
        for (const QString &u : uris) {
            const QString path = QUrl(u).toLocalFile(), in = item ? QFileInfo(path).absolutePath() : path;
            if (path.isEmpty() || seen.contains(in) || seen.size() == 5) continue;
            seen << in;
            QProcess p;
            QProcessEnvironment env = QProcessEnvironment::systemEnvironment();
            env.remove("QT_QPA_PLATFORM");
            p.setProcessEnvironment(env);
            p.setProgram("systemd-run"); // its own unit, so it outlives this service
            p.setArguments({"--user", "--quiet", "--collect", "--", qEnvironmentVariable("FILES_BIN", QCoreApplication::applicationFilePath()), item ? "--select" : "--", path});
            p.startDetached();
        }
    }
    QTimer m_idle;
};
