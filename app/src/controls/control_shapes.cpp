#include "control_shapes.h"

#include "controls/raised_shapes.h"
#include "controls/slider_math.h"

#include <QFont>
#include <QFontMetricsF>

#include <QPainterPath>
#include <QRectF>
#include <QTransform>

#include <algorithm>
#include <limits>

namespace {
// themes.py
constexpr double kControlHeadroom = 12.0;     // CONTROL_HEADROOM
constexpr double kButtonCornerBase = 12.0;    // corner_radius(12, ...) for buttons
constexpr double kCornerBaseToMaximum = 2.0;  // corner_radius: the base doubled is the most rounding
constexpr double kMaximumPercent = 100.0;
constexpr double kThicknessDepthAtFull = 4.0;  // thickness_depth: px of depth at 100% thickness
constexpr double kMaximumThicknessPercent = 300.0;
// themes.NUMERIC_DEFAULTS: what the roundness and thickness start at, before the settings set them.
constexpr double kDefaultCornerRoundnessPercent = 32.0;  // corner_roundness
constexpr double kDefaultThicknessPercent = 100.0;       // ui_thickness

// The corner roundness now (ControlShapes::cornerRoundness), shared by every shape built here.
double cornerRoundnessPercent = kDefaultCornerRoundnessPercent;
// The button thickness now (ControlShapes::thickness).
double thicknessPercent = kDefaultThicknessPercent;
// The Button size setting's scale now (ControlShapes::buttonScale).
double currentButtonScale = 1.0;

// main.transport_icon's pens, in its 32-unit square.
constexpr double kIconPenWidth = 4.0;
constexpr double kIconThinPenWidth = 3.5;   // clear
constexpr double kIconThickPenWidth = 5.0;  // search and collapse
constexpr double kNoStroke = -1.0;
// theme_settings.SettingResetIcon's pen, in its 32-unit square.
constexpr double kResetIconPenWidth = 3.0;

double uiDepth()
{
	return kThicknessDepthAtFull * std::clamp(thicknessPercent, 0.0, kMaximumThicknessPercent) / kMaximumPercent;
}

double cornerRadius(double base, double width, double height)
{
	const double maximum = std::min({base * kCornerBaseToMaximum, width / 2, height / 2});
	return maximum * std::clamp(cornerRoundnessPercent, 0.0, kMaximumPercent) / kMaximumPercent;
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
	QRectF *faceRect, double maxDepth = std::numeric_limits<double>::infinity(), double growth = 1)
{
	// themes.ui_depth(widget): no deeper than the cap a parent sets (maxThickness: the title bar's controls), times
	// the growth while it springs up from flat (thicknessGrowth), never below flat.
	const double depth = std::min(uiDepth(), maxDepth) * std::max(0.0, growth);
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
// open_case.track_list_border: the rim around the booklet's paper, narrower on Android.
#ifdef Q_OS_ANDROID
constexpr double kTrackListBorder = 8.0;
#else
constexpr double kTrackListBorder = 13.0;
#endif
// TrackListBackground.paintEvent: the paper's corners are the rim's less the border, but at least this share of them.
constexpr double kPaperRadiusShare = 0.5;
// themes.SURFACE_MAX_DEPTH: raised surfaces (and the booklet's sunken well) are at most this deep.
constexpr double kSurfaceMaxDepth = 4.0;
// TimelineSlider.timestamp_path draws the time in the app font at this weight.
}  // namespace

QVariantMap ControlShapes::button(qreal windowX, qreal width, qreal height, qreal viewWidth, bool pressed,
	bool centerFlatFace, qreal iconSize, qreal maxDepth, qreal growth) const
{
	// button_paint_rect
	QRectF rect = QRectF(0, 0, width, height).adjusted(0, raised::kButtonShadow, 0, -raised::kButtonShadow);
	if (centerFlatFace)
		rect.adjust(0, 0, 0, -kControlHeadroom);
	QRectF face;
	QVariantMap result = paintControl(rect, windowX, viewWidth, pressed, kButtonRounding, &face, maxDepth, growth);
	// ThemedButton.paintEvent: the icon at its size, shrunk only if the face is smaller, centred, on whole pixels.
	const double scale = std::min({1.0, face.width() / std::max(1.0, iconSize), face.height() / std::max(1.0, iconSize)});
	QRectF iconRect(0, 0, iconSize * scale, iconSize * scale);
	iconRect.moveCenter(face.center());
	const QRect iconBox = iconRect.toRect();
	result.insert(QStringLiteral("iconRect"), QRectF(iconBox));
	result.insert(QStringLiteral("faceRect"), face);
	return result;
}

QVariantMap ControlShapes::knob(qreal windowX, qreal handleWidth, qreal handleHeight, qreal viewWidth,
	qreal maxDepth) const
{
	// KnobIcon.paint: the face as big as fits, centred in the handle, never pressed, rounded by the corner roundness.
	const double faceSize = std::max(1.0, std::min(handleWidth - kHeadroomSides * kControlHeadroom,
		handleHeight - kControlHeadroom));
	QRectF canvas(0, 0, faceSize + kHeadroomSides * kControlHeadroom, faceSize + kControlHeadroom);
	canvas.moveCenter(QRectF(0, 0, handleWidth, handleHeight).center());
	QRectF face;
	QVariantMap result = paintControl(canvas, windowX, viewWidth, false, cornerRoundnessPercent, &face, maxDepth);
	result.insert(QStringLiteral("faceRect"), face);
	return result;
}

QVariantMap ControlShapes::control(qreal windowX, qreal width, qreal height, qreal viewWidth) const
{
	QRectF face;
	QVariantMap result = paintControl(QRectF(0, 0, width, height), windowX, viewWidth, false, kButtonRounding, &face);
	result.insert(QStringLiteral("faceRect"), face);
	return result;
}

QVariantMap ControlShapes::controlIn(const QRectF &rect, qreal windowX, qreal viewWidth, bool pressed) const
{
	QRectF face;
	QVariantMap result = paintControl(rect, windowX, viewWidth, pressed, kButtonRounding, &face);
	result.insert(QStringLiteral("faceRect"), face);
	return result;
}

QVariantMap ControlShapes::checkBox(qreal windowX, qreal height, qreal viewWidth, bool pressed) const
{
	// ChunkyCheckBox.paintEvent: a box of 30 px at the button scale with the headroom around it, centred down the
	// control above its shadow, rounded as corner_radius(7, ...) of the box; the tick drawn in the box's 30-unit
	// square scaled to the box (its pen too: tickScale).
	constexpr double kBoxUnits = 30.0;
	constexpr double kBoxCornerBase = 7.0;
	const double boxSize = kBoxUnits * currentButtonScale;
	const QRectF outer(0, (height - boxSize - kControlHeadroom - raised::kButtonShadow) / 2,
		boxSize + 2 * kControlHeadroom, boxSize + kControlHeadroom);
	const double rounding = ::cornerRadius(kBoxCornerBase, boxSize, boxSize) / (boxSize / 2) * kMaximumPercent;
	QRectF face;
	QVariantMap result = paintControl(outer, windowX, viewWidth, pressed, rounding, &face);
	QPainterPath tick;
	tick.moveTo(8, 13.5);
	tick.lineTo(13, 18.5);
	tick.lineTo(22, 8.5);
	const double tickScale = boxSize / kBoxUnits;
	tick = QTransform::fromScale(tickScale, tickScale).map(tick);
	result.insert(QStringLiteral("tick"), shape(tick.translated(face.topLeft()), false));
	// The tick's span, for the keyboard focus underline beneath it.
	result.insert(QStringLiteral("tickRect"), tick.translated(face.topLeft()).boundingRect());
	result.insert(QStringLiteral("tickScale"), tickScale);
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
	// TrackListBackground.shadow: cast even at no thickness (then it is the face's own shape), as the open album
	// floats it FLOATING_SHADOW away.
	const double depth = uiDepth();
	const QPointF bodyOffset = controlOffset(windowX + rect.center().x(), viewWidth, depth);
	const QPointF shadowOffset = raised::controlShadow(depth);
	result.insert(QStringLiteral("shadow"), shape(raised::controlShadowBody(face.width(), face.height(), outer,
		bodyOffset.x(), bodyOffset.y(), shadowOffset.x(), shadowOffset.y()).translated(face.topLeft())));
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

qreal ControlShapes::grooveRadius(qreal width, qreal height, qreal faster) const
{
	const double amount = std::clamp(cornerRoundnessPercent, 0.0, kMaximumPercent);
	return std::min(width, height) / 2 * std::min(1.0, amount * kGrooveRoundnessScale * faster / kMaximumPercent);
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
	qreal centerY, bool bold) const
{
	QFont font(family);
	font.setPixelSize(pixelSize);
	font.setBold(bold);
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
		// A jewel case drawn as the album size icons draw theirs (AlbumScaleIcon, the user's request): their large
		// case (19.3 x 17, pen and corners 1.5, the spine a fifth of the width, filled) scaled to 22 units wide and
		// centred in the icon's square.
		constexpr double kIconUnits = 32.0;
		constexpr double kCaseWidth = 22.0;
		constexpr double kScaleCaseWidth = 19.3;
		constexpr double kScaleCaseHeight = 17.0;
		constexpr double kScalePen = 1.5;
		constexpr double kSpineShare = 0.2;
		const double scale = kCaseWidth / kScaleCaseWidth;
		const double caseHeight = kScaleCaseHeight * scale;
		const QRectF jewelCase((kIconUnits - kCaseWidth) / 2, (kIconUnits - caseHeight) / 2, kCaseWidth, caseHeight);
		const double pen = kScalePen * scale;
		const QPainterPath outline = raised::roundedRectPath(jewelCase, kScalePen * scale);
		const double spine = jewelCase.x() + jewelCase.width() * kSpineShare;
		QPainterPath spineRoom;
		spineRoom.addRect(QRectF(jewelCase.x() - pen, jewelCase.y() - pen, spine - jewelCase.x() + pen,
			jewelCase.height() + 2 * pen));
		pieces.append(iconPiece(outline.intersected(spineRoom), true, kNoStroke));
		pieces.append(iconPiece(outline, false, pen));
		pieces.append(iconPiece(linePath(QPointF(spine, jewelCase.top()), QPointF(spine, jewelCase.bottom())), false, pen));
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
	} else if (name == QLatin1String("reset")) {
		// theme_settings.SettingResetIcon: an arc turning back on itself, with an arrowhead at its start.
		constexpr double kArcStartDegrees = 160.0;
		constexpr double kArcSweepDegrees = -300.0;
		const QRectF circle(6, 6, 20, 20);
		QPainterPath arc;
		arc.arcMoveTo(circle, kArcStartDegrees);
		arc.arcTo(circle, kArcStartDegrees, kArcSweepDegrees);
		pieces.append(iconPiece(arc, false, kResetIconPenWidth));
		QPainterPath head;
		head.moveTo(7, 5);
		head.lineTo(6, 13);
		head.lineTo(14, 13);
		pieces.append(iconPiece(head, false, kResetIconPenWidth));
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

namespace {
// themes.py: ChunkyBrand and the lettering it paints.
constexpr double kLogoBackgroundHeight = 1.8;  // LOGO_BACKGROUND_HEIGHT
constexpr double kLogoMaxDepth = 12.0;         // LOGO_MAX_DEPTH
constexpr double kLogoBackgroundTrim = 2.0;    // LOGO_BACKGROUND_TRIM
constexpr double kLogoVerticalOffset = -2.0;   // LOGO_VERTICAL_OFFSET
constexpr int kShadowStepsPerPixel = 2;        // SHADOW_STEPS_PER_PX
constexpr double kExtrusionStep = 0.5;         // lettering_body: a copy of the letters every half pixel down
}  // namespace

QVariantMap ControlShapes::logo(const QString &text, const QString &family, int pixelSize) const
{
	QFont font(family);
	font.setPixelSize(pixelSize);
	font.setBold(true);
	QPainterPath letters;
	letters.addText(0, 0, font, text);
	const double depth = uiDepth();
	// lettering_body: the letters and a copy every half pixel down to the depth; drawn as one shape, so the copies
	// never darken each other.
	QPainterPath body = letters;
	body.setFillRule(Qt::WindingFill);
	const int bodySteps = std::max(1, int(std::nearbyint(depth / kExtrusionStep)));
	for (int step = 1; step <= bodySteps; ++step)
		body.addPath(letters.translated(0, std::min(depth, step * kExtrusionStep)));
	// Qt Quick fills one outline, so the copies are merged (the Python app fills them with the winding rule, which
	// covers the same area). The shadow is built from the merged body: merging every copy of every copy at once
	// took minutes at the thickest setting.
	const QPainterPath mergedBody = body.simplified();
	// lettering_shadow: the body moved toward the shadow's offset in steps, starting a pixel out.
	QPainterPath shadow;
	shadow.setFillRule(Qt::WindingFill);
	const QPointF offset = raised::controlShadow(depth);
	if (!offset.isNull()) {
		const int steps = std::max(1, int(std::ceil(std::max(std::abs(offset.x()), std::abs(offset.y())) * kShadowStepsPerPixel)));
		for (int step = std::min(steps, kShadowStepsPerPixel); step <= steps; ++step)
			shadow.addPath(mergedBody.translated(offset * (double(step) / steps)));
	}
	const QRectF bounds = letters.boundingRect();
	// background_rect's height, and lettering_position's base: the middle of the face at the default thickness
	// (the face is the background less the depth, raised_surface_face), half the trim and half the depth down.
	const double backgroundHeight = std::ceil(bounds.height() * kLogoBackgroundHeight + kLogoMaxDepth) - kLogoBackgroundTrim;
	const double defaultDepth = kThicknessDepthAtFull;
	const double defaultFaceDepth = std::min(defaultDepth, kSurfaceMaxDepth);
	const double base = (backgroundHeight - defaultFaceDepth) / 2 + kLogoBackgroundTrim / 2 + defaultDepth / 2;
	return {{QStringLiteral("face"), shape(letters)}, {QStringLiteral("body"), shape(mergedBody)},
		{QStringLiteral("shadow"), shape(shadow.simplified())},
		{QStringLiteral("bounds"), bounds}, {QStringLiteral("depth"), depth},
		{QStringLiteral("shadowOffsetY"), offset.y()},
		{QStringLiteral("backgroundHeight"), backgroundHeight},
		// ChunkyBrand.sizeHint off the frame: the raised background, its trim and the shadow at LOGO_MAX_DEPTH.
		{QStringLiteral("raisedHeight"), std::ceil(backgroundHeight + kLogoBackgroundTrim
			+ raised::controlShadow(kLogoMaxDepth).y())},
		{QStringLiteral("originY"), base - depth - bounds.center().y() + kLogoVerticalOffset}};
}

QVariantMap ControlShapes::fontMetrics(const QString &family, int pixelSize, bool bold) const
{
	QFont font(family);
	font.setPixelSize(pixelSize);
	font.setBold(bold);
	const QFontMetrics metrics(font);
	return {{QStringLiteral("height"), metrics.height()}, {QStringLiteral("ascent"), metrics.ascent()},
		{QStringLiteral("descent"), metrics.descent()}, {QStringLiteral("capHeight"), metrics.capHeight()}};
}

namespace {
QFont interfaceFont(const QString &family, int pixelSize, bool bold)
{
	QFont font(family);
	font.setPixelSize(std::max(1, pixelSize));
	font.setBold(bold);
	return font;
}

QRectF textBounds(const QString &text, const QFont &font)
{
	QPainterPath path;
	path.addText(0, 0, font, text);
	return path.boundingRect();
}

// themes.button_text_rect: the face less a padding that grows with the rounding, and the dropdown's arrow room.
constexpr double kButtonTextCornerBase = 12.0;
constexpr double kButtonTextPaddingLeast = 4.0;
constexpr double kButtonTextPaddingMost = 10.0;
constexpr double kButtonTextPaddingPerRadius = 0.3;
constexpr double kButtonTextPaddingBase = 3.0;
constexpr double kButtonTextPaddingShare = 0.22;
constexpr double kDropdownArrowRoom = 28.0;

// The text keeps its size whatever the face's width (the user's design; Python's ButtonTextSizing shrank every
// button's text to the tightest one's room): when the text is wider than Python's room, the room's sides move out
// toward the face's edges, down to the least padding, centred as before. textWidth < 0: Python's room.
QRectF buttonTextRect(const QRectF &face, bool dropdown, double textWidth = -1)
{
	const double radius = cornerRadius(kButtonTextCornerBase, face.width(), face.height());
	const double padding = std::max(kButtonTextPaddingLeast,
		std::min(kButtonTextPaddingMost, radius * kButtonTextPaddingPerRadius + kButtonTextPaddingBase));
	const double arrowRoom = dropdown ? kDropdownArrowRoom : 0;
	double horizontal = std::min(padding, face.width() * kButtonTextPaddingShare);
	const double room = face.width() - 2 * horizontal - arrowRoom;
	if (textWidth > room)
		horizontal = std::max(kButtonTextPaddingLeast, std::min(padding, (face.width() - arrowRoom - textWidth) / 2));
	const double vertical = std::min(padding, face.height() * kButtonTextPaddingShare);
	return face.adjusted(horizontal, vertical, -horizontal - arrowRoom, -vertical);
}
}  // namespace

int ControlShapes::textAdvance(const QString &text, const QString &family, int pixelSize, bool bold) const
{
	return QFontMetrics(interfaceFont(family, pixelSize, bold)).horizontalAdvance(text);
}

int ControlShapes::labelWidth(const QString &text, const QString &family, int pixelSize, bool bold) const
{
	return QFontMetrics(interfaceFont(family, pixelSize, bold)).boundingRect(QRect(), Qt::AlignLeft, text).width();
}

int ControlShapes::wrappedTextHeight(const QString &text, const QString &family, int pixelSize, int width,
	bool bold) const
{
	// Taller than any text gets, so only the width limits it.
	constexpr int kUnlimitedHeight = 1 << 20;
	return QFontMetrics(interfaceFont(family, pixelSize, bold))
		.boundingRect(QRect(0, 0, std::max(1, width), kUnlimitedHeight), Qt::TextWordWrap, text).height();
}

int ControlShapes::wrappedTextWidth(const QString &text, const QString &family, int pixelSize, int width,
	bool bold) const
{
	constexpr int kUnlimitedHeight = 1 << 20;
	return QFontMetrics(interfaceFont(family, pixelSize, bold))
		.boundingRect(QRect(0, 0, std::max(1, width), kUnlimitedHeight), Qt::TextWordWrap, text).width();
}

int ControlShapes::fittedButtonTextSize(const QString &text, const QString &family, int requested,
	const QRectF &face, bool dropdown, bool bold) const
{
	// ButtonTextSizing.refresh for one button's text: the largest size up to the requested one that fits, by its
	// height only: the width never makes text smaller (the user's design); the room widens instead, and the layouts
	// keep a button at least as wide as its text (leastButtonWidth).
	const QRectF room = buttonTextRect(face, dropdown);
	if (text.isEmpty() || room.height() <= 0)
		return requested;
	const QRectF bounds = textBounds(text, interfaceFont(family, requested, bold));
	const double scale = std::min(1.0, room.height() / std::max(1.0, bounds.height()));
	int size = std::max(1, std::min(requested, int(requested * scale)));
	while (size > 1) {
		const QRectF shrunk = textBounds(text, interfaceFont(family, size, bold));
		if (shrunk.height() <= room.height())
			break;
		--size;
	}
	return size;
}

qreal ControlShapes::leastButtonWidth(const QString &text, const QString &family, int pixelSize, bool bold) const
{
	// The face (the button less a headroom on both sides) holds the text's letters and the least padding both sides.
	if (text.isEmpty())
		return 0;
	const double letters = textBounds(text, interfaceFont(family, pixelSize, bold)).width();
	return std::ceil(letters + 2 * kButtonTextPaddingLeast) + 2 * kControlHeadroom;
}

QVariantMap ControlShapes::buttonText(const QString &text, const QString &family, int pixelSize, const QRectF &face,
	bool dropdown, bool bold) const
{
	// ThemedComboBox.paintEvent: readable_text, then draw_centered_text with fit. The text keeps its size: the room
	// widens toward the face's edges for it, and a dropdown's text is elided to the room rather than shrunk (the
	// user's design). Only text wider than the face less the least padding is still shrunk, as a last resort.
	const QFont font = interfaceFont(family, pixelSize, bold);
	const double textWidth = textBounds(text, font).width();
	const QRectF room = buttonTextRect(face, dropdown, textWidth);
	QString shown = text;
	if (dropdown && textWidth > room.width())
		shown = QFontMetrics(font).elidedText(text, Qt::ElideRight, std::max(1, int(room.width())));
	QPainterPath ink;
	ink.setFillRule(Qt::WindingFill);
	ink.addText(0, 0, font, shown);
	QPainterPath capitals;
	capitals.addText(0, 0, font, QStringLiteral("H"));
	double scale = 1;
	if (!ink.isEmpty()) {
		const QRectF bounds = ink.boundingRect();
		scale = std::min({1.0, std::max(0.0, room.width()) / std::max(1.0, bounds.width()),
			std::max(0.0, room.height()) / std::max(1.0, bounds.height())});
		ink = QTransform::fromScale(scale, scale).map(ink);
	}
	const double middle = capitals.isEmpty() ? ink.boundingRect().center().y() : capitals.boundingRect().center().y() * scale;
	const QPointF center = room.center();
	ink.translate(center.x() - ink.boundingRect().center().x(), center.y() - middle);
	// For the keyboard focus underline: the drawn text's span across, and the bottom of its line (its baseline and
	// the font's descent, at the scale it was shrunk to).
	const QRectF inkBounds = ink.boundingRect();
	const double lineBottom = center.y() - middle + QFontMetricsF(font).descent() * scale;
	return {{QStringLiteral("path"), shape(ink)}, {QStringLiteral("textRect"), room},
		{QStringLiteral("inkLeft"), inkBounds.left()}, {QStringLiteral("inkWidth"), inkBounds.width()},
		{QStringLiteral("lineBottom"), lineBottom}, {QStringLiteral("scale"), scale}};
}

QVariantMap ControlShapes::centeredText(const QString &text, const QString &family, int pixelSize, qreal centerX,
	qreal centerY, bool bold) const
{
	QFont font(family);
	font.setPixelSize(pixelSize);
	font.setBold(bold);
	QPainterPath ink;
	ink.setFillRule(Qt::WindingFill);
	ink.addText(0, 0, font, text);
	// Across, the letters are centred; up and down, the capitals are, so descenders never shift the line.
	QPainterPath capitals;
	capitals.addText(0, 0, font, QStringLiteral("H"));
	const QRectF bounds = ink.boundingRect();
	const double middle = capitals.isEmpty() ? bounds.center().y() : capitals.boundingRect().center().y();
	ink.translate(centerX - bounds.center().x(), centerY - middle);
	return {{QStringLiteral("path"), shape(ink)}, {QStringLiteral("inkWidth"), bounds.width()},
		{QStringLiteral("capHeight"), QFontMetricsF(font).capHeight()}};
}

namespace {
// main.py: BROWSER_PADDING, the bottom padding of update_padding's style,
// FOLDER_SCROLLBAR_MIN_HEIGHT, BROWSER_SCROLLBAR_TUCK; themes.BUTTON_SHADOW.
constexpr double kBrowserPadding = 16.0;
constexpr double kBrowserBottomPadding = 14.0;
constexpr double kFolderScrollBarMinHeight = 120.0;
// The gap at rest (thickness 0) between a scroll bar's knob face and the ends of the list or the albums' area it
// scrolls: the same 18 px as the bars' sides (user's choice; Python's are about 41, 32 and 24).
constexpr double kScrollBarEndGap = 18.0;
// One more than Python's 11 (user's choice): the strip from the window's edge to the list's rim is then 60 px,
// which leaves the scroll bar's 24 px face 18 whole pixels of gap on each side.
constexpr double kBrowserScrollBarTuck = 12.0;
constexpr double kButtonShadow = 9.0;
// themes.SCROLLBAR_STYLE: QScrollBar:vertical { width: 60px; margin: 12px 6px; }.
constexpr double kScrollBarWidth = 60.0;
constexpr double kScrollBarGrooveEnd = 12.0;
constexpr double kScrollBarGrooveSide = 6.0;
// FolderBrowser: corner_radius(8, ...) for the well.
constexpr double kWellCornerBase = 8.0;
// folder_search: SEARCH_FACE_HEIGHT (at button_scale 1) and SEARCH_ICON_SHARE.
constexpr double kSearchFaceHeight = 28.0;
constexpr double kSearchIconShare = 0.62;

double pythonRounded(double value) { return std::nearbyint(value); }  // Python's round: halves to even
}  // namespace

QVariantMap ControlShapes::searchBar() const
{
	// FolderSearchBar.face_height: SEARCH_FACE_HEIGHT at the button scale.
	const double face = pythonRounded(kSearchFaceHeight * currentButtonScale);
	const double iconMargin = pythonRounded(face * (1 - kSearchIconShare) / 2);
	return {{QStringLiteral("faceHeight"), face},
		{QStringLiteral("height"), face + 2 * kControlHeadroom + 2 * kButtonShadow},
		{QStringLiteral("collapsedWidth"), face + 2 * kControlHeadroom},
		{QStringLiteral("iconSize"), face - 2 * iconMargin}};
}

QVariantMap ControlShapes::searchBarParts(qreal windowX, qreal outerWidth, qreal height, qreal viewWidth, bool pressed,
	const QString &fieldFamily, int fieldPixelSize, bool fieldBold) const
{
	// FolderSearchBar.paintEvent: the face painted as a button's (paint_control in button_paint_rect, centerFlatFace)
	// as wide as the bar has unrolled; the icon in the face's left square, the clear icon in its right one, each
	// search_icon_size and centred there on whole pixels.
	const double iconSize = searchBar().value(QStringLiteral("iconSize")).toDouble();
	QVariantMap result = button(windowX, outerWidth, height, viewWidth, pressed, true, iconSize);
	const QRectF face = result.value(QStringLiteral("faceRect")).toRectF();
	const QRectF iconCell(face.left(), face.top(), face.height(), face.height());
	const QRectF clearCell(face.right() - face.height(), face.top(), face.height(), face.height());
	auto centred = [iconSize](const QRectF &cell) {
		QRectF icon(0, 0, iconSize, iconSize);
		icon.moveCenter(cell.center());
		return QRectF(icon.toRect());
	};
	result.insert(QStringLiteral("iconRect"), centred(iconCell));
	result.insert(QStringLiteral("iconCell"), iconCell);
	result.insert(QStringLiteral("clearRect"), centred(clearCell));
	result.insert(QStringLiteral("clearCell"), clearCell);
	// place_field: the field between the two squares, lifted so the letters' middle (between the capitals' and the
	// small letters' tops and the baseline) sits on the face's middle, on whole pixels.
	QFont font = interfaceFont(fieldFamily, fieldPixelSize, fieldBold);
	const QFontMetricsF metrics(font);
	const QRectF inner = face.adjusted(face.height(), 0, -face.height(), 0);
	const double lift = (metrics.ascent() - metrics.descent()) / 2 - (metrics.capHeight() + metrics.xHeight()) / 4;
	result.insert(QStringLiteral("fieldRect"), QRectF(inner.translated(0, -lift).toRect()));
	result.insert(QStringLiteral("innerWidth"), inner.width());
	// QLineEdit::paintEvent: the line (QFontMetrics::height, or the text's bounding height if taller) centred in the
	// field with the odd pixel below, and inset by QLineEditPrivate's horizontal margin; the placeholder further
	// in by the font's most negative left bearing.
	const QFontMetrics whole(font);
	result.insert(QStringLiteral("lineHeight"), whole.height());
	result.insert(QStringLiteral("lineAscent"), whole.ascent());
	result.insert(QStringLiteral("placeholderIndent"), std::max(0, -whole.minLeftBearing()));
	return result;
}

QVariantMap ControlShapes::folderBrowser(qreal windowX, qreal width, qreal height, qreal viewWidth,
	qreal topPadding, qreal edgeGap, qreal stripShare, bool rightLikeLeft, qreal rimInset) const
{
	// current_well_offset: each side edge leans as seen from where it sits.
	const double depth = std::min(uiDepth(), kSurfaceMaxDepth);
	const QPointF leftLean = controlOffset(windowX, viewWidth, depth);
	const QPointF rightLean = controlOffset(windowX + width, viewWidth, depth);
	const double leftDx = pythonRounded(leftLean.x());
	const double rightDx = pythonRounded(rightLean.x());
	const double dy = pythonRounded(leftLean.y());

	// The strip left of the list runs from the window's edge to the list's rim, which stays put whatever the
	// thickness, so what rests in it rests at the same place and only rises from it as it thickens. Its width is
	// even, so the scroll bar and the search button centred in it sit on whole pixels with the same gap on both sides.
	const double sideBarWidth = kScrollBarWidth - kControlHeadroom - kBrowserScrollBarTuck;
	const double stripRight = kBrowserPadding + sideBarWidth;
	const double stripMiddle = (stripRight - edgeGap) / 2.0;
	const QVariantMap search = searchBar();
	const double searchLeft = pythonRounded(stripMiddle - search.value(QStringLiteral("collapsedWidth")).toDouble() / 2);
	const double searchFaceLeft = searchLeft + kControlHeadroom;
	// Without the strip, the list's rim lines up with the search button's face (and the settings button's).
	const double stripRim = pythonRounded(searchFaceLeft + (stripRight - searchFaceLeft) * std::clamp(double(stripShare), 0.0, 1.0));

	const double rimLeft = std::isnan(rimInset) ? stripRim : double(rimInset);
	// update_padding, the search bar out of the way. rightLikeLeft (no scroll bars, Android): the list's rim keeps
	// the left one's gap from the edge on the right too, not the browser's padding.
	const double rightPadding = !std::isnan(rimInset) || rightLikeLeft ? rimLeft : kBrowserPadding;
	const double left = rimLeft + std::max(leftDx, 0.0);
	const double top = topPadding + dy;
	const double right = rightPadding + std::max(-rightDx, 0.0);
	const double listBottom = height - kBrowserBottomPadding;
	const QRectF viewport(left, top, std::max(0.0, width - left - right), std::max(0.0, listBottom - top));
	const QRectF well = viewport.adjusted(-std::max(leftDx, 0.0), -dy, std::max(-rightDx, 0.0), 0);
	const QRectF floor = well.adjusted(leftDx, dy, rightDx, dy);
	const double radius = cornerRadius(kWellCornerBase, well.width(), well.height());
	QPainterPath wall;
	wall.addRoundedRect(well, radius, radius);
	QPainterPath floorRounded;
	floorRounded.addRoundedRect(floor, radius, radius);

	// place_overlays: the scroll bar's track centred in the strip. Its knob's face rests the end gap inside the
	// list's resting top and bottom (user's choice, as the albums' bar does; Python's starts below the search button
	// and runs a headroom past the list), a groove end and a headroom inside the bar's ends (paintControl's
	// headroomFace).
	const double grooveCenter = kScrollBarWidth / 2;
	const double barLeft = pythonRounded(stripMiddle - grooveCenter);
	const double knobFaceInset = kScrollBarGrooveEnd + kControlHeadroom;
	const double barTop = topPadding + kScrollBarEndGap - knobFaceInset;
	const double barBottom = listBottom - kScrollBarEndGap + knobFaceInset;
	const double barHeight = std::max(1.0, barBottom - barTop);
	return {{QStringLiteral("viewport"), viewport}, {QStringLiteral("well"), well}, {QStringLiteral("floor"), floor},
		{QStringLiteral("wellRadius"), radius}, {QStringLiteral("wall"), shape(wall)},
		{QStringLiteral("floorShape"), shape(floorRounded.intersected(wall))},
		{QStringLiteral("stripRight"), stripRight},
		{QStringLiteral("searchLeft"), searchLeft}, {QStringLiteral("searchFaceLeft"), searchFaceLeft},
		{QStringLiteral("searchWidth"), std::max(1.0, width - searchLeft - rightPadding + kControlHeadroom)},
		{QStringLiteral("listBottom"), listBottom},
		{QStringLiteral("sideBarRect"), QRectF(barLeft, barTop, kScrollBarWidth, barHeight)},
		{QStringLiteral("sideBarMaskWidth"), std::max(0.0, rimLeft - barLeft)},
		{QStringLiteral("sideBarShown"), barHeight >= kFolderScrollBarMinHeight},
		{QStringLiteral("grooveSide"), kScrollBarGrooveSide}, {QStringLiteral("grooveEnd"), kScrollBarGrooveEnd},
		{QStringLiteral("scrollBarEndGap"), kScrollBarEndGap}, {QStringLiteral("knobFaceInset"), knobFaceInset}};
}

int ControlShapes::elidedTextAdvance(const QString &text, const QString &family, int pixelSize, int width,
	bool bold) const
{
	const QFontMetrics metrics(interfaceFont(family, pixelSize, bold));
	return metrics.horizontalAdvance(metrics.elidedText(text, Qt::ElideRight, width));
}

QString ControlShapes::middleElidedText(const QString &text, const QString &family, int pixelSize, int width,
	bool bold) const
{
	return QFontMetrics(interfaceFont(family, pixelSize, bold)).elidedText(text, Qt::ElideMiddle, width);
}

QColor ControlShapes::shadowColor(const QColor &background) const
{
	return raised::shadowColor(background);
}

namespace {
// window_frame.py
constexpr double kCircleHandle = 0.5523;  // cubic handle length that draws a quarter circle (CIRCLE_HANDLE)
constexpr double kFrameBand = 8.0;        // FRAME_BAND
constexpr double kTitleButtonFaceWidth = 30.0;   // TITLE_BUTTON_FACE
constexpr double kTitleButtonFaceHeight = 18.0;
constexpr double kTitleButtonMaxDepth = 4.0;     // TITLE_BUTTON_MAX_DEPTH
constexpr double kTitleButtonRounding = 8.0;     // TITLE_BUTTON_ROUNDING
constexpr double kTitleIconSize = 12.0;          // TITLE_ICON_SIZE
// title_icon draws in a 16-unit canvas (ICON_CANVAS 32 at ICON_PIXEL_RATIO 2) with a 3.5 pen; icon() pieces are in
// 32 units, so everything is doubled.
constexpr double kTitleIconScale = 2.0;
constexpr double kTitleIconCanvas = 16.0;
constexpr double kTitleIconStroke = 3.5;
constexpr double kTitleIconCornerRadius = 2.0;
constexpr double kRestoreBackShare = 0.3;
constexpr double kRestoreBackInset = 0.4;

double vectorLength(const QPointF &vector) { return std::hypot(vector.x(), vector.y()); }

// window_frame.rounded_polygon: a closed path through the points with every corner rounded to the radius.
QPainterPath roundedPolygon(const QList<QPointF> &points, double radius)
{
	QPainterPath path;
	const qsizetype count = points.size();
	for (qsizetype index = 0; index < count; ++index) {
		const QPointF corner = points[index];
		const QPointF before = points[(index - 1 + count) % count];
		const QPointF after = points[(index + 1) % count];
		const QPointF incoming = corner - before;
		const QPointF outgoing = after - corner;
		const double incomingLength = vectorLength(incoming);
		const double outgoingLength = vectorLength(outgoing);
		const double cornerRadius = std::min({radius, incomingLength / 2, outgoingLength / 2});
		const QPointF start = corner - incoming / incomingLength * cornerRadius;
		const QPointF end = corner + outgoing / outgoingLength * cornerRadius;
		const double handle = cornerRadius * (1 - kCircleHandle);
		if (index == 0)
			path.moveTo(start);
		else
			path.lineTo(start);
		path.cubicTo(start + incoming / incomingLength * handle, end - outgoing / outgoingLength * handle, end);
	}
	path.closeSubpath();
	return path;
}

// window_frame.frame_opening
QPainterPath frameOpening(double left, double right, double bottom, double titleLeft, double titleBottom,
	double besideTop, double radius)
{
	QList<QPointF> corners;
	if (titleLeft <= left)
		corners = {{left, titleBottom}, {right, titleBottom}, {right, bottom}, {left, bottom}};
	else
		corners = {{titleLeft, titleBottom}, {right, titleBottom}, {right, bottom}, {left, bottom}, {left, besideTop},
			{titleLeft, besideTop}};
	return roundedPolygon(corners, radius);
}
}  // namespace

QVariantMap ControlShapes::windowFrame(qreal width, qreal height, qreal titleHeight, qreal titleLeft, qreal besideTop,
	qreal footerTop, qreal depth, qreal radius, qreal leftColumnRight, qreal rightColumnLeft, qreal outerRadius) const
{
	const double bottom = std::isnan(footerTop) ? height - kFrameBand : footerTop;
	const double left = std::isnan(leftColumnRight) ? kFrameBand : std::max(kFrameBand, double(leftColumnRight));
	const double right = std::isnan(rightColumnLeft) ? width - kFrameBand : std::min(width - kFrameBand, double(rightColumnLeft));
	const bool merged = titleLeft > left;
	// Like the panels, the body ends where the frame does at zero thickness and leans toward the window's middle more
	// the farther out an edge sits, so the face gives up room as the thickness grows.
	auto unpushed = [&](double x) { return (x - depth) / (1 - 2 * depth / width); };
	QPainterPath face;
	face.setFillRule(Qt::OddEvenFill);
	// The window's own outline: square as frame_paths draws it, or its corners rounded as the opening's are
	// (rounded_polygon).
	if (outerRadius > 0)
		face.addPath(roundedPolygon({{0, 0}, {width, 0}, {width, height}, {0, height}}, outerRadius));
	else
		face.addRect(QRectF(0, 0, width, height));
	QPainterPath body = face;
	// The opening itself, where the body ends: what is laid in it is cut to this (its rounded corners).
	QPainterPath opening;
	if (right - left > 2 * radius) {
		face.addPath(frameOpening(unpushed(left), unpushed(right), bottom, merged ? unpushed(titleLeft) : unpushed(left),
			titleHeight - depth, besideTop - depth, radius));
		opening = frameOpening(left, right, bottom, titleLeft, titleHeight, besideTop, radius);
		body.addPath(opening);
	}
	return {{QStringLiteral("face"), shape(face)}, {QStringLiteral("body"), shape(body)},
		{QStringLiteral("opening"), shape(opening)}};
}

qreal ControlShapes::cornerRoundness() const
{
	return cornerRoundnessPercent;
}

void ControlShapes::setCornerRoundness(qreal percent)
{
	const double clamped = std::clamp(double(percent), 0.0, kMaximumPercent);
	if (clamped == cornerRoundnessPercent)
		return;
	cornerRoundnessPercent = clamped;
	emit cornerRoundnessChanged();
	++m_revision;
	emit revisionChanged();
}

qreal ControlShapes::thickness() const
{
	return thicknessPercent;
}

void ControlShapes::setThickness(qreal percent)
{
	const double clamped = std::clamp(double(percent), 0.0, kMaximumThicknessPercent);
	if (clamped == thicknessPercent)
		return;
	thicknessPercent = clamped;
	emit thicknessChanged();
	++m_revision;
	emit revisionChanged();
}

qreal ControlShapes::buttonScale() const
{
	return currentButtonScale;
}

void ControlShapes::setButtonScale(qreal scale)
{
	if (scale <= 0 || scale == currentButtonScale)
		return;
	currentButtonScale = scale;
	++m_revision;
	emit revisionChanged();
}

qreal ControlShapes::browserBottomPadding() const
{
	return kBrowserBottomPadding;
}

qreal ControlShapes::depth() const
{
	return uiDepth();
}

qreal ControlShapes::titleDepthCap() const
{
	return kTitleButtonMaxDepth;
}

qreal ControlShapes::surfaceDepth() const
{
	return std::min(uiDepth(), kSurfaceMaxDepth);
}

QVariantMap ControlShapes::raisedSurface(const QRectF &rect, qreal windowX, qreal viewWidth, qreal baseRadius,
	qreal depth) const
{
	const double surface = depth < 0 ? surfaceDepth() : depth;
	const QPointF offset = controlOffset(windowX + rect.center().x(), viewWidth, surface);
	// raised_surface_face: the face gives up room on the sides the body extrudes toward.
	QRectF face(rect);
	if (offset.x() >= 0)
		face.setRight(rect.right() - offset.x());
	else
		face.setLeft(rect.left() - offset.x());
	face.setBottom(rect.bottom() - offset.y());
	const double radius = ::cornerRadius(baseRadius, face.width(), face.height());
	QVariantMap result{{QStringLiteral("face"), shape(raised::roundedRectPath(face, radius))},
		{QStringLiteral("faceRect"), face}};
	result.insert(QStringLiteral("body"), offset.isNull() ? QVariant()
		: QVariant(shape(raised::controlBody(face.width(), face.height(), radius, offset.x(), offset.y())
			.translated(face.topLeft()))));
	return result;
}

QVariantMap ControlShapes::titleButton(qreal windowX, qreal width, qreal height, qreal viewWidth, bool pressed) const
{
	// TitleButton.face_rect: the face centred on the title band's face (the button's height less the surface depth),
	// raised by its lean sideways and by half of it upward.
	const double depth = std::min(uiDepth(), kTitleButtonMaxDepth);
	QRectF face(0, 0, kTitleButtonFaceWidth, kTitleButtonFaceHeight);
	face.moveCenter(QPointF(width / 2, (height - std::min(uiDepth(), kSurfaceMaxDepth)) / 2));
	const QRectF restingFace = face;
	const QPointF offset = controlOffset(windowX + face.center().x(), viewWidth, depth);
	face.translate(-offset.x(), -offset.y() / 2);
	const double radius = ::cornerRadius(kTitleButtonRounding, face.width(), face.height());
	if (pressed)
		face.translate(offset);
	const QPointF bodyOffset = pressed ? QPointF() : offset;
	const QPointF shadow = raised::controlShadow(offset.y());
	QVariantMap result{{QStringLiteral("face"), shape(raised::roundedRectPath(face, radius))}};
	result.insert(QStringLiteral("shadow"), shadow.isNull() ? QVariant()
		: QVariant(shape(raised::controlShadowBody(face.width(), face.height(), radius, bodyOffset.x(), bodyOffset.y(),
			shadow.x(), shadow.y()).translated(face.topLeft()))));
	result.insert(QStringLiteral("body"), pressed ? QVariant()
		: QVariant(shape(raised::controlBody(face.width(), face.height(), radius, offset.x(), offset.y())
			.translated(face.topLeft()))));
	QRectF icon(0, 0, kTitleIconSize, kTitleIconSize);
	icon.moveCenter(face.center());
	result.insert(QStringLiteral("iconRect"), QRectF(icon.toRect()));
	result.insert(QStringLiteral("faceRect"), face);
	result.insert(QStringLiteral("restingFaceRect"), restingFace);
	return result;
}

QVariantList ControlShapes::titleIcon(const QString &name) const
{
	const double size = kTitleIconCanvas;
	const double inset = kTitleIconStroke / 2 + 1;
	const double pen = kTitleIconStroke * kTitleIconScale;
	const QTransform toIcon = QTransform::fromScale(kTitleIconScale, kTitleIconScale);
	auto stroked = [&](const QPainterPath &path) { return iconPiece(toIcon.map(path), false, pen); };
	QVariantList pieces;
	if (name == QLatin1String("minimize")) {
		pieces.append(stroked(linePath(QPointF(inset, size / 2), QPointF(size - inset, size / 2))));
	} else if (name == QLatin1String("maximize")) {
		pieces.append(stroked(raised::roundedRectPath(QRectF(inset, inset, size - 2 * inset, size - 2 * inset),
			kTitleIconCornerRadius)));
	} else if (name == QLatin1String("restore")) {
		const double back = size * kRestoreBackShare;
		QPainterPath behind;
		behind.moveTo(inset + back, inset + back * kRestoreBackInset);
		behind.lineTo(inset + back, inset);
		behind.lineTo(size - inset, inset);
		behind.lineTo(size - inset, size - inset - back);
		behind.lineTo(size - inset - back * kRestoreBackInset, size - inset - back);
		pieces.append(stroked(behind));
		pieces.append(stroked(raised::roundedRectPath(QRectF(inset, inset + back, size - 2 * inset - back,
			size - 2 * inset - back), kTitleIconCornerRadius)));
	} else {
		pieces.append(stroked(linePath(QPointF(inset, inset), QPointF(size - inset, size - inset))));
		pieces.append(stroked(linePath(QPointF(size - inset, inset), QPointF(inset, size - inset))));
	}
	return pieces;
}

QVariantMap ControlShapes::scrollBarMetrics() const
{
	return {{QStringLiteral("width"), kScrollBarWidth}, {QStringLiteral("grooveSide"), kScrollBarGrooveSide},
		{QStringLiteral("grooveEnd"), kScrollBarGrooveEnd}, {QStringLiteral("endGap"), kScrollBarEndGap},
		{QStringLiteral("knobFaceInset"), kScrollBarGrooveEnd + kControlHeadroom}};
}
