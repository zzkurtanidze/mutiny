#pragma once
#include <QColor>
#include <QImage>
#include <QPolygonF>
#include <QQuickPaintedItem>

// One thing drawn on the screenshot. All positions are in image pixels.
struct Mark {
    QString tool;
    QPolygonF pts;
    QColor color;
    qreal size = 4; // logical pixels, as shown to the user
    QString text;
    int number = 0;
};

// The frozen screenshot, the selected area and everything drawn on top.
class Editor : public QQuickPaintedItem {
    Q_OBJECT
    Q_PROPERTY(QString tool READ tool WRITE setTool NOTIFY toolChanged)
    Q_PROPERTY(QColor color READ color WRITE setColor NOTIFY styleChanged)
    Q_PROPERTY(qreal size READ size WRITE setSize NOTIFY styleChanged)
    Q_PROPERTY(QRectF area READ area NOTIFY areaChanged)
    Q_PROPERTY(QSize pixels READ pixels NOTIFY areaChanged)
    Q_PROPERTY(bool hasArea READ hasArea NOTIFY areaChanged)
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
    Q_PROPERTY(bool canUndo READ canUndo NOTIFY marksChanged)
    Q_PROPERTY(bool canRedo READ canRedo NOTIFY marksChanged)
    Q_PROPERTY(bool picked READ picked NOTIFY marksChanged)
    Q_PROPERTY(qreal dimming MEMBER m_dimming WRITE setDimming)
    Q_PROPERTY(bool magnifier MEMBER m_magnifier)
    Q_PROPERTY(QColor accent MEMBER m_accent)
public:
    explicit Editor(QQuickItem *parent = nullptr);
    void paint(QPainter *p) override;

    // A capture fills the screen. An opened file is fitted and selected whole.
    void setImage(const QImage &image, bool file = false);
    QImage result() const;
    QRect region() const { return m_area.toAlignedRect() & m_image.rect(); }
    Q_INVOKABLE void setRegion(const QRect &r);

    QString tool() const { return m_tool; }
    void setTool(const QString &t);
    QColor color() const { return m_color; }
    void setColor(const QColor &c);
    qreal size() const { return m_size; }
    void setSize(qreal s);
    QRectF area() const;
    QSize pixels() const { return region().size(); }
    bool hasArea() const { return m_area.width() >= 1 && m_area.height() >= 1; }
    bool busy() const { return m_drag != None; }
    bool canUndo() const { return !m_undo.isEmpty(); }
    bool canRedo() const { return !m_redo.isEmpty(); }
    bool picked() const { return m_pick >= 0; }
    void setDimming(qreal d);
    const QList<Mark> &marks() const { return m_marks; }

    Q_INVOKABLE void undo();
    Q_INVOKABLE void redo();
    Q_INVOKABLE void clear();
    Q_INVOKABLE void removePicked();
    Q_INVOKABLE void raisePicked(bool up);
    Q_INVOKABLE void selectAll();
    Q_INVOKABLE void nudge(int dx, int dy, int dw, int dh);
    Q_INVOKABLE void commitText(const QString &text);
    Q_INVOKABLE void cancelText();
    Q_INVOKABLE qreal textPixels() const { return textSize(m_size); }
    static qreal textSize(qreal size) { return 10 + size * 2.5; }

signals:
    void toolChanged();
    void styleChanged();
    void areaChanged();
    void areaReleased();
    void busyChanged();
    void marksChanged();
    void textWanted(QPointF at, QString text);
    void menuWanted(QPointF at);
    void doubleClicked();
    void colorGrabbed(QColor color, bool copy);
    void pressed();

protected:
    void mousePressEvent(QMouseEvent *e) override;
    void mouseMoveEvent(QMouseEvent *e) override;
    void mouseReleaseEvent(QMouseEvent *e) override;
    void mouseDoubleClickEvent(QMouseEvent *e) override;
    void hoverMoveEvent(QHoverEvent *e) override;
    void wheelEvent(QWheelEvent *e) override;
    void geometryChange(const QRectF &now, const QRectF &before) override;

private:
    enum Drag { None, NewArea, MoveArea, ResizeArea, Draw, MoveMark };
    void fit();
    QPointF toImage(QPointF p) const { return (p - m_offset) / m_k; }
    QPointF toView(QPointF p) const { return p * m_k + m_offset; }
    QPointF clamp(QPointF p) const;
    void remember();
    void setDrag(Drag d);
    int edgeAt(QPointF view) const;
    int markAt(QPointF image) const;
    QRectF bounds(const Mark &m) const;
    void drawMark(QPainter &p, const Mark &m, const QImage &base) const;
    void updateCursor(QPointF view);
    void drawMagnifier(QPainter *p);

    QImage m_image, m_dimmed;
    bool m_file = false;
    qreal m_k = 1, m_unit = 1; // view units per image pixel; image pixels per logical pixel
    QPointF m_offset;
    QRectF m_area, m_startArea;
    QList<Mark> m_marks;
    QList<QList<Mark>> m_undo, m_redo;
    Mark m_live, m_startMark;
    QString m_tool;
    QColor m_color = "#48ff00", m_accent = "#9ccfa0";
    qreal m_size = 4, m_dimming = 0.6;
    bool m_magnifier = true, m_moved = false, m_hovering = false;
    int m_pick = -1, m_edge = 0, m_editText = -1;
    Drag m_drag = None;
    QPointF m_press, m_hover, m_textAt;
};
