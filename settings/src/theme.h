#pragma once
#include <QColor>
#include <QFileSystemWatcher>
#include <QObject>
#include <QTimer>

// The colors of the current Omarchy theme, followed live.
class Theme : public QObject {
    Q_OBJECT
    Q_PROPERTY(QColor accent MEMBER accent NOTIFY changed)
    Q_PROPERTY(QColor background MEMBER background NOTIFY changed)
    Q_PROPERTY(QColor raised MEMBER raised NOTIFY changed)
    Q_PROPERTY(QColor selection MEMBER selection NOTIFY changed)
    Q_PROPERTY(QColor foreground MEMBER foreground NOTIFY changed)
    Q_PROPERTY(QColor dim MEMBER dim NOTIFY changed)
    Q_PROPERTY(QColor red MEMBER red NOTIFY changed)
    Q_PROPERTY(int radius MEMBER radius NOTIFY changed)
public:
    explicit Theme(const QString &directory = {}, QObject *parent = nullptr);
    QColor accent = "#9ccfa0", background = "#0f1110", raised = "#181b19", selection = "#243228",
           foreground = "#d4d8d2", dim = "#8a928a", red = "#b8908f";
    int radius = 12;
signals:
    void changed();
private:
    void reload();
    QString m_dir;
    QFileSystemWatcher m_watcher;
    QTimer m_debounce;
};
