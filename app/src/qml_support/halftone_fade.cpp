#include "halftone_fade.h"

#include <QImage>
#include <QPainter>

#include <algorithm>
#include <cmath>

namespace {
// halftone_mask: dots on a 6 px grid, every other row shifted half a step, fading over the height away from the edge
// and over 10 % of the width at each side, from 2 % in.
constexpr int kSpacing = 6;
constexpr double kSideStart = 0.02;
constexpr double kSideFade = 0.1;
}

HalftoneFade::HalftoneFade(QQuickItem *parent)
	: QQuickPaintedItem(parent)
{
	setAntialiasing(true);
	connect(this, &QQuickItem::widthChanged, this, [this] { update(); });
	connect(this, &QQuickItem::heightChanged, this, [this] { update(); });
}

void HalftoneFade::setAtBottom(bool atBottom)
{
	if (atBottom == m_bottom)
		return;
	m_bottom = atBottom;
	emit atBottomChanged();
	update();
}

void HalftoneFade::setColor(const QColor &color)
{
	if (color == m_color)
		return;
	m_color = color;
	emit colorChanged();
	update();
}

void HalftoneFade::setSolidHeight(int solidHeight)
{
	if (solidHeight == m_solidHeight)
		return;
	m_solidHeight = solidHeight;
	emit solidHeightChanged();
	update();
}

void HalftoneFade::paint(QPainter *painter)
{
	// halftone_mask works in whole pixels of the widget's size.
	const int width = int(this->width());
	const int height = int(this->height());
	if (width <= 0 || height <= 0)
		return;
	// ScrollEdgeFade.paint_background: the dots in white on a transparent mask, then the colour put in their place
	// (SourceIn), so where dots overlap they are no darker.
	const qreal ratio = painter->device() ? painter->device()->devicePixelRatioF() : 1.0;
	QImage mask(int(std::ceil(width * ratio)), int(std::ceil(height * ratio)), QImage::Format_ARGB32_Premultiplied);
	mask.setDevicePixelRatio(ratio);
	mask.fill(Qt::transparent);
	QPainter dots(&mask);
	dots.setRenderHint(QPainter::Antialiasing);
	dots.setPen(Qt::NoPen);
	dots.setBrush(Qt::white);
	const double share = std::max(1, width);
	int row = 0;
	for (int distance = 0; distance < height; distance += kSpacing, ++row) {
		const double y = m_bottom ? height - 1 - distance : distance;
		const double origin = (width / 2) % kSpacing + (row % 2 ? kSpacing / 2.0 : 0);
		const double fading = double(std::max(0, distance - m_solidHeight)) / std::max(1, height - m_solidHeight);
		const int columns = int(std::ceil(double(width) / kSpacing));
		for (int column = -1; column <= columns; ++column) {
			const double x = origin + column * kSpacing;
			const double side = std::max(0.0, std::min({1.0, (x / share - kSideStart) / kSideFade,
				(1 - kSideStart - x / share) / kSideFade}));
			const double radius = kSpacing / 2.0 * std::sqrt((1 - fading) * side);
			if (radius > 0)
				dots.drawEllipse(QPointF(x, y), radius, radius);
		}
	}
	dots.setCompositionMode(QPainter::CompositionMode_SourceIn);
	dots.fillRect(QRectF(0, 0, width, height), m_color);
	dots.end();
	painter->drawImage(QPointF(0, 0), mask);
}
