#pragma once
#include "section.h"

// Wi-Fi, cables, VPNs and DNS, through NetworkManager's nmcli.
class Network : public Section {
    Q_OBJECT
public:
    Network();
    void refresh() override;
    Q_INVOKABLE void setWifi(bool on);
    Q_INVOKABLE void setAirplane(bool on);
    Q_INVOKABLE void join(const QString &ssid, const QString &password = {}, bool hidden = false);
    Q_INVOKABLE void leave();
    Q_INVOKABLE void forget(const QString &uuid);
    Q_INVOKABLE void setAuto(const QString &uuid, bool on);
    Q_INVOKABLE void reveal(const QString &uuid);
    Q_INVOKABLE void setVpn(const QString &uuid, bool on);
    Q_INVOKABLE void importVpn(const QString &file);
    Q_INVOKABLE void setDns(const QString &provider);
    Q_INVOKABLE void setBand(const QString &band);
    Q_INVOKABLE void scan();

    static QVariantList parseWifi(const QString &out);
    static QVariantList parseDevices(const QString &out);
    static QVariantList parseSaved(const QString &out);
    static QVariantMap parseDetails(const QString &out);
    static QString band(int mhz);

protected:
    void activated() override;
    void deactivated() override;

private:
    void combine();
    void extras();
    QVariantList m_networks, m_devices, m_saved;
    QVariantMap m_details;
    QTimer m_scan;
};
