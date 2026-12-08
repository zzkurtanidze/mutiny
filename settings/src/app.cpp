// The window's own helpers, apart from any one part of the system.
#include <QClipboard>
#include <QDBusConnection>
#include <QDBusInterface>
#include <QDBusMessage>
#include <QGuiApplication>
#include <QRandomGenerator>
#include <QUrl>
#include "app.h"
#include "section.h"

App::App(const QString &page, QObject *parent) : QObject(parent), m_page(page) {}

bool App::alone() {
    auto bus = QDBusConnection::sessionBus();
    if (!bus.isConnected()) return true;
    if (bus.registerService("local.settings")) {
        bus.registerObject("/", this, QDBusConnection::ExportScriptableSlots);
        return true;
    }
    QDBusInterface("local.settings", "/", "local.settings", bus).call("show", m_page);
    return false;
}

void App::show(const QString &page) {
    m_page = page;
    emit asked();
    // A window may not raise itself on Wayland; the compositor is asked to.
    if (Section::has("omarchy-hyprland-focus-app")) Section::detached("omarchy-hyprland-focus-app", {"local.settings"});
    else Section::detached("hyprctl", {"dispatch", "focuswindow", "class:^local\\.settings$"});
}

void App::copy(const QString &text) {
    QGuiApplication::clipboard()->setText(text);
    emit said("copied");
}

void App::open(const QString &target) { Section::detached("xdg-open", {target}); }

// The desktop's own file picker, asked for over D-Bus so it matches every other app.
void App::pick(const QString &title, const QString &what) {
    auto bus = QDBusConnection::sessionBus();
    if (!bus.isConnected()) { emit said("no file picker on this desktop"); return; }
    const QString token = "settings" + QString::number(QRandomGenerator::global()->generate());
    if (!m_request.isEmpty()) bus.disconnect("org.freedesktop.portal.Desktop", m_request, "org.freedesktop.portal.Request", "Response", this, SLOT(answered(uint, QVariantMap)));
    m_request = "/org/freedesktop/portal/desktop/request/" + bus.baseService().mid(1).replace('.', '_') + "/" + token;
    m_what = what;
    bus.connect("org.freedesktop.portal.Desktop", m_request, "org.freedesktop.portal.Request", "Response", this, SLOT(answered(uint, QVariantMap)));
    auto call = QDBusMessage::createMethodCall("org.freedesktop.portal.Desktop", "/org/freedesktop/portal/desktop", "org.freedesktop.portal.FileChooser", "OpenFile");
    call << QString() << title << QVariantMap{{"handle_token", token}};
    bus.asyncCall(call);
}

void App::answered(uint response, const QVariantMap &results) {
    const QStringList uris = results.value("uris").toStringList();
    if (response == 0 && !uris.isEmpty()) emit picked(m_what, QUrl(uris.first()).toLocalFile());
}
