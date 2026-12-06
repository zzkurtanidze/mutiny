#include "editor.h"
#include <QCursor>
#include <QFontMetricsF>
#include <QPainter>
#include <QPainterPath>
#include <QPainterPathStroker>
#include <QQuickWindow>
#include <cmath>

namespace {
// Named apart from QQuickItem's own Left, Top, Right and Bottom, which would win inside the class.
enum { EdgeLeft = 1, EdgeTop = 2, EdgeRight = 4, EdgeBottom = 8 };

QFont markFont(qreal pixels) {
    QFont f("Inter");
    f.setPixelSize(qMax(1, qRound(pixels)));
    f.setWeight(QFont::DemiBold);
    return f;
}
bool isArea(const QString &t) { return t == "rect" || t == "box" || t == "circle" || t == "pixelate" || t == "blur" || t == "invert"; }
QColor readable(const QColor &c) { return c.lightnessF() > 0.5 || c.greenF() > 0.7 ? QColor("#0b0c0b") : QColor("#ffffff"); }
}

Editor::Editor(QQuickItem *parent) : QQuickPaintedItem(parent) {
    setAcceptedMouseButtons(Qt::LeftButton | Qt::RightButton);
    setAcceptHoverEvents(true);
    setOpaquePainting(false);
    setCursor(Qt::CrossCursor);
}

void Editor::setImage(const QImage &image, bool file) {
    m_image = image.convertToFormat(QImage::Format_RGB32);
    if (file && image.hasAlphaChannel()) m_image = image.convertToFormat(QImage::Format_ARGB32_Premultiplied);
    m_image.setDevicePixelRatio(1);
    m_file = file;
    setDimming(m_dimming);
    if (file) m_area = m_image.rect();
    fit();
    emit areaChanged();
}

void Editor::setDimming(qreal d) {
    m_dimming = qBound(0.0, d, 0.95);
    // Darkened once, so that dragging only has to copy pixels.
    m_dimmed = m_image;
    if (!m_dimmed.isNull()) {
        QPainter p(&m_dimmed);
        p.fillRect(m_dimmed.rect(), QColor(0, 0, 0, int(m_dimming * 255)));
    }
    update();
}

void Editor::fit() {
    if (m_image.isNull() || width() <= 0) return;
    const qreal dpr = window() ? window()->effectiveDevicePixelRatio() : 1;
    if (m_file) {
        m_k = qMin(1 / dpr, qMin(width() * 0.9 / m_image.width(), height() * 0.8 / m_image.height()));
        m_offset = QPointF((width() - m_image.width() * m_k) / 2, height() * 0.45 - m_image.height() * m_k / 2);
        m_unit = dpr;
    } else {
        m_k = width() / m_image.width();
        m_offset = {};
        m_unit = 1 / m_k;
    }
    emit areaChanged();
    update();
}

void Editor::geometryChange(const QRectF &now, const QRectF &before) {
    QQuickPaintedItem::geometryChange(now, before);
    fit();
}

QPointF Editor::clamp(QPointF p) const {
    return {qBound(0.0, p.x(), qreal(m_image.width())), qBound(0.0, p.y(), qreal(m_image.height()))};
}

QRectF Editor::area() const { return QRectF(toView(m_area.topLeft()), m_area.size() * m_k); }

void Editor::setRegion(const QRect &r) {
    m_area = r & m_image.rect();
    emit areaChanged();
    update();
}

void Editor::selectAll() { setRegion(m_image.rect()); }

void Editor::nudge(int dx, int dy, int dw, int dh) {
    if (!hasArea()) return;
    if (m_pick >= 0 && !dw && !dh) {
        remember();
        m_marks[m_pick].pts.translate(dx, dy);
        update();
        return;
    }
    QRectF r = m_area;
    r.setSize({qMax(1.0, r.width() + dw), qMax(1.0, r.height() + dh)});
    r.moveTo(qBound(0.0, r.x() + dx, qMax(0.0, m_image.width() - r.width())), qBound(0.0, r.y() + dy, qMax(0.0, m_image.height() - r.height())));
    m_area = r & QRectF(m_image.rect());
    emit areaChanged();
    update();
}

void Editor::setTool(const QString &t) {
    m_tool = t == m_tool ? QString() : t; // the same tool again puts it away
    m_pick = -1;
    emit toolChanged();
    emit marksChanged();
    updateCursor(m_hover);
    update();
}

void Editor::setColor(const QColor &c) {
    if (!c.isValid() || c == m_color) return;
    m_color = c;
    if (m_pick >= 0) { remember(); m_marks[m_pick].color = c; }
    emit styleChanged();
    update();
}

void Editor::setSize(qreal s) {
    s = qBound(1.0, s, 60.0);
    if (s == m_size) return;
    m_size = s;
    if (m_pick >= 0) { remember(); m_marks[m_pick].size = s; }
    emit styleChanged();
    update();
}

void Editor::remember() {
    m_undo.append(m_marks);
    if (m_undo.size() > 200) m_undo.removeFirst();
    m_redo.clear();
    emit marksChanged();
}

void Editor::undo() {
    if (m_undo.isEmpty() || m_drag != None) return;
    m_redo.append(m_marks);
    m_marks = m_undo.takeLast();
    m_pick = -1;
    emit marksChanged();
    update();
}

void Editor::redo() {
    if (m_redo.isEmpty() || m_drag != None) return;
    m_undo.append(m_marks);
    m_marks = m_redo.takeLast();
    m_pick = -1;
    emit marksChanged();
    update();
}

void Editor::clear() {
    if (m_marks.isEmpty()) return;
    remember();
    m_marks.clear();
    m_pick = -1;
    emit marksChanged();
    update();
}

void Editor::removePicked() {
    if (m_pick < 0) return;
    remember();
    m_marks.removeAt(m_pick);
    m_pick = -1;
    emit marksChanged();
    update();
}

void Editor::raisePicked(bool up) {
    const int to = m_pick + (up ? 1 : -1);
    if (m_pick < 0 || to < 0 || to >= m_marks.size()) return;
    remember();
    m_marks.swapItemsAt(m_pick, to);
    m_pick = to;
    update();
}

void Editor::commitText(const QString &text) {
    if (m_editText >= 0 && m_editText < m_marks.size()) {
        if (text != m_marks[m_editText].text) {
            remember();
            if (text.trimmed().isEmpty()) m_marks.removeAt(m_editText);
            else m_marks[m_editText].text = text;
        }
    } else if (!text.trimmed().isEmpty()) {
        remember();
        m_marks.append({"text", QPolygonF({m_textAt}), m_color, m_size, text, 0});
    }
    cancelText();
}

void Editor::cancelText() {
    m_editText = -1;
    m_pick = -1;
    emit marksChanged();
    update();
}

// ---- drawing ---------------------------------------------------------------

QRectF Editor::bounds(const Mark &m) const {
    if (m.tool == "text") {
        const QFontMetricsF fm(markFont(textSize(m.size) * m_unit));
        qreal w = 0;
        const auto lines = m.text.split('\n');
        for (const QString &l : lines) w = qMax(w, fm.horizontalAdvance(l));
        return {m.pts[0], QSizeF(w, fm.height() * lines.size())};
    }
    if (m.tool == "counter") {
        const qreal r = (9 + m.size * 1.5) * m_unit;
        return QRectF(m.pts[0] - QPointF(r, r), QSizeF(2 * r, 2 * r)) | m.pts.boundingRect();
    }
    return m.pts.boundingRect();
}

void Editor::drawMark(QPainter &p, const Mark &m, const QImage &base) const {
    if (m.pts.isEmpty()) return;
    const qreal w = m.size * m_unit;
    const QPointF a = m.pts.first(), b = m.pts.last();
    const QRectF r = QRectF(a, b).normalized();
    p.save();
    p.setRenderHint(QPainter::Antialiasing);
    p.setPen(QPen(m.color, w, Qt::SolidLine, Qt::RoundCap, Qt::RoundJoin));
    p.setBrush(Qt::NoBrush);

    if (m.tool == "pencil" || m.tool == "marker") {
        if (m.tool == "marker") {
            // Multiply keeps dark text readable under the highlight.
            p.setCompositionMode(QPainter::CompositionMode_Multiply);
            p.setPen(QPen(m.color, w * 4, Qt::SolidLine, Qt::FlatCap, Qt::RoundJoin));
        }
        if (m.pts.size() < 3) {
            p.drawLine(a, b == a ? a + QPointF(0.1, 0) : b);
        } else {
            QPainterPath path(a);
            for (int i = 1; i < m.pts.size() - 1; ++i) path.quadTo(m.pts[i], (m.pts[i] + m.pts[i + 1]) / 2);
            path.lineTo(b);
            p.drawPath(path);
        }
    } else if (m.tool == "line") {
        p.drawLine(a, b);
    } else if (m.tool == "arrow") {
        const QLineF l(a, b);
        if (l.length() > 0.5) {
            const qreal head = qMin(l.length(), w * 3 + 8 * m_unit);
            const QPointF u(l.dx() / l.length(), l.dy() / l.length()), n(-u.y(), u.x());
            p.setPen(QPen(m.color, w, Qt::SolidLine, Qt::RoundCap));
            if (l.length() > head) p.drawLine(a, b - u * head * 0.8);
            p.setPen(QPen(m.color, w * 0.4, Qt::SolidLine, Qt::RoundCap, Qt::RoundJoin));
            p.setBrush(m.color);
            p.drawPolygon(QPolygonF({b, b - u * head + n * head * 0.5, b - u * head * 0.78, b - u * head - n * head * 0.5}));
        }
    } else if (m.tool == "rect") {
        p.drawRoundedRect(r, w * 0.6, w * 0.6);
    } else if (m.tool == "box") {
        p.setPen(Qt::NoPen);
        p.setBrush(m.color);
        p.drawRoundedRect(r, 2 * m_unit, 2 * m_unit);
    } else if (m.tool == "circle") {
        p.drawEllipse(r);
    } else if (m.tool == "text") {
        const QFont f = markFont(textSize(m.size) * m_unit);
        const QFontMetricsF fm(f);
        p.setFont(f);
        p.setPen(m.color);
        qreal y = a.y() + fm.ascent();
        for (const QString &line : m.text.split('\n')) {
            p.drawText(QPointF(a.x(), y), line);
            y += fm.height();
        }
    } else if (m.tool == "counter") {
        const qreal rad = (9 + m.size * 1.5) * m_unit;
        if (QLineF(a, b).length() > rad) { // dragged out: a pointer
            const QLineF l(a, b);
            const QPointF n(-l.dy() / l.length() * rad * 0.6, l.dx() / l.length() * rad * 0.6);
            p.setPen(Qt::NoPen);
            p.setBrush(m.color);
            p.drawPolygon(QPolygonF({a + n, b, a - n}));
        }
        p.setPen(QPen(readable(m.color), 1.5 * m_unit));
        p.setBrush(m.color);
        p.drawEllipse(a, rad, rad);
        p.setFont(markFont(rad * 1.1));
        p.drawText(QRectF(a - QPointF(rad, rad), QSizeF(2 * rad, 2 * rad)), Qt::AlignCenter, QString::number(m.number));
    } else if (m.tool == "pixelate" || m.tool == "blur" || m.tool == "invert") {
        const QRect px = r.toAlignedRect() & base.rect();
        if (!px.isEmpty()) {
            QImage part = base.copy(px);
            if (m.tool == "invert") {
                part.invertPixels();
            } else {
                // Blocks never get finer than 8 logical pixels: smaller ones can be read back.
                const int block = qMax(2, qRound((6 + m.size * 2) * m_unit));
                const QSize small(qMax(1, px.width() / block), qMax(1, px.height() / block));
                part = part.scaled(small, Qt::IgnoreAspectRatio, Qt::SmoothTransformation)
                           .scaled(px.size(), Qt::IgnoreAspectRatio, m.tool == "blur" ? Qt::SmoothTransformation : Qt::FastTransformation);
            }
            p.drawImage(px.topLeft(), part);
        }
    }
    p.restore();
}

QImage Editor::result() const {
    const QRect r = hasArea() ? region() : m_image.rect();
    QImage out = m_image.copy(r);
    QPainter p(&out);
    p.translate(-r.topLeft());
    for (const Mark &m : m_marks) drawMark(p, m, m_image);
    p.end();
    out.setDotsPerMeterX(3780);
    out.setDotsPerMeterY(3780);
    return out;
}

void Editor::paint(QPainter *p) {
    if (m_image.isNull()) return;
    if (m_file) p->fillRect(boundingRect(), QColor(0, 0, 0, int(m_dimming * 255)));
    p->save();
    p->translate(m_offset);
    p->scale(m_k, m_k);
    p->setRenderHint(QPainter::SmoothPixmapTransform, m_file);
    p->drawImage(0, 0, m_dimmed);
    if (hasArea()) {
        p->setClipRect(m_area);
        p->drawImage(m_area, m_image, m_area);
        for (int i = 0; i < m_marks.size(); ++i)
            if (i != m_editText) drawMark(*p, m_marks[i], m_image);
        if (m_drag == Draw) drawMark(*p, m_live, m_image);
        p->setClipping(false);
    }
    p->restore();

    p->setRenderHint(QPainter::Antialiasing);
    if (m_pick >= 0 && m_pick < m_marks.size() && m_editText < 0) {
        const QRectF b = bounds(m_marks[m_pick]);
        p->setPen(QPen(m_accent, 1, Qt::DashLine));
        p->setBrush(Qt::NoBrush);
        p->drawRoundedRect(QRectF(toView(b.topLeft()), b.size() * m_k).adjusted(-6, -6, 6, 6), 4, 4);
    }
    if (hasArea()) {
        const QRectF a = area();
        p->setPen(QPen(m_accent, 1));
        p->setBrush(Qt::NoBrush);
        p->drawRect(a);
        if (m_drag != NewArea && m_drag != Draw) {
            p->setPen(QPen(QColor(0, 0, 0, 120), 1));
            p->setBrush(m_accent);
            const QPointF c = a.center();
            for (const QPointF &h : {a.topLeft(), a.topRight(), a.bottomLeft(), a.bottomRight(), QPointF(c.x(), a.top()), QPointF(c.x(), a.bottom()),
                                     QPointF(a.left(), c.y()), QPointF(a.right(), c.y())})
                p->drawEllipse(h, 4, 4);
        }
    }
    const bool choosing = m_tool == "grab" || (m_magnifier && m_tool.isEmpty() && (!hasArea() || m_drag == NewArea || m_drag == ResizeArea));
    if (choosing && m_hovering) drawMagnifier(p);
}

void Editor::drawMagnifier(QPainter *p) {
    const QPoint at = toImage(m_hover).toPoint();
    if (!m_image.rect().contains(at)) return;
    const int n = 15, cell = 8, side = n * cell;
    QPointF o = m_hover + QPointF(22, 22);
    if (o.x() + side > width() - 8) o.setX(m_hover.x() - side - 22);
    if (o.y() + side + 24 > height() - 8) o.setY(m_hover.y() - side - 46);
    const QRectF box(o, QSizeF(side, side + 24));
    QPainterPath clip;
    clip.addRoundedRect(box, 10, 10);
    p->save();
    p->setClipPath(clip);
    p->fillRect(box, QColor("#0b0c0b"));
    p->setRenderHint(QPainter::SmoothPixmapTransform, false);
    p->drawImage(QRectF(o, QSizeF(side, side)), m_image, QRectF(at.x() - n / 2, at.y() - n / 2, n, n));
    p->setPen(QPen(m_accent, 1));
    p->setBrush(Qt::NoBrush);
    p->drawRect(QRectF(o.x() + n / 2 * cell, o.y() + n / 2 * cell, cell, cell));
    QFont f("Inter");
    f.setPixelSize(11);
    p->setFont(f);
    p->setPen(QColor("#d4d8d2"));
    p->drawText(QRectF(o.x(), o.y() + side, side, 24), Qt::AlignCenter,
                m_tool == "grab" ? m_image.pixelColor(at).name() : QString("%1, %2").arg(at.x()).arg(at.y()));
    p->restore();
    p->setPen(QPen(QColor(255, 255, 255, 40), 1));
    p->setBrush(Qt::NoBrush);
    p->drawPath(clip);
}

// ---- mouse -----------------------------------------------------------------

int Editor::edgeAt(QPointF v) const {
    if (!hasArea()) return 0;
    const QRectF a = area();
    if (!a.adjusted(-9, -9, 9, 9).contains(v)) return 0;
    // Thin areas keep a middle to grab.
    const qreal ix = qMin(7.0, a.width() / 4), iy = qMin(7.0, a.height() / 4);
    int e = 0;
    if (v.x() < a.left() + ix) e |= EdgeLeft;
    else if (v.x() > a.right() - ix) e |= EdgeRight;
    if (v.y() < a.top() + iy) e |= EdgeTop;
    else if (v.y() > a.bottom() - iy) e |= EdgeBottom;
    return e;
}

int Editor::markAt(QPointF i) const {
    for (int n = m_marks.size() - 1; n >= 0; --n) {
        const Mark &m = m_marks[n];
        const qreal slack = (6 + m.size / 2) * m_unit;
        if (m.tool == "pencil" || m.tool == "marker" || m.tool == "line" || m.tool == "arrow") {
            QPainterPath path;
            path.addPolygon(m.pts);
            QPainterPathStroker s;
            s.setWidth((m.tool == "marker" ? m.size * 4 * m_unit : 0) + slack * 2);
            s.setCapStyle(Qt::RoundCap);
            if (s.createStroke(path).contains(i)) return n;
        } else {
            const QRectF b = bounds(m);
            if (!b.adjusted(-slack, -slack, slack, slack).contains(i)) continue;
            // An outline is picked by its line, so what is inside stays reachable.
            if ((m.tool == "rect" || m.tool == "circle") && b.adjusted(slack, slack, -slack, -slack).isValid() &&
                b.adjusted(slack, slack, -slack, -slack).contains(i))
                continue;
            return n;
        }
    }
    return -1;
}

void Editor::setDrag(Drag d) {
    if (d == m_drag) return;
    m_drag = d;
    emit busyChanged();
}

void Editor::updateCursor(QPointF v) {
    if (m_tool == "grab" || !hasArea()) return setCursor(Qt::CrossCursor);
    const int e = edgeAt(v);
    if (e == (EdgeLeft | EdgeTop) || e == (EdgeRight | EdgeBottom)) return setCursor(Qt::SizeFDiagCursor);
    if (e == (EdgeRight | EdgeTop) || e == (EdgeLeft | EdgeBottom)) return setCursor(Qt::SizeBDiagCursor);
    if (e & (EdgeLeft | EdgeRight)) return setCursor(Qt::SizeHorCursor);
    if (e) return setCursor(Qt::SizeVerCursor);
    if (!area().contains(v)) return setCursor(Qt::CrossCursor);
    if (m_tool == "text") return setCursor(Qt::IBeamCursor);
    if (!m_tool.isEmpty()) return setCursor(Qt::CrossCursor);
    setCursor(markAt(toImage(v)) >= 0 ? Qt::PointingHandCursor : Qt::SizeAllCursor);
}

void Editor::mousePressEvent(QMouseEvent *e) {
    m_hover = e->position();
    m_hovering = true;
    const QPointF i = toImage(m_hover);
    emit pressed(); // closes popups and finishes typing
    if (e->button() == Qt::RightButton) {
        if (m_drag == None) emit menuWanted(m_hover);
        return;
    }
    m_press = i;
    m_moved = false;
    if (m_tool == "grab") {
        const QPoint at = i.toPoint();
        if (m_image.rect().contains(at)) {
            const QColor c = m_image.pixelColor(at);
            const bool copy = e->modifiers() & Qt::ShiftModifier;
            setTool("grab");
            if (!copy) setColor(c);
            emit colorGrabbed(c, copy);
        }
        return;
    }
    m_startArea = m_area;
    m_edge = edgeAt(m_hover);
    if (m_edge) {
        setDrag(ResizeArea);
    } else if (!hasArea() || (!area().contains(m_hover) && m_tool.isEmpty())) {
        if (m_pick >= 0) { m_pick = -1; emit marksChanged(); }
        setDrag(NewArea);
    } else if (m_tool.isEmpty()) {
        const int hit = markAt(i);
        m_pick = hit;
        if (hit >= 0) {
            m_startMark = m_marks[hit];
            // Show the picked mark's own style, without changing it.
            m_color = m_startMark.color;
            m_size = m_startMark.size;
            emit styleChanged();
            setDrag(MoveMark);
        } else {
            setDrag(MoveArea);
        }
        emit marksChanged();
    } else if (area().contains(m_hover)) {
        if (m_tool == "text") {
            m_textAt = i - QPointF(0, textSize(m_size) * m_unit * 0.6);
            m_editText = -1;
            emit textWanted(toView(m_textAt), {});
        } else {
            m_live = {m_tool, QPolygonF({i, i}), m_color, m_size, {}, m_tool == "counter" ? 1 : 0};
            if (m_tool == "counter")
                for (const Mark &m : m_marks) m_live.number = qMax(m_live.number, m.number + 1);
            setDrag(Draw);
        }
    }
    update();
}

void Editor::mouseMoveEvent(QMouseEvent *e) {
    m_hover = e->position();
    const QPointF raw = toImage(m_hover), i = clamp(raw), d = raw - m_press;
    if (QLineF(toView(m_press), m_hover).length() > 3) m_moved = true;
    const bool shift = e->modifiers() & Qt::ShiftModifier;
    auto square = [](QPointF from, QPointF to) {
        const qreal s = qMax(qAbs(to.x() - from.x()), qAbs(to.y() - from.y()));
        return from + QPointF(to.x() < from.x() ? -s : s, to.y() < from.y() ? -s : s);
    };
    switch (m_drag) {
    case NewArea:
        if (!m_moved) break;
        m_area = QRectF(clamp(m_press), shift ? clamp(square(m_press, i)) : i).normalized().toAlignedRect();
        emit areaChanged();
        break;
    case MoveArea:
        if (!m_moved) break;
        m_area = m_startArea;
        m_area.moveTo(QPointF(qBound(0.0, m_startArea.x() + d.x(), m_image.width() - m_area.width()),
                              qBound(0.0, m_startArea.y() + d.y(), m_image.height() - m_area.height())).toPoint());
        emit areaChanged();
        break;
    case ResizeArea: {
        QRectF r = m_startArea;
        // With shift, both sides move and the middle stays.
        if (m_edge & EdgeLeft) { r.setLeft(r.left() + d.x()); if (shift) r.setRight(r.right() - d.x()); }
        if (m_edge & EdgeRight) { r.setRight(r.right() + d.x()); if (shift) r.setLeft(r.left() - d.x()); }
        if (m_edge & EdgeTop) { r.setTop(r.top() + d.y()); if (shift) r.setBottom(r.bottom() - d.y()); }
        if (m_edge & EdgeBottom) { r.setBottom(r.bottom() + d.y()); if (shift) r.setTop(r.top() - d.y()); }
        const QRect now = r.normalized().toAlignedRect() & m_image.rect();
        if (!now.isEmpty()) m_area = now;
        emit areaChanged();
        break;
    }
    case Draw:
        if (m_live.tool == "pencil" || (m_live.tool == "marker" && !shift)) {
            m_live.pts.append(i);
        } else {
            QPointF to = i;
            if (shift && isArea(m_live.tool)) to = square(m_live.pts[0], i);
            else if (shift) {
                QLineF l(m_live.pts[0], i);
                l.setAngle(std::round(l.angle() / 15) * 15);
                to = l.p2();
            }
            m_live.pts = QPolygonF({m_live.pts[0], to});
        }
        break;
    case MoveMark:
        if (m_moved && m_pick >= 0) {
            if (m_marks[m_pick].pts == m_startMark.pts) remember();
            m_marks[m_pick].pts = m_startMark.pts.translated(d);
        }
        break;
    case None: break;
    }
    update();
}

void Editor::mouseReleaseEvent(QMouseEvent *e) {
    if (e->button() != Qt::LeftButton) return;
    const Drag was = m_drag;
    if (was == Draw && (m_moved || m_live.tool == "counter" || m_live.tool == "pencil")) {
        if (!m_moved) m_live.pts = QPolygonF({m_live.pts[0], m_live.pts[0]});
        remember();
        m_marks.append(m_live);
    }
    setDrag(None);
    updateCursor(m_hover);
    emit marksChanged();
    emit areaChanged();
    if (was == NewArea && m_moved && hasArea()) emit areaReleased();
    update();
}

void Editor::mouseDoubleClickEvent(QMouseEvent *e) {
    if (e->button() != Qt::LeftButton) return;
    if (m_tool.isEmpty() && hasArea() && area().contains(e->position())) {
        const int hit = markAt(toImage(e->position()));
        if (hit >= 0 && m_marks[hit].tool == "text") {
            m_editText = m_pick = hit;
            m_textAt = m_marks[hit].pts[0];
            m_color = m_marks[hit].color;
            m_size = m_marks[hit].size;
            emit styleChanged();
            emit textWanted(toView(m_textAt), m_marks[hit].text);
            update();
        } else if (hit < 0) {
            emit doubleClicked();
        }
        return;
    }
    mousePressEvent(e); // two quick strokes are two strokes
}

void Editor::hoverMoveEvent(QHoverEvent *e) {
    m_hover = e->position();
    m_hovering = true;
    updateCursor(m_hover);
    if (!hasArea() || m_tool == "grab") update();
}

void Editor::wheelEvent(QWheelEvent *e) {
    const int dy = e->angleDelta().y();
    if (dy) setSize(m_size + (dy > 0 ? 1 : -1));
}
