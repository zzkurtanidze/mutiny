#pragma once
#include <QObject>
#include <QTimer>
#include <QVariantMap>
#include <functional>

// One area of the system (network, sound, …): what is true right now, as a
// map the pages read, and the things that can be done to it.
class Section : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantMap s READ s NOTIFY changed)
    Q_PROPERTY(bool active READ active WRITE setActive NOTIFY activeChanged)
public:
    explicit Section(int everyMs = 0, QObject *parent = nullptr);
    QVariantMap s() const { return m_s; }
    bool active() const { return m_active; }
    void setActive(bool on);
    Q_INVOKABLE virtual void refresh() {}

    using Done = std::function<void(int code, const QString &out, const QString &err)>;
    // Runs a tool without blocking the window. A tool that is missing or
    // hangs ends with code -1 and the reason as its error text.
    static void run(QObject *owner, const QString &program, const QStringList &args, Done done = {}, int timeoutMs = 20000,
                    const QByteArray &input = {});
    static void detached(const QString &program, const QStringList &args);
    static QString read(const QString &path);
    static bool write(const QString &path, const QByteArray &data);
    static QString home();
    static bool has(const QString &program);
    static QString reason(const QString &out, const QString &err);
    // "a:b\:c" is two fields: nmcli's terse output escapes its separator.
    static QStringList fields(const QString &line);
    // Changes ~/.config/omarchy/shell.json with a jq filter, keeping the rest as it is.
    void shellEdit(const QString &filter, std::function<void()> then = {});
    static QString json(const QVariant &value);

signals:
    void changed();
    void activeChanged();
    void said(const QString &text);

protected:
    void run(const QString &program, const QStringList &args, Done done = {}, int timeoutMs = 20000) {
        run(this, program, args, std::move(done), timeoutMs);
    }
    // Does something, says so when it fails, and looks at the state again.
    void act(const QString &program, const QStringList &args, const QString &failed = {}, std::function<void()> then = {},
             int timeoutMs = 30000);
    void put(const QString &key, const QVariant &value);
    // A step-by-step helper that needs typing opens in a small terminal.
    void terminal(const QString &command);
    virtual void activated() {}
    virtual void deactivated() {}
    QVariantMap m_s;

private:
    bool m_active = false;
    QTimer m_poll, m_emit;
};
