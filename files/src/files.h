#pragma once
#include <QAbstractListModel>
#include <QFileInfo>
#include <QFileSystemWatcher>
#include <QProcess>
#include <QQueue>
#include <QSet>
#include <QTemporaryDir>
#include <QTimer>
#include <QUrl>
#include <QVariantMap>

class Theme;

// One folder, and everything that can be done in it. Deleting only moves to the trash,
// nothing is ever overwritten, and the last actions can be undone.
class Files : public QAbstractListModel {
    Q_OBJECT
    Q_PROPERTY(QString path READ path NOTIFY changed)
    Q_PROPERTY(QString title READ title NOTIFY changed)
    Q_PROPERTY(int count READ count NOTIFY changed)
    Q_PROPERTY(int current READ current WRITE setCurrent NOTIFY currentChanged)
    Q_PROPERTY(QString filter READ filter WRITE setFilter NOTIFY changed)
    Q_PROPERTY(QString found READ found NOTIFY changed)
    Q_PROPERTY(QString order READ order NOTIFY changed)
    Q_PROPERTY(bool hidden READ hidden NOTIFY changed)
    Q_PROPERTY(int marks READ marks NOTIFY changed)
    Q_PROPERTY(QString busy READ busy NOTIFY changed)
    Q_PROPERTY(QVariantList places READ places NOTIFY changed)
    Q_PROPERTY(double progress READ progress NOTIFY progressed)
    Q_PROPERTY(QVariantMap pick READ pick NOTIFY changed)
    Q_PROPERTY(bool inTrash READ inTrash NOTIFY changed)
    Q_PROPERTY(QVariantList beside READ beside NOTIFY changed)
public:
    enum Role { Name = Qt::UserRole + 1, Path, Dir, Size, Date, Kind, Marked, Cut };
    explicit Files(QObject *parent = nullptr);
    ~Files() override;

    int rowCount(const QModelIndex & = {}) const override { return m_rows.size(); }
    QVariant data(const QModelIndex &i, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    QString path() const { return m_path; }
    QString title() const;
    int count() const { return m_rows.size(); }
    int current() const { return m_current; }
    void setCurrent(int row);
    QString filter() const { return m_filter; }
    void setFilter(const QString &f);
    QString found() const { return m_found; }
    QString order() const { return m_sort; }
    bool hidden() const { return m_hidden; }
    int marks() const { return m_marks.size(); }
    QString busy() const { return m_busy; }
    QVariantList places() const;
    // The column before this one: the folder around it, or the places when at home.
    QVariantList beside() const;
    Q_INVOKABLE QVariantList inside(const QString &path) const;

    Theme *theme = nullptr;
    double progress() const { return m_progress; }
    QVariantMap pick() const { return m_pick; }
    bool inTrash() const;

    // Being another app's "choose a file" window.
    bool startPick(const QVariantMap &ask);
    Q_INVOKABLE void nextFilter();
    Q_INVOKABLE bool choose(const QString &name, bool replace); // false: not yet, or asks to replace
    Q_INVOKABLE void cancel();

    Q_INVOKABLE void gather();                       // folders to jump to
    Q_INVOKABLE QVariantList jump(const QString &text) const;
    Q_INVOKABLE QVariantList apps(const QString &text);
    Q_INVOKABLE void openWith(const QString &app, bool always);
    Q_INVOKABLE void zip();
    Q_INVOKABLE void unzip();
    Q_INVOKABLE void putBack();
    Q_INVOKABLE void emptyTrash();
    Q_INVOKABLE void eject();

    Q_INVOKABLE bool go(const QString &path, const QString &select = {});
    Q_INVOKABLE void up();
    Q_INVOKABLE void back();
    Q_INVOKABLE void open();
    Q_INVOKABLE void mark();
    Q_INVOKABLE void markAll();
    Q_INVOKABLE void clearMarks();
    Q_INVOKABLE void copy(bool cut);
    Q_INVOKABLE void paste();
    Q_INVOKABLE void drop(const QList<QUrl> &urls);
    Q_INVOKABLE void trash();
    Q_INVOKABLE bool rename(const QString &name);
    Q_INVOKABLE bool make(const QString &name, bool folder);
    Q_INVOKABLE void undo();
    Q_INVOKABLE void find(const QString &text);
    Q_INVOKABLE void nextSort();
    Q_INVOKABLE void toggleHidden();
    Q_INVOKABLE void terminal();
    Q_INVOKABLE void copyPath();
    Q_INVOKABLE QString uris(int row) const;
    Q_INVOKABLE QString currentPath() const { return m_rows.value(m_current).path; }
    Q_INVOKABLE bool isDir() const { return m_current < m_rows.size() && m_rows[m_current].dir; }
    Q_INVOKABLE QString currentName() const { return m_rows.value(m_current).name; }
    // What to show for a file. Pictures of videos and pdf pages follow with pictured().
    Q_INVOKABLE QVariantMap look(const QString &path, bool big, int width);
    Q_INVOKABLE void picture(const QString &path, int page);

signals:
    void progressed();
    void replaceAsked(const QString &name);
    void dressed(const QString &path, bool big, const QString &html);
    void listed();
    void finished();
    void changed();
    void currentChanged();
    void said(const QString &text);
    void pictured(const QString &path, int page, const QUrl &url);

private:
    struct Row { QString name, path, kind, target; bool dir; qint64 size; qint64 time; };
    struct Step { QString what, from, to; };          // what: move, copy, trash, make
    struct Job { QString what, from, to; int group; };
    void load(const QString &select = {});
    QList<Row> read(const QString &path, const QString &filter) const;
    void show(QList<Row> rows, const QString &select);
    Row rowFor(const QFileInfo &f, const QString &name) const;
    QStringList targets() const;
    void transfer(const QStringList &from, bool cut);
    void next();
    void start();
    void measure(const Job &j);
    void visit(const QString &path);
    void dress(const QString &path, bool big, const QString &program, const QStringList &args);
    void toPdf(const QString &path);
    void answer(const QStringList &paths);
    bool fits(const QFileInfo &f) const;
    void remember(const Step &s, int group);
    QString freeName(const QString &folder, const QString &name) const;
    void say(const QString &t) { emit said(t); }

    QList<Row> m_rows;
    QString m_path, m_filter, m_found, m_sort = "name", m_busy;
    QStringList m_history;
    QSet<QString> m_marks, m_cut, m_reserved, m_drawing;
    bool m_hidden = false;
    int m_current = 0, m_group = 0, m_failed = 0, m_done = 0;
    QQueue<Job> m_jobs;
    QList<QPair<int, QList<Step>>> m_undo;
    QProcess *m_work = nullptr, *m_search = nullptr;
    QFileSystemWatcher m_watcher;
    QTimer m_settle;
    QTemporaryDir m_temp;
    double m_progress = -1;
    qint64 m_total = 0;
    QTimer m_meter;
    QVariantMap m_pick;
    int m_kind = 0, m_made = 0;
    QStringList m_folders;
    QHash<QString, QPair<int, qint64>> m_visits;
    QHash<QString, QString> m_pdfs;
    QProcess *m_gather = nullptr, *m_office = nullptr;
    QFileSystemWatcher m_drives;
};
