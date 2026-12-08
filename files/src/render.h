#pragma once
#include <QColor>
#include <QString>

// Turns files into what they are meant to look like, as rich text for the previews.
namespace Render {
struct Look { QColor ink, dim, accent, raised; int size; int width; };
QString markdown(const QString &text, const QString &folder, const Look &l);
QString table(const QString &text, QChar between, const Look &l);
QString colored(const QByteArray &ansi, const Look &l); // what bat prints
}
