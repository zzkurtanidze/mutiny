#pragma once
#include "section.h"

// What this computer is, and whether there is an update.
class About : public Section {
    Q_OBJECT
public:
    About() = default;
    void refresh() override;
    Q_INVOKABLE void rename(const QString &name);
    Q_INVOKABLE void update();
    Q_INVOKABLE QString summary() const;
    static QString cpu(const QString &cpuinfo);
    static QString size(double bytes);

protected:
    void activated() override;
};

// Date, time, language and formats.
class Clock : public Section {
    Q_OBJECT
public:
    Clock() = default;
    void refresh() override;
    Q_INVOKABLE void setZone(const QString &zone);
    Q_INVOKABLE void setAutomatic(bool on);
    Q_INVOKABLE void setLanguage(const QString &code);
    Q_INVOKABLE void setLocale(const QString &locale);
    Q_INVOKABLE void set24(bool on);
    static QVariantMap parseTime(const QString &timedatectlShow);
    static QVariantList parseLanguages(const QString &out);
    // 1 for a 24 hour bar clock, 0 for 12 hour, -1 when there is no clock to tell.
    static int clock24(const QByteArray &shellJson);

protected:
    void activated() override;
};

// The person at the keyboard, their accounts, and what the computer shares.
class People : public Section {
    Q_OBJECT
public:
    People() = default;
    void refresh() override;
    Q_INVOKABLE void setName(const QString &name);
    Q_INVOKABLE void password();
    Q_INVOKABLE void setGit(const QString &key, const QString &value);
    Q_INVOKABLE void github();
    Q_INVOKABLE void setRemoteLogin(bool on);
    Q_INVOKABLE void localsend();
    Q_INVOKABLE void install(const QString &what);
};

// Locking, the firewall, what is remembered, and notifications.
class Privacy : public Section {
    Q_OBJECT
public:
    Privacy() : Section(4000) {}
    void refresh() override;
    Q_INVOKABLE void lockNow();
    Q_INVOKABLE void setFirewall(bool on);
    Q_INVOKABLE void setCrashReports(bool on);
    Q_INVOKABLE void setQuiet(bool on);
    Q_INVOKABLE void testNotification();
    Q_INVOKABLE void notifications(const QString &what);
    Q_INVOKABLE void clearClipboard();
    Q_INVOKABLE void clearRecent();
    Q_INVOKABLE void emptyTrash();
    Q_INVOKABLE void setup(const QString &what);
    static QStringList recording(const QByteArray &sourceOutputsJson);
};

// Printers, through CUPS.
class Printers : public Section {
    Q_OBJECT
public:
    Printers() : Section(5000) {}
    void refresh() override;
    Q_INVOKABLE void setDefault(const QString &name);
    Q_INVOKABLE void test(const QString &name);
    Q_INVOKABLE void remove(const QString &name);
    Q_INVOKABLE void add(const QString &name, const QString &address);
    Q_INVOKABLE void cancelJobs(const QString &name);
    static QVariantList parse(const QString &all, const QString &states, const QString &devices, const QString &defaultLine);

private:
    QString m_all, m_states, m_devices, m_default;
    void combine();
};
