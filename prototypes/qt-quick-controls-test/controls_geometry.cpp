#include "controls_geometry.h"

#include <QColor>
#include <QJsonArray>
#include <QPainterPath>
#include <QRectF>
#include <QTransform>
#include <QVariantMap>
#include <algorithm>
#include <cmath>

namespace {

// themes.py
constexpr double kControlHeadroom = 12.0;    // CONTROL_HEADROOM
constexpr double kButtonShadow = 9.0;        // BUTTON_SHADOW
constexpr double kButtonCornerBase = 12.0;   // corner_radius(12, ...) for buttons
constexpr double kPanelCornerBase = 8.0;     // paint_raised_surface's base_radius
constexpr double kCornerBaseToMaximum = 2.0; // corner_radius: the base doubled is the most rounding
constexpr double kMaximumPercent = 100.0;
constexpr double kThicknessDepthAtFull = 4.0; // thickness_depth: px of depth at 100% thickness
constexpr double kMaximumThicknessPercent = 300.0;
constexpr int kBodyDarkerPercent = 125;
constexpr double kShadowDepthShare = 0.75;
constexpr double kShadowLeftShare = 2.0 / 3.0;
constexpr int kShadowAlpha = 65;
constexpr double kLightThemeShadowScale = 0.7;
constexpr double kLightBackgroundLightness = 0.5;
constexpr double kPathStepsPerPixel = 2.0;
// button_text_rect
constexpr double kTextPaddingMinimum = 4.0;
constexpr double kTextPaddingMaximum = 10.0;
constexpr double kTextPaddingPerRadius = 0.3;
constexpr double kTextPaddingBase = 3.0;
constexpr double kTextPaddingFaceShare = 0.22;
const QString kCapitalProbe = QStringLiteral("H");  // draw_centered_text centres the capitals

// main.transport_icon: drawn in a 32 x 32 unit square onto a 64 x 64 pixmap (device pixel ratio 2).
constexpr double kIconUnits = 32.0;
constexpr int kIconPixmapSize = 64;
constexpr double kIconPenWidth = 4.0;
constexpr double kIconThinPenWidth = 3.5;   // album and clear
constexpr double kIconThickPenWidth = 5.0;  // search and collapse

double clampValue(double value, double low, double high) { return std::max(low, std::min(high, value)); }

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

QString svgNumber(double value) { return QString::number(value, 'g', 10); }

// Filled shapes close every subpath; strokes do not, so open lines keep their round end caps.
QString svgPathData(const QPainterPath &path, bool closeSubpaths = true)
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

QVariantMap filledPath(const QPainterPath &path, const QColor &color)
{
	return {{QStringLiteral("svg"), svgPathData(path)},
			{QStringLiteral("color"), color.name(QColor::HexArgb)},
			{QStringLiteral("fillRule"), int(path.fillRule())}};
}

QRectF rectFrom(const QJsonValue &value)
{
	const QJsonArray values = value.toArray();
	return QRectF(values[0].toDouble(), values[1].toDouble(), values[2].toDouble(), values[3].toDouble());
}

struct Theme
{
	QColor background;
	QColor accent;       // themeAccent: button faces
	QColor highlight;    // themeHighlight: highlighted button faces
	QColor buttonText;   // buttonTextColor
	double roundness;    // cornerRoundness, percent
	double thickness;    // uiThickness, percent
	double viewWidth;

	double uiDepth() const
	{
		return kThicknessDepthAtFull * clampValue(thickness, 0, kMaximumThicknessPercent) / kMaximumPercent;
	}

	double cornerRadius(double base, double width, double height) const
	{
		const double maximum = std::min({base * kCornerBaseToMaximum, width / 2, height / 2});
		return maximum * clampValue(roundness, 0, kMaximumPercent) / kMaximumPercent;
	}

	// control_offset, with rect in window coordinates (the widget's position already added).
	QPointF controlOffset(const QRectF &rect, double depth) const
	{
		const double position = clampValue(1 - 2 * rect.center().x() / std::max(1.0, viewWidth), -1, 1);
		return QPointF(position * depth, depth);
	}

	QColor shadowColor() const
	{
		const bool light = background.lightnessF() >= kLightBackgroundLightness;
		return QColor(0, 0, 0, light ? int(std::nearbyint(kShadowAlpha * kLightThemeShadowScale)) : kShadowAlpha);
	}
};

QRectF controlFace(const QRectF &rect, bool pressed, const QPointF &offset)
{
	const QRectF face = rect.adjusted(kControlHeadroom, kControlHeadroom, -kControlHeadroom, 0);
	return pressed ? face : face.translated(-offset);
}

// themes.paint_control. rounding < 0 means the theme's corner radius; otherwise a percent of half the face.
QRectF paintControl(QVariantList &fills, const Theme &theme, const QRectF &rect, const QColor &color, bool pressed,
	double depth, double rounding, bool shadow)
{
	const QPointF offset = theme.controlOffset(rect, depth);
	const QRectF raised = controlFace(rect, false, offset);
	const QRectF face = controlFace(rect, pressed, offset);
	const double radius = rounding < 0 ? theme.cornerRadius(kButtonCornerBase, face.width(), face.height())
		: std::min(face.width(), face.height()) / 2 * rounding / kMaximumPercent;
	const QPainterPath front = roundedRectPath(face, radius);
	const QPointF shadowOffset = shadow ? controlShadow(depth) : QPointF();
	const QPointF bodyOffset = pressed ? QPointF() : offset;
	if (shadow && !shadowOffset.isNull()) {
		const QPainterPath footprint = controlShadowBody(face.width(), face.height(), radius, bodyOffset.x(), bodyOffset.y(),
			shadowOffset.x(), shadowOffset.y());
		fills.append(filledPath(footprint.translated(face.topLeft()), theme.shadowColor()));
	}
	if (!pressed) {
		const QPainterPath body = controlBody(raised.width(), raised.height(), radius, offset.x(), offset.y())
			.translated(raised.topLeft());
		fills.append(filledPath(body, color.darker(kBodyDarkerPercent)));
	}
	fills.append(filledPath(front, color));
	return face;
}

// themes.raised_surface_face and paint_raised_surface.
void paintRaisedSurface(QVariantList &fills, const Theme &theme, const QRectF &rect, const QColor &color, double depth)
{
	const QPointF offset = theme.controlOffset(rect, depth);
	QRectF face = rect;
	if (offset.x() >= 0)
		face.setRight(rect.right() - offset.x());
	else
		face.setLeft(rect.left() - offset.x());
	face.setBottom(rect.bottom() - offset.y());
	const double radius = theme.cornerRadius(kPanelCornerBase, face.width(), face.height());
	if (!offset.isNull()) {
		const QPainterPath body = controlBody(face.width(), face.height(), radius, offset.x(), offset.y()).translated(face.topLeft());
		fills.append(filledPath(body, color.darker(kBodyDarkerPercent)));
	}
	fills.append(filledPath(roundedRectPath(face, radius), color));
}

QRectF buttonTextRect(const Theme &theme, const QRectF &face)
{
	const double radius = theme.cornerRadius(kButtonCornerBase, face.width(), face.height());
	const double padding = std::max(kTextPaddingMinimum, std::min(kTextPaddingMaximum, radius * kTextPaddingPerRadius + kTextPaddingBase));
	const double horizontal = std::min(padding, face.width() * kTextPaddingFaceShare);
	const double vertical = std::min(padding, face.height() * kTextPaddingFaceShare);
	return face.adjusted(horizontal, vertical, -horizontal, -vertical);
}

// themes.draw_centered_text with fit=True: the letters as one path, their capitals centred in rect.
QPainterPath centeredTextPath(const QRectF &rect, const QFont &font, QString text)
{
	text.replace(QStringLiteral("&&"), QStringLiteral("\x01")).remove(QLatin1Char('&')).replace(QLatin1Char('\x01'), QLatin1Char('&'));
	QPainterPath ink;
	ink.setFillRule(Qt::WindingFill);
	ink.addText(0, 0, font, text);
	QPainterPath capitals;
	capitals.addText(0, 0, font, kCapitalProbe);
	double scale = 1;
	if (!ink.isEmpty()) {
		const QRectF bounds = ink.boundingRect();
		scale = std::min({1.0, std::max(0.0, rect.width()) / std::max(1.0, bounds.width()),
			std::max(0.0, rect.height()) / std::max(1.0, bounds.height())});
		ink = QTransform::fromScale(scale, scale).map(ink);
	}
	const QPointF center = rect.center();
	const double middle = !capitals.isEmpty() ? capitals.boundingRect().center().y() * scale : ink.boundingRect().center().y();
	ink.translate(center.x() - ink.boundingRect().center().x(), center.y() - middle);
	return ink;
}

struct IconPiece
{
	QPainterPath path;
	bool filled;
	double strokeWidth;  // 0: not stroked
};

QPainterPath linePath(const QPointF &from, const QPointF &to)
{
	QPainterPath path;
	path.moveTo(from);
	path.lineTo(to);
	return path;
}

// main.transport_icon's drawing for each icon name, in its 32-unit square.
QList<IconPiece> transportIconPieces(const QString &name)
{
	QList<IconPiece> pieces;
	if (name == QLatin1String("settings")) {
		constexpr double kGearCenter = 16.0;
		constexpr int kToothStepDegrees = 45;
		constexpr int kFullTurnDegrees = 360;
		QPainterPath gear;
		gear.addEllipse(QRectF(6, 6, 20, 20));
		const QPainterPath tooth = roundedRectPath(QRectF(-2.5, -14, 5, 7), 1.5);
		for (int angle = 0; angle < kFullTurnDegrees; angle += kToothStepDegrees)
			gear = gear.united(QTransform().translate(kGearCenter, kGearCenter).rotate(angle).map(tooth));
		QPainterPath hole;
		hole.addEllipse(QRectF(11.5, 11.5, 9, 9));
		pieces.append({gear.subtracted(hole), true, 0});
	} else if (name == QLatin1String("album")) {
		pieces.append({roundedRectPath(QRectF(5, 7, 22, 18), 3), false, kIconThinPenWidth});
		pieces.append({linePath(QPointF(11, 7), QPointF(11, 25)), false, kIconThinPenWidth});
	} else if (name == QLatin1String("search")) {
		QPainterPath ring;
		ring.addEllipse(QRectF(5.5, 5.5, 15, 15));
		pieces.append({ring, false, kIconThickPenWidth});
		pieces.append({linePath(QPointF(19.5, 19.5), QPointF(26, 26)), false, kIconThickPenWidth});
	} else if (name == QLatin1String("collapse")) {
		QPainterPath chevron;
		chevron.moveTo(20, 7);
		chevron.lineTo(11, 16);
		chevron.lineTo(20, 25);
		pieces.append({chevron, false, kIconThickPenWidth});
	} else if (name == QLatin1String("clear")) {
		pieces.append({linePath(QPointF(8, 8), QPointF(24, 24)), false, kIconThinPenWidth});
		pieces.append({linePath(QPointF(24, 8), QPointF(8, 24)), false, kIconThinPenWidth});
	} else if (name == QLatin1String("pause")) {
		for (double left : {7.0, 20.0})
			pieces.append({roundedRectPath(QRectF(left, 5, 6, 22), 3), true, 0});
	} else {
		// play, previous, next, eject and back: a filled and outlined triangle, some with a bar.
		QList<QPointF> points{{11, 6}, {25, 16}, {11, 26}};
		if (name == QLatin1String("previous")) {
			points = {{23, 7}, {11, 16}, {23, 25}};
			pieces.append({linePath(QPointF(7, 6), QPointF(7, 26)), false, kIconPenWidth});
		} else if (name == QLatin1String("next")) {
			points = {{9, 7}, {21, 16}, {9, 25}};
			pieces.append({linePath(QPointF(25, 6), QPointF(25, 26)), false, kIconPenWidth});
		} else if (name == QLatin1String("eject")) {
			points = {{8, 18}, {16, 6}, {24, 18}};
			pieces.append({roundedRectPath(QRectF(7, 25, 18, 2), 1), true, kIconPenWidth});
		} else if (name == QLatin1String("back")) {
			points = {{21, 6}, {7, 16}, {21, 26}};
		}
		QPainterPath triangle;
		triangle.moveTo(points[0]);
		for (int index = 1; index < points.size(); ++index)
			triangle.lineTo(points[index]);
		triangle.closeSubpath();
		pieces.append({triangle, true, kIconPenWidth});
	}
	return pieces;
}

} // namespace

QVariantMap buildControlScene(const QJsonObject &sceneJson, const QFont &buttonFont, QStringList &warnings)
{
	const QJsonObject themeJson = sceneJson.value(QStringLiteral("theme")).toObject();
	const Theme theme{
		QColor(themeJson.value(QStringLiteral("themeBackground")).toString()),
		QColor(themeJson.value(QStringLiteral("themeAccent")).toString()),
		QColor(themeJson.value(QStringLiteral("themeHighlight")).toString()),
		QColor(themeJson.value(QStringLiteral("buttonTextColor")).toString()),
		themeJson.value(QStringLiteral("cornerRoundness")).toDouble(),
		themeJson.value(QStringLiteral("uiThickness")).toDouble(),
		sceneJson.value(QStringLiteral("view")).toArray()[0].toDouble(),
	};

	QVariantList fills;
	QVariantList icons;
	for (const QJsonValue &controlValue : sceneJson.value(QStringLiteral("controls")).toArray()) {
		const QJsonObject control = controlValue.toObject();
		const QString type = control.value(QStringLiteral("type")).toString();
		const QRectF widgetRect = rectFrom(control.value(QStringLiteral("rect")));
		if (type == QLatin1String("panel")) {
			// The app's header panels: paint_raised_surface in the theme background at surface depth.
			paintRaisedSurface(fills, theme, widgetRect, theme.background, control.value(QStringLiteral("depth")).toDouble());
		} else if (type == QLatin1String("button")) {
			// ThemedButton.paintEvent for the 'chunky' theme, with text and no icon.
			const bool highlighted = control.value(QStringLiteral("highlighted")).toBool();
			const bool pressed = control.value(QStringLiteral("pressed")).toBool();
			const QColor faceColor = highlighted ? theme.highlight : theme.accent;
			const QRectF outer = widgetRect.adjusted(0, kButtonShadow, 0, -kButtonShadow);  // button_paint_rect
			const QRectF face = paintControl(fills, theme, outer, faceColor, pressed, theme.uiDepth(), -1, true);
			const QString iconName = control.value(QStringLiteral("icon")).toString();
			if (!iconName.isEmpty()) {
				// ThemedButton: the icon at its icon size, shrunk only if the face is smaller, centred, on whole pixels.
				const double iconSize = control.value(QStringLiteral("iconSize")).toDouble();
				const double scale = std::min({1.0, face.width() / std::max(1.0, iconSize), face.height() / std::max(1.0, iconSize)});
				QRectF iconRect(0, 0, iconSize * scale, iconSize * scale);
				iconRect.moveCenter(face.center());
				const QRect iconBox = iconRect.toRect();
				const QColor iconColor(control.value(QStringLiteral("iconColor")).toString());
				QVariantList pieces;
				for (const IconPiece &piece : transportIconPieces(iconName)) {
					const bool stroked = piece.strokeWidth > 0;
					pieces.append(QVariantMap{
						{QStringLiteral("svg"), svgPathData(piece.path, !stroked)},
						{QStringLiteral("fillColor"), piece.filled ? iconColor.name(QColor::HexArgb) : QStringLiteral("transparent")},
						{QStringLiteral("strokeColor"), stroked ? iconColor.name(QColor::HexArgb) : QStringLiteral("transparent")},
						{QStringLiteral("strokeWidth"), stroked ? piece.strokeWidth : -1.0},
						{QStringLiteral("fillRule"), int(piece.path.fillRule())}});
				}
				if (!roundedRectPath(face, theme.cornerRadius(kButtonCornerBase, face.width(), face.height())).contains(QRectF(iconBox)))
					warnings.append(QStringLiteral("icon '%1' reaches past its face; the app would clip it").arg(iconName));
				icons.append(QVariantMap{
					{QStringLiteral("rect"), QVariantMap{{QStringLiteral("x"), iconBox.x()}, {QStringLiteral("y"), iconBox.y()},
						{QStringLiteral("width"), iconBox.width()}, {QStringLiteral("height"), iconBox.height()}}},
					{QStringLiteral("unit"), kIconUnits},
					{QStringLiteral("pixmapSize"), kIconPixmapSize},
					{QStringLiteral("pieces"), pieces}});
				continue;
			}
			// button_text_color(highlighted=True) is themeAccent; plain buttons use buttonTextColor.
			const QColor textColor = highlighted ? theme.accent : theme.buttonText;
			QFont font = buttonFont;
			font.setPixelSize(control.value(QStringLiteral("fontPixelSize")).toInt());
			const QPainterPath text = centeredTextPath(buttonTextRect(theme, face), font, control.value(QStringLiteral("text")).toString());
			// The app clips text to the face. Clipping a path would change it, so check it never needs to.
			const double radius = theme.cornerRadius(kButtonCornerBase, face.width(), face.height());
			if (!roundedRectPath(face, radius).contains(text.boundingRect()))
				warnings.append(QStringLiteral("text '%1' reaches past its face; the app would clip it")
					.arg(control.value(QStringLiteral("text")).toString()));
			fills.append(filledPath(text, textColor));
		} else if (type == QLatin1String("knob")) {
			// KnobIcon.paint: a square face fitted in the box, rounded by the theme's roundness percent.
			const double faceSize = std::max(1.0, std::min(widgetRect.width() - 2 * kControlHeadroom, widgetRect.height() - kControlHeadroom));
			QRectF canvas(0, 0, faceSize + 2 * kControlHeadroom, faceSize + kControlHeadroom);
			canvas.moveCenter(widgetRect.center());
			paintControl(fills, theme, canvas, QColor(control.value(QStringLiteral("accent")).toString()), false,
				theme.uiDepth(), theme.roundness, true);
		}
	}
	return {{QStringLiteral("fills"), fills}, {QStringLiteral("icons"), icons}};
}
