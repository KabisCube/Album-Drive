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

// The tray colour an artwork's case uses: its chosen colour, or the app's default when it has none.
QColor trayOrDefault(const QString &trayColor);
