#include "render.h"
#include <QImageReader>
#include <QRegularExpression>
#include <QTextBlock>
#include <QTextDocument>
#include <QTextDocumentFragment>
#include <QTextList>
#include <QTextTable>
#include <QUrl>

static const char *MONO = "JetBrainsMono Nerd Font";

// Qt does not draw html inside markdown, so tags go and their text stays. Pictures from
// the internet become their description: a preview must not call home.
static QString tidy(QString t) {
    static const QRegularExpression front("\\A---\\n.*?\\n---\\n", QRegularExpression::DotMatchesEverythingOption), note("<!--.*?-->", QRegularExpression::DotMatchesEverythingOption),
        tag("</?[A-Za-z][A-Za-z0-9-]*(\\s[^>]*)?/?>"), far("!\\[([^\\]]*)\\]\\(\\s*<?(?:https?:)?//[^)]*\\)"), fence("^\\s*(```|~~~)");
    t.replace("\r\n", "\n");
    t.remove(front);
    QStringList out;
    bool code = false;
    for (QString line : t.split('\n')) {
        if (fence.match(line).hasMatch()) code = !code;
        else if (!code && !line.startsWith("    ")) {
            QStringList part = line.split('`');
            for (int i = 0; i < part.size(); i += 2) part[i].remove(note).replace(far, "\\1").remove(tag);
            line = part.join('`');
        }
        out << line;
    }
    return out.join('\n');
}

static bool same(const QTextBlock &b) { return b.isValid() && (b.blockFormat().hasProperty(QTextFormat::BlockCodeFence) || b.blockFormat().hasProperty(QTextFormat::BlockCodeLanguage)); }

QString Render::markdown(const QString &text, const QString &folder, const Look &l) {
    QTextDocument d;
    QFont f("Inter");
    f.setPixelSize(l.size);
    d.setDefaultFont(f);
    d.setMarkdown(tidy(text), QTextDocument::MarkdownFeatures(QTextDocument::MarkdownDialectGitHub) | QTextDocument::MarkdownNoHTML);
    QTextCursor c(&d);
    for (QTextBlock b = d.begin(); b.isValid(); b = b.next()) {
        QTextBlockFormat bf = b.blockFormat();
        const bool code = bf.hasProperty(QTextFormat::BlockCodeFence) || bf.hasProperty(QTextFormat::BlockCodeLanguage) || bf.nonBreakableLines();
        const bool quote = bf.intProperty(QTextFormat::BlockQuoteLevel) > 0;
        const int head = bf.headingLevel();
        struct Change { int at, length; QTextCharFormat format; };
        QList<Change> changes;
        for (auto i = b.begin(); !i.atEnd(); ++i) {
            const QTextFragment part = i.fragment();
            QTextCharFormat cf = part.charFormat();
            if (cf.isImageFormat()) {
                QTextImageFormat im = cf.toImageFormat();
                const QUrl u = QUrl::fromLocalFile(folder + '/').resolved(QUrl(im.name()));
                const QSize s = u.isLocalFile() ? QImageReader(u.toLocalFile()).size() : QSize();
                im.setName(s.isValid() ? u.toString() : QString());
                if (s.width() > l.width) { im.setWidth(l.width); im.setHeight(double(l.width) * s.height() / s.width()); }
                changes << Change{part.position(), part.length(), im};
                continue;
            }
            const bool mono = code || cf.fontFixedPitch();
            cf.clearProperty(QTextFormat::FontSizeAdjustment);
            cf.setForeground(cf.isAnchor() ? l.accent : quote ? l.dim : l.ink);
            cf.setFontUnderline(false);
            cf.setFontFamilies({mono ? MONO : "Inter"});
            static const double scale[] = {1, 1.75, 1.4, 1.2, 1.05, 1, 1};
            cf.setProperty(QTextFormat::FontPixelSize, qRound(l.size * (mono ? 0.92 : scale[qBound(0, head, 6)])));
            c.setPosition(part.position());
            if (c.currentTable() && c.currentTable()->cellAt(c).row() == 0) cf.setFontWeight(QFont::DemiBold);
            if (head) cf.setFontWeight(QFont::DemiBold);
            if (mono) cf.setBackground(l.raised);
            changes << Change{part.position(), part.length(), cf};
        }
        for (const Change &x : std::as_const(changes)) {
            c.setPosition(x.at);
            c.setPosition(x.at + x.length, QTextCursor::KeepAnchor);
            c.setCharFormat(x.format);
        }
        c.setPosition(b.position());
        if (code) { bf.setBackground(l.raised); bf.setLeftMargin(0); bf.setTopMargin(0); bf.setBottomMargin(same(b.next()) ? 0 : l.size * 0.9); bf.setNonBreakableLines(false); }
        else if (!c.currentTable()) { bf.setTopMargin(head && b.blockNumber() ? l.size * 1.1 : 0); bf.setBottomMargin(b.textList() && b.next().textList() ? l.size * 0.25 : l.size * 0.65); bf.setLineHeight(head ? 110 : 135, QTextBlockFormat::ProportionalHeight); }
        c.setBlockFormat(bf);
        if (QTextTable *t = c.currentTable()) {
            QTextTableFormat tf = t->format();
            tf.setBorder(1); tf.setBorderCollapse(true); tf.setBorderBrush(l.raised.lighter(160)); tf.setBorderStyle(QTextFrameFormat::BorderStyle_Solid);
            tf.setCellPadding(l.size * 0.45); tf.setCellSpacing(0); tf.setTopMargin(l.size * 0.3); tf.setBottomMargin(l.size);
            t->setFormat(tf);
        }
    }
    return d.toHtml();
}

QString Render::table(const QString &text, QChar between, const Look &l) {
    QList<QStringList> rows;
    QStringList row;
    QString cell;
    bool quoted = false;
    for (int i = 0; i < text.size() && rows.size() < 200; ++i) {
        const QChar c = text[i];
        if (quoted) {
            if (c != '"') cell += c;
            else if (i + 1 < text.size() && text[i + 1] == '"') { cell += c; ++i; }
            else quoted = false;
        } else if (c == '"' && cell.isEmpty()) quoted = true;
        else if (c == between || c == '\n') {
            row << cell.trimmed();
            cell.clear();
            if (c == '\n') { if (row.size() > 1 || !row[0].isEmpty()) rows << row; row.clear(); }
        } else cell += c;
    }
    if (rows.size() < 200 && (!cell.isEmpty() || !row.isEmpty())) rows << (row << cell.trimmed());
    QString out = QString("<table cellspacing=0 cellpadding=%1 border=1 style='border-collapse:collapse;border-style:solid;border-color:%2;font-family:Inter;font-size:%3px;color:%4'>").arg(qRound(l.size * 0.45)).arg(l.raised.lighter(160).name()).arg(l.size - 1).arg(l.ink.name());
    for (int r = 0; r < rows.size(); ++r) {
        out += "<tr>";
        for (const QString &x : rows[r].mid(0, 20)) {
            const QString t = x.left(200).toHtmlEscaped();
            out += r ? "<td>" + t + "</td>" : "<td><span style='font-weight:600'>" + t + "</span></td>";
        }
        out += "</tr>";
    }
    return out + "</table>";
}

QString Render::colored(const QByteArray &ansi, const Look &l) {
    // Calm colors that sit with the theme.
    const QHash<int, QString> map{{31, "#d79a94"}, {32, l.accent.name()}, {33, "#d8d3a4"}, {34, "#93bccb"}, {35, "#a8cdbd"}, {36, "#8fc7c0"}, {90, l.dim.name()}, {91, "#c9cfae"}};
    QString out, color;
    const QString s = QString::fromUtf8(ansi);
    auto put = [&](const QString &t) {
        if (t.isEmpty()) return;
        const QString e = t.toHtmlEscaped();
        out += color.isEmpty() ? e : "<span style='color:" + color + "'>" + e + "</span>";
    };
    QString run;
    for (int i = 0; i < s.size(); ++i) {
        if (s[i] == QChar(27) && i + 1 < s.size() && s[i + 1] == '[') {
            int j = i + 2;
            while (j < s.size() && !s[j].isLetter()) ++j;
            if (j < s.size() && s[j] == 'm') {
                put(run);
                run.clear();
                const QString how = s.mid(i + 2, j - i - 2);
                if (how.startsWith("38;5;")) color = how.mid(5) == "8" ? l.dim.name() : "#d8d3a4";
                else for (const QString &n : how.split(';')) {
                    if (n.toInt() == 0 || n.toInt() == 39 || n.toInt() == 37) color.clear();
                    else if (map.contains(n.toInt())) color = map[n.toInt()];
                }
            }
            i = j;
        } else if (s[i] == '\n' || s[i] == '\t' || s[i] >= ' ') run += s[i];
    }
    put(run);
    return QString("<pre style='margin:0;white-space:pre-wrap;font-family:\"%1\";font-size:%2px;color:%3'>").arg(MONO).arg(l.size).arg(l.ink.name()) + out + "</pre>";
}
