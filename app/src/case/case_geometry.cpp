#include "case_geometry.h"

#include "controls/raised_shapes.h"

#include <QImage>
#include <QJsonArray>
#include <QPainter>
#include <QPen>
#include <QLineF>
#include <QPainterPath>
#include <QPolygonF>
#include <QRectF>
#include <QTransform>
#include <QtMath>
#include <QVariantList>
#include <algorithm>
#include <cmath>

using raised::controlBody;
using raised::controlShadow;
using raised::controlShadowBody;
using raised::pythonRound;
using raised::roundedRectPath;
using raised::shadowColor;
using raised::svgNumber;
using raised::svgPathData;
using raised::kShadowAlpha;

namespace {

constexpr double kPi = 3.14159265358979323846;

// case_geometry.py
constexpr double kCaseWidth = 180.0;
constexpr double kCaseHeight = kCaseWidth * 1050.0 / 1202.0;
constexpr double kSleeveBorderShare = 23.0 / 1050.0;
constexpr double kGridCaseWidth = 328.0;
constexpr double kCasePixmapWidth = 601.0;   // CASE_PIXMAP_SIZE
constexpr double kCasePixmapHeight = 525.0;
constexpr double kDefaultAlbumScalePercent = 102.0;  // themes.NUMERIC_DEFAULTS['album_scale']

// case_shell.py
constexpr double kCaseDepth = 6.0;
constexpr double kCaseShadowDepth = 8.0;
constexpr double kDefaultGridCaseWidth = kGridCaseWidth * kDefaultAlbumScalePercent / 100.0;
constexpr double kCaseRadius = 2.4;
constexpr double kCaseEdgeInset = 0.4;
constexpr double kSpineGap = 3.4;          // spine ends this far left of the sleeve, in case units
constexpr double kRimGrowth = 1.0;         // rims stick out this far around sleeve and spine
constexpr double kRimRadius = 1.0;
constexpr double kStripeWidth = 0.65;
constexpr double kStripeSpacing = 2.3;
constexpr int kMinimumStripes = 2;
constexpr int kBodyDarkerPercent = 125;
constexpr int kRimDarkerPercent = 140;
constexpr int kStripeLighterPercent = 125;
constexpr int kDarkFrameValue = 136;       // case_frame_color on a black background
constexpr int kLightFrameValue = 221;      // case_frame_color on a light background
constexpr double kFrameLightnessGain = 2.0;
const QColor kShellColor(QStringLiteral("#dddddd"));
const QColor kDefaultTrayColor(QStringLiteral("#343936"));

// themes.py
constexpr double kCaseBaseShare = 0.25;  // case_shell.CASE_BASE_SHARE: the footprint left where a case was picked up
constexpr int kGeometryDecimalsScale = 1000; // geometry is rounded to 3 decimals before building paths

// case_finish.py, SHARED_LIGHT and the gradients built from it
constexpr double kLightCenter = 0.52;
constexpr double kLightSpread = 0.46;
constexpr int kLightStrength = 88;
constexpr double kLightDirectionDegrees = 36.0;
constexpr double kLightReach = 0.8;
constexpr int kReflectionSteps = 48;
constexpr double kGlowFalloff = 2.5;
constexpr double kFlareOffset = 0.08;
constexpr double kFlareWidth = 0.07;
constexpr double kFlareFalloff = 2.0;
constexpr double kTintShare = 0.35;
constexpr double kFlareTintReduction = 0.7;
constexpr int kHighlightChannel = 244;
constexpr int kReflectionBaseAlpha = 3;
constexpr double kGlowShare = 0.65;
constexpr double kFlareShare = 0.35;
struct ShadeStop { double position; int alpha; };
constexpr ShadeStop kShadeStops[] = {{0.0, 38}, {0.3, 12}, {0.58, 0}, {1.0, 32}};

// case_finish.scratch_overlay
constexpr double kScratchOverlaySide = 432.0;
constexpr double kScratchWidthScale = 3.0;
constexpr double kScratchTaperBase = 0.35;
constexpr double kScratchTaperRange = 0.65;
constexpr double kScratchTaperExponent = 0.5;
const QColor kScratchColor(238, 242, 241);

double roundGeometry(double value) { return std::nearbyint(value * kGeometryDecimalsScale) / kGeometryDecimalsScale; }

QRectF sleeveRect(const QRectF &rect)
{
	const double border = rect.height() * kSleeveBorderShare;
	const double side = rect.height() - 2 * border;
	return QRectF(rect.right() - border - side, rect.top() + border, side, side);
}

QRectF spineRect(const QRectF &sleeve)
{
	return QRectF(0, sleeve.top(), sleeve.left() - kSpineGap, sleeve.height());
}

QPainterPath rectPath(const QRectF &rect)
{
	QPainterPath path;
	path.addRect(rect);
	return path;
}

QRectF insetBy(const QRectF &rect, double inset)
{
	return rect.adjusted(inset, inset, -inset, -inset);
}

QColor caseFrameColor(const QColor &background)
{
	double amount = std::min(1.0, std::max(0.0, background.lightnessF() * kFrameLightnessGain));
	amount = amount * amount * (3 - 2 * amount);
	const int value = int(pythonRound(kDarkFrameValue + (kLightFrameValue - kDarkFrameValue) * amount));
	return QColor(value, value, value);
}

QVariantMap filledPath(const QPainterPath &path, const QColor &color)
{
	return {{QStringLiteral("svg"), svgPathData(path)},
			{QStringLiteral("color"), color.name(QColor::HexArgb)},
			{QStringLiteral("fillRule"), int(path.fillRule())}};
}

QVariantMap shapeOnly(const QPainterPath &path)
{
	return {{QStringLiteral("svg"), svgPathData(path)}, {QStringLiteral("fillRule"), int(path.fillRule())}};
}

QVariantMap rectMap(const QRectF &rect)
{
	return {{QStringLiteral("x"), rect.x()}, {QStringLiteral("y"), rect.y()},
			{QStringLiteral("width"), rect.width()}, {QStringLiteral("height"), rect.height()}};
}

QVariantMap gradientStop(double position, const QColor &color)
{
	return {{QStringLiteral("position"), position}, {QStringLiteral("color"), color.name(QColor::HexArgb)}};
}

QVariantMap gradientStops(const QVariantList &stops)
{
	return {{QStringLiteral("stops"), stops}};
}

// case_finish.reflection_gradient with SHARED_LIGHT (variant 0: no extra glow terms): its stops; themeLight places it.
QVariantMap reflectionGradient(const QColor &ambient)
{
	QVariantList stops;
	for (int step = 0; step <= kReflectionSteps; ++step) {
		const double position = double(step) / kReflectionSteps;
		const double distance = (position - kLightCenter) / kLightSpread;
		const double glow = std::exp(-distance * distance * kGlowFalloff);
		const double flareDistance = (position - kLightCenter - kFlareOffset) / kFlareWidth;
		const double flare = std::exp(-flareDistance * flareDistance * kFlareFalloff);
		const double tint = kTintShare * (1 - kFlareTintReduction * flare);
		auto channel = [tint](int ambientChannel) {
			return int(pythonRound(kHighlightChannel * (1 - tint) + ambientChannel * tint));
		};
		QColor color(channel(ambient.red()), channel(ambient.green()), channel(ambient.blue()));
		color.setAlpha(int(pythonRound(kReflectionBaseAlpha + kLightStrength * (kGlowShare * glow + kFlareShare * flare))));
		stops.append(gradientStop(position, color));
	}
	return gradientStops(stops);
}

QVariantMap shadeGradient(const QColor &background)
{
	QVariantList stops;
	for (const ShadeStop &stop : kShadeStops) {
		QColor color = background;
		color.setAlpha(stop.alpha);
		stops.append(gradientStop(stop.position, color));
	}
	return gradientStops(stops);
}

} // namespace

QVariantMap emptyCaseGeometry()
{
	const QRectF nothing;
	return {{QStringLiteral("width"), 0.0}, {QStringLiteral("height"), 0.0}, {QStringLiteral("angle"), 0.0},
		{QStringLiteral("finishPath"), QString()}, {QStringLiteral("texture"), rectMap(nothing)},
		{QStringLiteral("scratchArea"), rectMap(nothing)}, {QStringLiteral("scratchOverlaySide"), kScratchOverlaySide}};
}

double caseDepth(double width) { return kCaseDepth * width / kDefaultGridCaseWidth; }
double caseShadowDepth(double width) { return kCaseShadowDepth * width / kDefaultGridCaseWidth; }

QRectF hoverCaseRect(const QRectF &cell, const QSizeF &size, double lift, double growthPercent, double liftPixels,
	double angle, double viewLeft, double viewWidth, double contentTop, double contentHeight, double windowWidth)
{
	// The content's edges a case keeps clear of: 2 px at the top and sides, 8 at the bottom.
	constexpr double kEdgeClearance = 2;
	constexpr double kBottomClearance = 8;
	constexpr double kPercent = 100;
	const QTransform turn = QTransform().rotate(angle);
	// The case's turned rect, its depth leaning it (themes.control_offset), and its shadow (control_shadow).
	auto boundsOf = [&](const QRectF &rect) {
		QRectF bounds = turn.mapRect(QRectF(-rect.width() / 2, -rect.height() / 2, rect.width(), rect.height()));
		bounds.translate(rect.center());
		const double depth = caseDepth(rect.width());
		const double across = std::clamp(1 - 2 * (viewLeft + rect.center().x()) / std::max(1.0, windowWidth), -1.0, 1.0);
		const QPointF depthOffset = turn.map(-QPointF(across * depth, depth));
		bounds = bounds.united(bounds.translated(depthOffset));
		return bounds.united(bounds.translated(controlShadow(caseShadowDepth(rect.width()))));
	};
	const double scale = 1 + growthPercent / kPercent * lift;
	QRectF rect(0, 0, size.width() * scale, size.height() * scale);
	rect.moveCenter(cell.center());
	rect.translate(0, -liftPixels * lift);
	QRectF bounds = boundsOf(rect);
	// Protect the edges of the whole album grid, not the moving view: every case moves by exactly the scroll.
	const QRectF content = QRectF(0, contentTop, viewWidth, contentHeight).adjusted(kEdgeClearance, kEdgeClearance,
		-kEdgeClearance, -kBottomClearance);
	QRectF base(0, 0, size.width(), size.height());
	base.moveCenter(cell.center());
	const bool fitsX = base.left() >= 0 && base.right() <= viewWidth;
	const bool fitsY = base.top() >= contentTop && base.bottom() <= contentTop + contentHeight;
	const double factor = std::min({1.0, fitsX ? content.width() / bounds.width() : 1.0,
		fitsY ? content.height() / bounds.height() : 1.0});
	if (factor < 1) {
		const QPointF center = rect.center();
		rect.setSize(rect.size() * factor);
		rect.moveCenter(center);
		bounds = boundsOf(rect);
	}
	double dx = 0;
	double dy = 0;
	if (fitsX)
		dx = std::max(0.0, content.left() - bounds.left()) - std::max(0.0, bounds.right() - content.right());
	if (fitsY)
		dy = std::max(0.0, content.top() - bounds.top()) - std::max(0.0, bounds.bottom() - content.bottom());
	return rect.translated(dx, dy);
}

QVariantMap buildCaseGeometry(const QRectF &rect, double angle, const QSizeF &view, const QColor &tray)
{
	const double viewWidth = view.width();

	// case_shell.paint_cd_case. The case is drawn rotated about rect's centre; QML rotates an item placed
	// at rect, so every path here is relative to rect's top left.
	const double depth = caseDepth(rect.width());
	const double shadowDepth = caseShadowDepth(rect.width());
	// themes.control_offset with the view as the window, as the album grid's viewport is.
	const double acrossWindow = std::max(-1.0, std::min(1.0, 1 - 2 * rect.center().x() / std::max(1.0, viewWidth)));
	const QPointF offset(acrossWindow * depth, depth);
	const QRectF target = rect.translated(-offset);
	const double scaleX = rect.width() / kCaseWidth;
	const double scaleY = rect.height() / kCaseHeight;
	const QRectF face = target.adjusted(scaleX * kCaseEdgeInset, scaleY * kCaseEdgeInset,
		-scaleX * kCaseEdgeInset, -scaleY * kCaseEdgeInset);
	const double faceWidth = roundGeometry(face.width());
	const double faceHeight = roundGeometry(face.height());
	const double radius = roundGeometry(kCaseRadius * std::min(scaleX, scaleY));
	const double offsetX = roundGeometry(offset.x());
	const double offsetY = roundGeometry(offset.y());
	const QPointF toLocal = -rect.topLeft();

	QVariantMap result;
	result[QStringLiteral("width")] = rect.width();
	result[QStringLiteral("height")] = rect.height();
	result[QStringLiteral("angle")] = angle;

	const QPointF shadowOffset = QTransform().rotate(-angle).map(controlShadow(shadowDepth));
	if (!shadowOffset.isNull()) {
		const QPainterPath footprint = controlShadowBody(faceWidth, faceHeight, radius, offsetX, offsetY,
			roundGeometry(shadowOffset.x()), roundGeometry(shadowOffset.y())).translated(face.topLeft());
		result[QStringLiteral("shadow")] = shapeOnly(footprint.translated(toLocal));
	}
	const QPainterPath body = controlBody(faceWidth, faceHeight, radius, offsetX, offsetY).translated(face.topLeft());
	result[QStringLiteral("body")] = shapeOnly(body.translated(toLocal));
	if (offset.x() < 0) {
		const QRectF sleeve = sleeveRect(target);
		const QPointF top(face.left(), sleeve.top());
		const QPointF bottom(face.left(), sleeve.bottom());
		QPainterPath trayBody;
		trayBody.addPolygon(QPolygonF({top, bottom, bottom + offset, top + offset}));
		trayBody.closeSubpath();
		// The app samples this colour from its case texture's spine, which is filled with the tray colour.
		result[QStringLiteral("traySide")] = filledPath(trayBody.intersected(body).translated(toLocal),
			tray.darker(kBodyDarkerPercent));
	}
	result[QStringLiteral("texture")] = rectMap(target.translated(toLocal));

	// case_finish.paint_case_finish: the light stays fixed to the view while the case turns and moves,
	// so this path is not rotated with the case item; QML places the view-fixed gradients over it.
	const QRectF painted = rect.translated(QTransform().rotate(angle).map(-offset));
	const QPointF paintedCenter = painted.center();
	const QTransform aboutPainted = QTransform().translate(paintedCenter.x(), paintedCenter.y()).rotate(angle)
		.translate(-paintedCenter.x(), -paintedCenter.y());
	result[QStringLiteral("finishPath")] = svgPathData(aboutPainted.map(rectPath(sleeveRect(painted))).translated(toLocal));
	result[QStringLiteral("scratchArea")] = rectMap(sleeveRect(target).translated(toLocal));
	result[QStringLiteral("scratchOverlaySide")] = kScratchOverlaySide;

	// case_shell.paint_live_frame: the molded plastic and its rims, laid over everything else.
	const QRectF caseBox(0, 0, kCaseWidth, kCaseHeight);
	const QRectF sleeve = sleeveRect(caseBox);
	const QRectF spine = spineRect(sleeve);
	const QPainterPath outline = roundedRectPath(insetBy(caseBox, kCaseEdgeInset), kCaseRadius);
	const QPainterPath contents = rectPath(sleeve).united(rectPath(spine));
	const QPainterPath rims = roundedRectPath(insetBy(sleeve, -kRimGrowth), kRimRadius)
		.united(roundedRectPath(insetBy(spine, -kRimGrowth), kRimRadius)).simplified();
	const QTransform caseToLocal = QTransform().translate(target.left() + toLocal.x(), target.top() + toLocal.y())
		.scale(scaleX, scaleY);
	result[QStringLiteral("framePlastic")] = shapeOnly(caseToLocal.map(outline.subtracted(rims)));
	result[QStringLiteral("frameRims")] = shapeOnly(caseToLocal.map(rims.intersected(outline).subtracted(contents)));
	return result;
}

QVariantList scratchSegments(const QJsonArray &scratches)
{
	QVariantList segments;
	for (const QJsonValue &scratchValue : scratches) {
		const QJsonObject scratch = scratchValue.toObject();
		const QJsonArray points = scratch.value(QStringLiteral("points")).toArray();
		const QJsonArray alphas = scratch.value(QStringLiteral("alphas")).toArray();
		const double width = scratch.value(QStringLiteral("width")).toDouble();
		for (int step = 0; step < alphas.size(); ++step) {
			const double taper = kScratchTaperBase + kScratchTaperRange
				* std::pow(std::sin(kPi * (step + 0.5) / alphas.size()), kScratchTaperExponent);
			QColor color = kScratchColor;
			color.setAlpha(alphas[step].toInt());
			const QJsonArray from = points[step].toArray();
			const QJsonArray to = points[step + 1].toArray();
			segments.append(QVariantMap{
				{QStringLiteral("x1"), from[0].toDouble() * kScratchOverlaySide},
				{QStringLiteral("y1"), from[1].toDouble() * kScratchOverlaySide},
				{QStringLiteral("x2"), to[0].toDouble() * kScratchOverlaySide},
				{QStringLiteral("y2"), to[1].toDouble() * kScratchOverlaySide},
				{QStringLiteral("width"), width * kScratchWidthScale * taper},
				{QStringLiteral("color"), color.name(QColor::HexArgb)}});
		}
	}
	return segments;
}

QImage paintScratchOverlay(const QJsonArray &scratches)
{
	// case_finish.scratch_overlay: a transparent square, each segment a round-capped antialiased line.
	const int side = int(kScratchOverlaySide);
	QImage overlay(side, side, QImage::Format_ARGB32_Premultiplied);
	overlay.fill(Qt::transparent);
	QPainter painter(&overlay);
	painter.setRenderHint(QPainter::Antialiasing);
	for (const QJsonValue &scratchValue : scratches) {
		const QJsonObject scratch = scratchValue.toObject();
		const QJsonArray points = scratch.value(QStringLiteral("points")).toArray();
		const QJsonArray alphas = scratch.value(QStringLiteral("alphas")).toArray();
		const double width = scratch.value(QStringLiteral("width")).toDouble();
		for (int step = 0; step < alphas.size(); ++step) {
			const double taper = kScratchTaperBase + kScratchTaperRange
				* std::pow(std::sin(kPi * (step + 0.5) / alphas.size()), kScratchTaperExponent);
			QColor color = kScratchColor;
			color.setAlpha(alphas[step].toInt());
			painter.setPen(QPen(color, width * kScratchWidthScale * taper, Qt::SolidLine, Qt::RoundCap));
			const QJsonArray from = points[step].toArray();
			const QJsonArray to = points[step + 1].toArray();
			painter.drawLine(QPointF(from[0].toDouble() * kScratchOverlaySide, from[1].toDouble() * kScratchOverlaySide),
				QPointF(to[0].toDouble() * kScratchOverlaySide, to[1].toDouble() * kScratchOverlaySide));
		}
	}
	painter.end();
	return overlay;
}

CaseLight themeLight(const QSizeF &view)
{
	const QRectF lightingRect(QPointF(0, 0), view);
	const double angle = qDegreesToRadians(kLightDirectionDegrees);
	const QPointF reach(std::cos(angle) * lightingRect.width() * kLightReach, std::sin(angle) * lightingRect.height() * kLightReach);
	return {lightingRect.center() - reach, lightingRect.center() + reach, lightingRect.topLeft(), lightingRect.bottomRight()};
}

QVariantMap themePalette(const QColor &background)
{
	const QColor frame = caseFrameColor(background);
	const QVariantMap reflection = reflectionGradient(background);
	const QVariantMap shade = shadeGradient(background);
	auto colorsOf = [](const QVariantMap &gradient) {
		QVariantList colors;
		for (const QVariant &stop : gradient.value(QStringLiteral("stops")).toList())
			colors.append(stop.toMap().value(QStringLiteral("color")));
		return colors;
	};
	return {
		{QStringLiteral("background"), background.name()},
		{QStringLiteral("shadow"), shadowColor(background).name(QColor::HexArgb)},
		// case_shell.paint_case_base
		{QStringLiteral("footprint"), shadowColor(background, int(pythonRound(kShadowAlpha * kCaseBaseShare))).name(QColor::HexArgb)},
		{QStringLiteral("body"), frame.darker(kBodyDarkerPercent).name()},
		{QStringLiteral("frame"), frame.name()},
		{QStringLiteral("rims"), frame.darker(kRimDarkerPercent).name()},
		{QStringLiteral("reflection"), reflection},
		{QStringLiteral("reflectionColors"), colorsOf(reflection)},
		{QStringLiteral("shade"), shade},
		{QStringLiteral("shadeColors"), colorsOf(shade)},
	};
}

QVariantMap buildCaseTexture(const QColor &tray, const QString &artworkUrl)
{
	// case_shell.cached_shell_image, drawn at the case texture's pixel size (case_geometry.CASE_PIXMAP_SIZE).
	const double textureWidth = kCasePixmapWidth;
	const double textureHeight = kCasePixmapHeight;
	const double pixelsPerUnit = textureWidth / kCaseWidth;
	const QTransform toPixels = QTransform::fromScale(pixelsPerUnit, pixelsPerUnit);
	const QColor rimColor = kShellColor.darker(kRimDarkerPercent);

	const QRectF caseBox(0, 0, kCaseWidth, kCaseHeight);
	const QRectF sleeve = sleeveRect(caseBox);
	const QRectF spine = spineRect(sleeve);
	const QPainterPath outline = roundedRectPath(insetBy(caseBox, kCaseEdgeInset), kCaseRadius);

	QVariantList fills;
	fills.append(filledPath(toPixels.map(outline), kShellColor));
	fills.append(filledPath(toPixels.map(roundedRectPath(insetBy(sleeve, -kRimGrowth), kRimRadius)), rimColor));
	fills.append(filledPath(toPixels.map(roundedRectPath(insetBy(spine, -kRimGrowth), kRimRadius).intersected(outline)), rimColor));
	fills.append(filledPath(toPixels.map(rectPath(spine).intersected(outline)), tray));

	QPainterPath stripes;
	const int stripeCount = std::max(kMinimumStripes, int(pythonRound(spine.width() / kStripeSpacing)));
	for (int index = 0; index < stripeCount; ++index) {
		const double x = (index + 0.5) * spine.width() / stripeCount;
		stripes.moveTo(x, spine.top());
		stripes.lineTo(x, spine.bottom());
	}
	QString stripeData;
	const QPainterPath stripesInPixels = toPixels.map(stripes);
	for (int index = 0; index + 1 < stripesInPixels.elementCount(); index += 2) {
		const auto from = stripesInPixels.elementAt(index);
		const auto to = stripesInPixels.elementAt(index + 1);
		stripeData += QStringLiteral("M %1 %2 L %3 %4 ").arg(svgNumber(from.x), svgNumber(from.y), svgNumber(to.x), svgNumber(to.y));
	}

	const QRectF sleeveBox = textureSleeveBox();
	return {
		{QStringLiteral("width"), textureWidth},
		{QStringLiteral("height"), textureHeight},
		{QStringLiteral("fills"), fills},
		{QStringLiteral("stripes"), stripeData.trimmed()},
		{QStringLiteral("stripeWidth"), kStripeWidth * pixelsPerUnit},
		{QStringLiteral("stripeColor"), tray.lighter(kStripeLighterPercent).name(QColor::HexArgb)},
		{QStringLiteral("artwork"), artworkUrl},
		// case_loader.SLEEVE_BOX: where the art is pasted, as left, top, right, bottom texture pixels.
		{QStringLiteral("artworkRect"), QVariantMap{{QStringLiteral("x"), sleeveBox.x()}, {QStringLiteral("y"),
			sleeveBox.y()}, {QStringLiteral("width"), sleeveBox.width()}, {QStringLiteral("height"), sleeveBox.height()}}},
	};
}

QRectF textureSleeveRect()
{
	return sleeveRect(QRectF(0, 0, kCaseWidth, kCaseHeight));
}

double texturePixelsPerUnit()
{
	return kCasePixmapWidth / kCaseWidth;
}

QRectF textureSleeveBox()
{
	const QRectF sleeveInPixels = QTransform::fromScale(texturePixelsPerUnit(), texturePixelsPerUnit())
		.mapRect(textureSleeveRect());
	const double left = std::floor(sleeveInPixels.left()) - 1;
	const double top = std::floor(sleeveInPixels.top()) - 1;
	return QRectF(left, top, std::ceil(sleeveInPixels.right()) + 1 - left, std::ceil(sleeveInPixels.bottom()) + 1 - top);
}

QColor trayOrDefault(const QString &trayColor)
{
	return trayColor.isEmpty() ? kDefaultTrayColor : QColor(trayColor);
}
