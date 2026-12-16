#include "raised_shapes.h"

#include <QtMath>
#include <algorithm>
#include <cmath>

namespace raised {

namespace {
constexpr double kShadowDepthShare = 0.75;
constexpr double kShadowLeftShare = 2.0 / 3.0;
constexpr double kLightThemeShadowScale = 0.7;
constexpr double kLightBackgroundLightness = 0.5;
constexpr double kQuarterTurnDegrees = 90.0;
constexpr double kHalfTurnDegrees = 180.0;
constexpr double kFullTurnDegrees = 360.0;
constexpr int kCorners = 4;
// Angles this close count as equal when walking the outline from corner to corner.
constexpr double kAngleTolerance = 1e-9;

double wrappedDegrees(double degrees)
{
	return std::fmod(std::fmod(degrees, kFullTurnDegrees) + kFullTurnDegrees, kFullTurnDegrees);
}

// The rounded rect `rect` (corner radius `radius`) swept along `shift`, exactly: the start and end copies joined by
// the two lines that touch both, which is their convex hull. Python unites copies at half-pixel steps
// (themes.control_body); that comes out as this shape with slightly flattened corners and tiny scallops along the
// joining lines, a difference of a few levels on edge pixels, and costs about 80 times as long (the user's choice,
// 2026-12-14). Directions are outward normals in screen terms: 0 degrees right, 90 down.
QPainterPath sweptRoundedRect(const QRectF &bounds, double cornerRadius, const QPointF &shift)
{
	const QRectF rect = bounds.normalized();
	// QPainterPath::addRoundedRect clamps the radius to half the rect the same way.
	const double radius = std::clamp(cornerRadius, 0.0, std::min(rect.width(), rect.height()) / 2);
	if (shift.isNull())
		return roundedRectPath(rect, radius);
	// The corners' centres, by the quarter of directions each corner faces: down-right, down-left, up-left, up-right.
	const QPointF centers[kCorners] = {{rect.right() - radius, rect.bottom() - radius},
		{rect.left() + radius, rect.bottom() - radius}, {rect.left() + radius, rect.top() + radius},
		{rect.right() - radius, rect.top() + radius}};
	auto cornerFacing = [](double degrees) {
		return std::min(kCorners - 1, int(wrappedDegrees(degrees) / kQuarterTurnDegrees + kAngleTolerance));
	};
	auto pointFacing = [&](double degrees, const QPointF &offset) {
		const double radians = qDegreesToRadians(degrees);
		return centers[cornerFacing(degrees)] + offset + radius * QPointF(std::cos(radians), std::sin(radians));
	};
	QPainterPath path;
	// The outline of the copy at offset from one facing direction to another (clockwise on screen), corner by
	// corner; arcTo draws the straight side up to each arc.
	auto trace = [&](double from, double to, const QPointF &offset) {
		for (double start = from; start < to - kAngleTolerance;) {
			const double quarterEnd = (std::floor(start / kQuarterTurnDegrees + kAngleTolerance) + 1) * kQuarterTurnDegrees;
			const double end = std::min(to, quarterEnd);
			const QPointF center = centers[cornerFacing(start)] + offset;
			if (radius > 0)
				path.arcTo(QRectF(center.x() - radius, center.y() - radius, 2 * radius, 2 * radius), -start, -(end - start));
			else
				path.lineTo(center);
			start = end;
		}
	};
	const double ahead = qRadiansToDegrees(std::atan2(shift.y(), shift.x()));
	path.moveTo(pointFacing(ahead - kQuarterTurnDegrees, shift));
	trace(ahead - kQuarterTurnDegrees, ahead + kQuarterTurnDegrees, shift);
	trace(ahead + kQuarterTurnDegrees, ahead + kQuarterTurnDegrees + kHalfTurnDegrees, QPointF());
	path.closeSubpath();
	return path;
}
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
	return sweptRoundedRect(QRectF(0, 0, width, height), radius, QPointF(dx, dy));
}

QPainterPath controlShadowBody(double width, double height, double radius, double dx, double dy, double sx, double sy)
{
	return sweptRoundedRect(QRectF(dx, dy, width, height), radius, QPointF(sx, sy));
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
