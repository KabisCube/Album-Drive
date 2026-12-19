// C++ port of the geometry in Album Drive's case_geometry.py, case_shell.py, case_finish.py and the
// raised-control helpers of themes.py, split by how often each part changes during animation.
// Only shapes, colours and gradient stops are computed here; nothing is painted. Qt Quick draws the results.
#pragma once

#include <QColor>
#include <QImage>
#include <QJsonArray>
#include <QJsonObject>
#include <QPointF>
#include <QRectF>
#include <QSizeF>
#include <QVariantMap>

// One case's shapes at a given place, size and tilt in a view: changes whenever the case moves sideways,
// grows or turns. Paths are SVG path data relative to rect's top left; colours come from themePalette.
QVariantMap buildCaseGeometry(const QRectF &rect, double angle, const QSizeF &view, const QColor &tray);
// The same keys with nothing to draw: a case's first value, before it knows its size.
QVariantMap emptyCaseGeometry();
// case_shell.case_depth and case_shadow_depth: how deep a case of this width is, and how far its shadow falls.
double caseDepth(double width);
double caseShadowDepth(double width);
// AlbumGrid.compute_case_geometry: a hovered case's rect in the album grid's view, lifted, grown and turned.
// cell is its cell's rect and size its resting size; lift (0 to 1) grows it by growthPercent and raises it by
// liftPixels; its turned bounds, with its depth (leaning as at its place across the window, the view starting
// viewLeft into a window windowWidth wide) and its shadow, are kept inside the grid's content (contentTop and
// contentHeight in the view's coordinates, viewWidth wide), shrunk to fit if they are bigger.
QRectF hoverCaseRect(const QRectF &cell, const QSizeF &size, double lift, double growthPercent, double liftPixels,
	double angle, double viewLeft, double viewWidth, double contentTop, double contentHeight, double windowWidth);

// The scratches of one album (case_finish.scratch_overlay), in the 432-unit overlay square. Never changes.
QVariantList scratchSegments(const QJsonArray &scratches);
// The same scratches painted with QPainter into the 432 px overlay image, as case_finish.scratch_overlay paints them.
QImage paintScratchOverlay(const QJsonArray &scratches);

// Colours and light gradient stops every case shares for one theme background.
QVariantMap themePalette(const QColor &background);

// Where the view-fixed light gradients start and end in the view (case_finish.SHARED_LIGHT): only these change when
// the window is resized, so a resize moves the light without recolouring any case.
struct CaseLight
{
	QPointF reflectionStart;
	QPointF reflectionEnd;
	QPointF shadeStart;
	QPointF shadeEnd;
};
CaseLight themeLight(const QSizeF &view);

// The shell-and-artwork texture for one tray colour and artwork, in texture pixels.
QVariantMap buildCaseTexture(const QColor &tray, const QString &artworkUrl);

// The case texture's sleeve (case_geometry.sleeve_rect of the whole case) in case units, the texture's pixels per
// case unit (CASE_PIXMAP_SIZE over CASE_WIDTH), and case_loader.SLEEVE_BOX: the sleeve grown out to whole texture
// pixels and one more, under the rim, in texture pixels (where the art or the plain sleeve is pasted).
QRectF textureSleeveRect();
double texturePixelsPerUnit();
QRectF textureSleeveBox();

// The tray colour an artwork's case uses: its chosen colour, or the app's default when it has none.
QColor trayOrDefault(const QString &trayColor);
