#pragma once
#include "section.h"
#include <QProcess>

// Bluetooth, through bluetoothctl and Omarchy's own on/off switch.
class Bluetooth : public Section {
    Q_OBJECT
public:
    Bluetooth();
    void refresh() override;
    Q_INVOKABLE void setOn(bool on);
    Q_INVOKABLE void setDiscoverable(bool on);
    // pair, connect, disconnect or forget
    Q_INVOKABLE void device(const QString &what, const QString &address);

    static QVariantMap parseShow(const QString &out);
    static QVariantList parseDevices(const QString &out);
    static QVariantMap parseInfo(const QString &out);

protected:
    void activated() override;
    void deactivated() override;

private:
    void look();
    QProcess m_scan;
    QTimer m_again;
    QVariantMap m_info;
};
