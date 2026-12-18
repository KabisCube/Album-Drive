// scroll_shadows.ScrollEdgeFade's dots (halftone_mask), painted as the Python app paints them: one antialiased
// QPainter ellipse a dot, at the window's pixel ratio. Qt Quick's own shapes leave touching dots out.
#pragma once

#include <QColor>
#include <QQuickPaintedItem>
#include <QtQml/qqmlregistration.h>

class HalftoneFade : public QQuickPaintedItem
{
	Q_OBJECT
	QML_ELEMENT
	// The dots grow toward the bottom edge (true) or the top.
	Q_PROPERTY(bool atBottom READ atBottom WRITE setAtBottom NOTIFY atBottomChanged)
	Q_PROPERTY(QColor color READ color WRITE setColor NOTIFY colorChanged)

public:
	explicit HalftoneFade(QQuickItem *parent = nullptr);

	bool atBottom() const { return m_bottom; }
	void setAtBottom(bool atBottom);
	QColor color() const { return m_color; }
	void setColor(const QColor &color);
	void paint(QPainter *painter) override;

signals:
	void atBottomChanged();
	void colorChanged();

private:
	bool m_bottom = false;
	QColor m_color;
};
