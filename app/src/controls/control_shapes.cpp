#include "control_shapes.h"

#include "controls/raised_shapes.h"
#include "controls/slider_math.h"

#include <QFont>
#include <QFontMetricsF>

#include <QPainterPath>
#include <QRectF>
#include <QTransform>

#include <algorithm>

namespace {
// themes.py
constexpr double kControlHeadroom = 12.0;     // CONTROL_HEADROOM
constexpr double kButtonCornerBase = 12.0;    // corner_radius(12, ...) for buttons
constexpr double kCornerBaseToMaximum = 2.0;  // corner_radius: the base doubled is the most rounding
constexpr double kMaximumPercent = 100.0;
constexpr double kThicknessDepthAtFull = 4.0;  // thickness_depth: px of depth at 100% thickness
constexpr double kMaximumThicknessPercent = 300.0;
// themes.NUMERIC_DEFAULTS: there are no settings for these yet.
constexpr double kCornerRoundnessPercent = 32.0;  // corner_roundness
constexpr double kUiThicknessPercent = 100.0;     // ui_thickness

// main.transport_icon's pens, in its 32-unit square.
constexpr double kIconPenWidth = 4.0;
constexpr double kIconThinPenWidth = 3.5;   // album and clear
constexpr double kIconThickPenWidth = 5.0;  // search and collapse
constexpr double kNoStroke = -1.0;

double uiDepth()
{
	return kThicknessDepthAtFull * std::clamp(kUiThicknessPercent, 0.0, kMaximumThicknessPercent) / kMaximumPercent;
}

double cornerRadius(double base, double width, double height)
{
	const double maximum = std::min({base * kCornerBaseToMaximum, width / 2, height / 2});
	return maximum * std::clamp(kCornerRoundnessPercent, 0.0, kMaximumPercent) / kMaximumPercent;
}

// themes.control_offset: windowCenterX is the middle of the control's rect in the window.
QPointF controlOffset(double windowCenterX, double viewWidth, double depth)
{
	const double position = std::clamp(1 - 2 * windowCenterX / std::max(1.0, viewWidth), -1.0, 1.0);
	return QPointF(position * depth, depth);
}

QVariantMap shape(const QPainterPath &path, bool closeSubpaths = true)
{
	return {{QStringLiteral("svg"), raised::svgPathData(path, closeSubpaths)},
		{QStringLiteral("fillRule"), int(path.fillRule())}};
}

QPainterPath linePath(const QPointF &from, const QPointF &to)
{
	QPainterPath path;
	path.moveTo(from);
	path.lineTo(to);
	return path;
}

QVariantMap iconPiece(const QPainterPath &path, bool filled, double strokeWidth)
{
	QVariantMap piece = shape(path, strokeWidth <= 0);
	piece.insert(QStringLiteral("filled"), filled);
	piece.insert(QStringLiteral("strokeWidth"), strokeWidth);
	return piece;
}
// The shapes themes.paint_control fills for a control painted in rect (the widget's coordinates; the widget's left
// edge is at windowX in a window viewWidth wide): shadow, body (not when pressed) and face, as {svg, fillRule}.
// roundingPercent < 0: the corner_radius(12, ...) of buttons; otherwise that share of half the face's shorter side.
// face is set to the face's rect.
QVariantMap paintControl(const QRectF &rect, double windowX, double viewWidth, bool pressed, double roundingPercent,
	QRectF *faceRect)
{
	const double depth = uiDepth();
	const QPointF offset = controlOffset(windowX + rect.center().x(), viewWidth, depth);
	const QRectF headroomFace = rect.adjusted(kControlHeadroom, kControlHeadroom, -kControlHeadroom, 0);
	const QRectF raisedFace = headroomFace.translated(-offset);
	const QRectF face = pressed ? headroomFace : raisedFace;
	const double radius = roundingPercent < 0 ? cornerRadius(kButtonCornerBase, face.width(), face.height())
		: std::min(face.width(), face.height()) / 2 * roundingPercent / kMaximumPercent;
	const QPointF bodyOffset = pressed ? QPointF() : offset;
	const QPointF shadowOffset = raised::controlShadow(depth);
	QVariantMap result{{QStringLiteral("face"), shape(raised::roundedRectPath(face, radius))}};
	// No shadow or no body: nothing (undefined in QML), so nothing is drawn.
	result.insert(QStringLiteral("shadow"), shadowOffset.isNull() ? QVariant()
		: QVariant(shape(raised::controlShadowBody(face.width(), face.height(), radius, bodyOffset.x(), bodyOffset.y(),
			shadowOffset.x(), shadowOffset.y()).translated(face.topLeft()))));
	result.insert(QStringLiteral("body"), pressed ? QVariant()
		: QVariant(shape(raised::controlBody(raisedFace.width(), raisedFace.height(), radius, offset.x(), offset.y())
			.translated(raisedFace.topLeft()))));
	if (faceRect)
		*faceRect = face;
	return result;
}

// paintControl's roundingPercent for buttons' corner_radius(12, ...).
constexpr double kButtonRounding = -1.0;
// ThemeSlider and TimelineSlider: the knob's face is at most the handle less the headroom on each side and on top.
constexpr double kHeadroomSides = 2.0;
// themes.GROOVE_ROUNDNESS_SCALE: thin grooves round this much faster than the corner roundness.
constexpr double kGrooveRoundnessScale = 1.875;
// open_case.track_list_border (desktop): the rim around the booklet's paper.
constexpr double kTrackListBorder = 13.0;
// TrackListBackground.paintEvent: the paper's corners are the rim's less the border, but at least this share of them.
constexpr double kPaperRadiusShare = 0.5;
// themes.SURFACE_MAX_DEPTH: raised surfaces (and the booklet's sunken well) are at most this deep.
constexpr double kSurfaceMaxDepth = 4.0;
// TimelineSlider.timestamp_path draws the time in the app font at this weight.
constexpr int kTimeFontWeight = QFont::Bold;
}  // namespace

QVariantMap ControlShapes::button(qreal windowX, qreal width, qreal height, qreal viewWidth, bool pressed,
	bool centerFlatFace, qreal iconSize) const
{
	// button_paint_rect
	QRectF rect = QRectF(0, 0, width, height).adjusted(0, raised::kButtonShadow, 0, -raised::kButtonShadow);
	if (centerFlatFace)
		rect.adjust(0, 0, 0, -kControlHeadroom);
	QRectF face;
	QVariantMap result = paintControl(rect, windowX, viewWidth, pressed, kButtonRounding, &face);
	// ThemedButton.paintEvent: the icon at its size, shrunk only if the face is smaller, centred, on whole pixels.
	const double scale = std::min({1.0, face.width() / std::max(1.0, iconSize), face.height() / std::max(1.0, iconSize)});
	QRectF iconRect(0, 0, iconSize * scale, iconSize * scale);
	iconRect.moveCenter(face.center());
	const QRect iconBox = iconRect.toRect();
	result.insert(QStringLiteral("iconRect"), QRectF(iconBox));
	return result;
}

QVariantMap ControlShapes::knob(qreal windowX, qreal handleWidth, qreal handleHeight, qreal viewWidth) const
{
	// KnobIcon.paint: the face as big as fits, centred in the handle, never pressed, rounded by the corner roundness.
	const double faceSize = std::max(1.0, std::min(handleWidth - kHeadroomSides * kControlHeadroom,
		handleHeight - kControlHeadroom));
	QRectF canvas(0, 0, faceSize + kHeadroomSides * kControlHeadroom, faceSize + kControlHeadroom);
	canvas.moveCenter(QRectF(0, 0, handleWidth, handleHeight).center());
	return paintControl(canvas, windowX, viewWidth, false, kCornerRoundnessPercent, nullptr);
}

QVariantMap ControlShapes::control(qreal windowX, qreal width, qreal height, qreal viewWidth) const
{
	QRectF face;
	QVariantMap result = paintControl(QRectF(0, 0, width, height), windowX, viewWidth, false, kButtonRounding, &face);
	result.insert(QStringLiteral("faceRect"), face);
	return result;
}

QVariantMap ControlShapes::textInk(const QString &text, const QString &family, int pixelSize) const
{
	QFont font(family);
	font.setPixelSize(pixelSize);
	font.setWeight(QFont::Normal);
	const QFontMetricsF metrics(font);
	const QRectF bounds = metrics.tightBoundingRect(text);
	return {{QStringLiteral("x"), bounds.x()}, {QStringLiteral("y"), bounds.y()}, {QStringLiteral("width"), bounds.width()},
		{QStringLiteral("height"), bounds.height()}, {QStringLiteral("ascent"), metrics.ascent()},
		{QStringLiteral("fontHeight"), metrics.height()}};
}

QVariantMap ControlShapes::booklet(qreal windowX, qreal width, qreal height, qreal viewWidth) const
{
	// TrackListBackground.paintEvent: the rim is a raised control painted without its own shadow; the shadow
	// (TrackListBackground.shadow) is drawn under the booklet by the open album.
	const QRectF rect = QRectF(0, 0, width, height).adjusted(0, raised::kButtonShadow, 0, -raised::kButtonShadow);
	QRectF face;
	QVariantMap result = paintControl(rect, windowX, viewWidth, false, kButtonRounding, &face);
	const double outer = ::cornerRadius(kButtonCornerBase, face.width(), face.height());
	// current_well_offset: the lean of a raised surface over the whole booklet, on whole pixels.
	const QPointF well = controlOffset(windowX + width / 2, viewWidth, std::min(uiDepth(), kSurfaceMaxDepth));
	result.insert(QStringLiteral("faceRect"), face);
	result.insert(QStringLiteral("border"), kTrackListBorder);
	result.insert(QStringLiteral("paperRadius"), std::max(outer - kTrackListBorder, outer * kPaperRadiusShare));
	result.insert(QStringLiteral("wellOffset"), QPointF(raised::pythonRound(well.x()), raised::pythonRound(well.y())));
	return result;
}

QVariantMap ControlShapes::bookletWell(const QRectF &paper, qreal radius, const QPointF &wellOffset) const
{
	// The well's wall fills the paper's rounded rect; the paper is that rect moved by the well offset, cut to it.
	const QPainterPath wall = raised::roundedRectPath(paper, radius);
	return {{QStringLiteral("wall"), shape(wall)},
		{QStringLiteral("paper"), shape(wall.intersected(raised::roundedRectPath(paper.translated(wellOffset), radius)))}};
}

qreal ControlShapes::cornerRadius(qreal base, qreal width, qreal height) const
{
	return ::cornerRadius(base, width, height);
}

qreal ControlShapes::grooveRadius(qreal width, qreal height) const
{
	const double amount = std::clamp(kCornerRoundnessPercent, 0.0, kMaximumPercent);
	return std::min(width, height) / 2 * std::min(1.0, amount * kGrooveRoundnessScale / kMaximumPercent);
}

qreal ControlShapes::pythonRound(qreal value) const
{
	return raised::pythonRound(value);
}

int ControlShapes::sliderPosition(int minimum, int maximum, int value, int span) const
{
	return sliders::positionFromValue(minimum, maximum, value, span);
}

int ControlShapes::sliderValue(int minimum, int maximum, int position, int span) const
{
	return sliders::valueFromPosition(minimum, maximum, position, span);
}

QVariantMap ControlShapes::textPath(const QString &text, const QString &family, int pixelSize, qreal centerX,
	qreal centerY) const
{
	QFont font(family);
	font.setPixelSize(pixelSize);
	font.setWeight(QFont::Weight(kTimeFontWeight));
	QPainterPath path;
	path.setFillRule(Qt::WindingFill);
	path.addText(0, 0, font, text);
	path.translate(QPointF(centerX, centerY) - path.boundingRect().center());
	return shape(path);
}

QVariantList ControlShapes::icon(const QString &name) const
{
	QVariantList pieces;
	if (name == QLatin1String("settings")) {
		constexpr double kGearCenter = 16.0;
		constexpr int kToothStepDegrees = 45;
		constexpr int kFullTurnDegrees = 360;
		QPainterPath gear;
		gear.addEllipse(QRectF(6, 6, 20, 20));
		const QPainterPath tooth = raised::roundedRectPath(QRectF(-2.5, -14, 5, 7), 1.5);
		for (int angle = 0; angle < kFullTurnDegrees; angle += kToothStepDegrees)
			gear = gear.united(QTransform().translate(kGearCenter, kGearCenter).rotate(angle).map(tooth));
		QPainterPath hole;
		hole.addEllipse(QRectF(11.5, 11.5, 9, 9));
		pieces.append(iconPiece(gear.subtracted(hole), true, kNoStroke));
	} else if (name == QLatin1String("album")) {
		pieces.append(iconPiece(raised::roundedRectPath(QRectF(5, 7, 22, 18), 3), false, kIconThinPenWidth));
		pieces.append(iconPiece(linePath(QPointF(11, 7), QPointF(11, 25)), false, kIconThinPenWidth));
	} else if (name == QLatin1String("search")) {
		QPainterPath ring;
		ring.addEllipse(QRectF(5.5, 5.5, 15, 15));
		pieces.append(iconPiece(ring, false, kIconThickPenWidth));
		pieces.append(iconPiece(linePath(QPointF(19.5, 19.5), QPointF(26, 26)), false, kIconThickPenWidth));
	} else if (name == QLatin1String("collapse")) {
		QPainterPath chevron;
		chevron.moveTo(20, 7);
		chevron.lineTo(11, 16);
		chevron.lineTo(20, 25);
		pieces.append(iconPiece(chevron, false, kIconThickPenWidth));
	} else if (name == QLatin1String("clear")) {
		pieces.append(iconPiece(linePath(QPointF(8, 8), QPointF(24, 24)), false, kIconThinPenWidth));
		pieces.append(iconPiece(linePath(QPointF(24, 8), QPointF(8, 24)), false, kIconThinPenWidth));
	} else if (name == QLatin1String("pause")) {
		for (double left : {7.0, 20.0})
			pieces.append(iconPiece(raised::roundedRectPath(QRectF(left, 5, 6, 22), 3), true, kNoStroke));
	} else {
		// play, previous, next, eject and back: a filled and outlined triangle, some with a bar.
		QList<QPointF> points{{11, 6}, {25, 16}, {11, 26}};
		if (name == QLatin1String("previous")) {
			points = {{23, 7}, {11, 16}, {23, 25}};
			pieces.append(iconPiece(linePath(QPointF(7, 6), QPointF(7, 26)), false, kIconPenWidth));
		} else if (name == QLatin1String("next")) {
			points = {{9, 7}, {21, 16}, {9, 25}};
			pieces.append(iconPiece(linePath(QPointF(25, 6), QPointF(25, 26)), false, kIconPenWidth));
		} else if (name == QLatin1String("eject")) {
			points = {{8, 18}, {16, 6}, {24, 18}};
			pieces.append(iconPiece(raised::roundedRectPath(QRectF(7, 25, 18, 2), 1), true, kIconPenWidth));
		} else if (name == QLatin1String("back")) {
			points = {{21, 6}, {7, 16}, {21, 26}};
		}
		QPainterPath triangle;
		triangle.moveTo(points.first());
		for (qsizetype index = 1; index < points.size(); ++index)
			triangle.lineTo(points.at(index));
		triangle.closeSubpath();
		pieces.append(iconPiece(triangle, true, kIconPenWidth));
	}
	return pieces;
}

QColor ControlShapes::darker(const QColor &color, int percent) const
{
	return color.darker(percent);
}

QColor ControlShapes::shadowColor(const QColor &background) const
{
	return raised::shadowColor(background);
}
