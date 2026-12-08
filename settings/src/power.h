#pragma once
#include "section.h"

// Battery, power mode, and when the screen locks.
class Power : public Section {
    Q_OBJECT
public:
    Power() : Section(5000) {}
    void refresh() override;
    // source is "ac" or "battery"
    Q_INVOKABLE void setProfile(const QString &source, const QString &profile);
    Q_INVOKABLE void setLock(int seconds);
    Q_INVOKABLE void setScreensaver(int seconds);
    Q_INVOKABLE void setStayAwake(bool on);
    Q_INVOKABLE void setSuspend(bool offered);

    static QVariantMap parseBattery(const QString &upowerDump);
    static QStringList parseProfiles(const QString &out, QString *current);
};
