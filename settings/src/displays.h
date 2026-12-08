#pragma once
#include "section.h"

// Screens, brightness and night light. Screen rules are saved the same way
// the displays panel saves them, so the two always agree.
class Displays : public Section {
    Q_OBJECT
public:
    Displays();
    void refresh() override;
    // what: resolution, rate, scale, transform, vrr, disabled, position, mirror
    Q_INVOKABLE void change(const QString &output, const QVariantMap &what);
    Q_INVOKABLE void place(const QString &output, const QString &side, const QString &of);
    Q_INVOKABLE void keep();
    Q_INVOKABLE void revert();
    Q_INVOKABLE void setBrightness(int percent);
    Q_INVOKABLE void setNight(bool on);
    Q_INVOKABLE void setWarmth(int kelvin);
    Q_INVOKABLE void setSchedule(bool on, const QString &from, const QString &to);

    static QVariantList parseMonitors(const QByteArray &json);
    static QVariantMap ruleFor(const QVariantMap &monitor);
    static QString rule(const QVariantMap &rule, bool live);
    static QString block(const QString &monitorsLua, const QVariantMap &rules);
    static QString sunset(bool scheduled, const QString &from, const QString &to, int kelvin);

private:
    QVariantMap monitor(const QString &output) const;
    QVariantMap rules() const;
    void save(const QVariantMap &rule);
    void apply(const QVariantMap &rule, std::function<void(bool)> done);
    QVariantMap m_previous, m_waiting;
    QTimer m_countdown;
};
