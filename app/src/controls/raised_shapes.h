// The raised look's shapes from themes.py that the controls and the cases share: rounded faces swept into a body
// (control_body), the shadow cast by that body (control_shadow_body, control_shadow, shadow_color), and the SVG
// path data Qt Quick draws them from.
#pragma once

#include <QColor>
#include <QPainterPath>
#include <QPointF>
#include <QRectF>
#include <QString>

namespace raised {

// themes.SHADOW_ALPHA and BUTTON_SHADOW.
constexpr int kShadowAlpha = 65;
constexpr double kButtonShadow = 9.0;

QPainterPath roundedRectPath(const QRectF &rect, double radius);
// themes.control_body: a rounded face swept along its extrusion (built exactly rather than from Python's half-pixel
// copies; see sweptRoundedRect).
QPainterPath controlBody(double width, double height, double radius, double dx, double dy);
// themes.control_shadow_body: the extruded body's outline swept along the shadow direction.
QPainterPath controlShadowBody(double width, double height, double radius, double dx, double dy, double sx, double sy);
// themes.control_shadow: how far a body of this depth casts its shadow.
QPointF controlShadow(double depth);
// themes.shadow_color: black, 30% fainter on a light theme.
QColor shadowColor(const QColor &background, int alpha = kShadowAlpha);
// Python's round(): halves go to the even neighbour.
double pythonRound(double value);

// QPainterPath to SVG path data: moves, lines and cubic curves. Filled shapes close every subpath; strokes do not,
// so open lines keep their round end caps.
QString svgPathData(const QPainterPath &path, bool closeSubpaths = true);
// One coordinate as SVG path data writes it.
QString svgNumber(double value);

}  // namespace raised
