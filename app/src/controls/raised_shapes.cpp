#include "raised_shapes.h"

#include <algorithm>
#include <cmath>

namespace raised {

namespace {
constexpr double kShadowDepthShare = 0.75;
constexpr double kShadowLeftShare = 2.0 / 3.0;
constexpr double kLightThemeShadowScale = 0.7;
constexpr double kLightBackgroundLightness = 0.5;
constexpr double kPathStepsPerPixel = 2.0;  // control_body unites this many copies per pixel of extrusion
}  // namespace

QString svgNumber(double value) { return QString::number(value, 'g', 10); }

double pythonRound(double value) { return std::nearbyint(value); }

QPainterPath roundedRectPath(const QRectF &rect, double radius)
{
	QPainterPath path;
	path.addRoundedRect(rect, radius, radius);
	return path;
}

QPainterPath controlBody(double width, double height, double radius, double dx, double dy)
{
	const QPainterPath front = roundedRectPath(QRectF(0, 0, width, height), radius);
	QPainterPath body = front;
	const int steps = std::max(1, int(std::max(std::abs(dx), std::abs(dy)) * kPathStepsPerPixel + 1));
	for (int step = 1; step <= steps; ++step)
		body = body.united(front.translated(dx * step / steps, dy * step / steps));
	return body;
}

QPainterPath controlShadowBody(double width, double height, double radius, double dx, double dy, double sx, double sy)
{
	const QPainterPath body = roundedRectPath(QRectF(dx, dy, width, height), radius);
	QPainterPath footprint = body;
	const int steps = std::max(1, int(std::ceil(std::max(std::abs(sx), std::abs(sy)) * kPathStepsPerPixel)));
	for (int step = 1; step <= steps; ++step)
		footprint = footprint.united(body.translated(sx * step / steps, sy * step / steps));
	return footprint;
}

QPointF controlShadow(double depth)
{
	const double size = std::min(kButtonShadow, std::max(0.0, depth) * kShadowDepthShare);
	return QPointF(-size * kShadowLeftShare, size);
}

QColor shadowColor(const QColor &background, int alpha)
{
	const bool light = background.lightnessF() >= kLightBackgroundLightness;
	return QColor(0, 0, 0, light ? int(pythonRound(alpha * kLightThemeShadowScale)) : alpha);
}

QString svgPathData(const QPainterPath &path, bool closeSubpaths)
{
	QString data;
	for (int index = 0; index < path.elementCount(); ++index) {
		const QPainterPath::Element element = path.elementAt(index);
		if (element.isMoveTo()) {
			if (index > 0 && closeSubpaths)
				data += QStringLiteral("Z ");
			data += QStringLiteral("M %1 %2 ").arg(svgNumber(element.x), svgNumber(element.y));
		} else if (element.isLineTo()) {
			data += QStringLiteral("L %1 %2 ").arg(svgNumber(element.x), svgNumber(element.y));
		} else if (element.isCurveTo()) {
			const QPainterPath::Element control2 = path.elementAt(index + 1);
			const QPainterPath::Element end = path.elementAt(index + 2);
			data += QStringLiteral("C %1 %2 %3 %4 %5 %6 ").arg(svgNumber(element.x), svgNumber(element.y),
				svgNumber(control2.x), svgNumber(control2.y), svgNumber(end.x), svgNumber(end.y));
			index += 2;
		}
	}
	if (!data.isEmpty() && closeSubpaths)
		data += QStringLiteral("Z");
	return data.trimmed();
}

}  // namespace raised
