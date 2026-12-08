#pragma once
#include "section.h"
#include <QProcess>

// Speakers, microphones and what each app is playing, through pactl.
class Sound : public Section {
    Q_OBJECT
public:
    Sound();
    void refresh() override;
    Q_INVOKABLE void setVolume(int percent);
    Q_INVOKABLE void setMuted(bool on);
    Q_INVOKABLE void setBalance(int balance);
    Q_INVOKABLE void setOutput(const QString &name);
    Q_INVOKABLE void setMicVolume(int percent);
    Q_INVOKABLE void setMicMuted(bool on);
    Q_INVOKABLE void setInput(const QString &name);
    Q_INVOKABLE void setAppVolume(int id, int percent);
    Q_INVOKABLE void setAppMuted(int id, bool on);
    Q_INVOKABLE void setProfile(const QString &card, const QString &profile);
    Q_INVOKABLE void test();

    static QVariantList parseDevices(const QByteArray &json, bool sources);
    static QVariantList parseApps(const QByteArray &json);
    static QVariantList parseCards(const QByteArray &json);

protected:
    void activated() override;
    void deactivated() override;

private:
    void combine();
    QVariantList m_outputs, m_inputs;
    QString m_output, m_input;
    QProcess m_events;
    QTimer m_soon;
};
