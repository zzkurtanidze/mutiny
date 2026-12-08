#pragma once
#include <QObject>
#include <QVariantMap>
#include <functional>

// Hyprland's options: read as they are now, changed live, and kept for the
// next login in ~/.config/hypr/settings.lua, which hyprland.lua loads last.
namespace Hypr {
using Result = std::function<void(const QString &error)>;

void read(QObject *owner, const QStringList &options, std::function<void(const QVariantMap &)> done);
void set(QObject *owner, const QString &option, const QVariant &value, Result done = {});
void eval(QObject *owner, const QString &lua, Result done = {});

// What the app has changed so far. Keys with an @ are not plain options.
QVariantMap saved();
void keep(const QString &key, const QVariant &value);
// Gives options starting with these prefixes back to the rest of the config.
void forget(const QStringList &prefixes);
void flush();

QVariantMap parse(const QString &batch);
QString value(const QVariant &v);
QString nested(const QString &option, const QVariant &v);
QString file(const QVariantMap &saved);
// hyprland.lua with the line that loads settings.lua, or nothing if it is there.
QString hook(const QString &hyprlandLua);
}
