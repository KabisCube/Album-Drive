// The raised controls' shapes, ported from themes.py (ThemedButton.paintEvent, paint_control, control_face,
// button_paint_rect, corner_radius) and main.transport_icon, for Qt Quick to draw. Shapes only: the colours follow
// the theme in QML. Checked in prototypes/qt-quick-controls-test against the Python app's pictures.
#pragma once

#include <QColor>
#include <QPointF>
#include <QRectF>
#include <QObject>
#include <QVariantList>
#include <QVariantMap>

class ControlShapes : public QObject
{
	Q_OBJECT

public:
	using QObject::QObject;

	// A ThemedButton's shapes. The widget is width x height with its top left at windowX in a window viewWidth wide
	// (the body leans away from the window's middle, themes.control_offset). Returns, in the widget's coordinates:
	// shadow, body (undefined when pressed) and face as {svg, fillRule}, and iconRect, the whole-pixel square an icon of
	// iconSize is drawn in. centerFlatFace: the transport buttons' shorter paint rect (button_paint_rect).
	Q_INVOKABLE QVariantMap button(qreal windowX, qreal width, qreal height, qreal viewWidth, bool pressed,
		bool centerFlatFace, qreal iconSize) const;
	// A slider knob (KnobIcon.paint) in a handle of handleWidth x handleHeight whose left edge is at windowX:
	// shadow, body and face as {svg, fillRule}, in the handle's coordinates.
	Q_INVOKABLE QVariantMap knob(qreal windowX, qreal handleWidth, qreal handleHeight, qreal viewWidth) const;
	// A control painted by themes.paint_control in a rect of width x height whose left edge is at windowX, with the
	// buttons' corner radius (the scroll bar's knob, live_scrollbars): shadow, body and face, and faceRect.
	Q_INVOKABLE QVariantMap control(qreal windowX, qreal width, qreal height, qreal viewWidth) const;
	// QFontMetricsF::tightBoundingRect of text in family at pixelSize (normal weight), from its pen origin, as
	// {x, y, width, height}, and the font's ascent and height (QFontMetricsF).
	Q_INVOKABLE QVariantMap textInk(const QString &text, const QString &family, int pixelSize) const;
	// The open album's booklet (open_case.TrackListBackground), a widget of width x height whose left edge is at
	// windowX: the raised rim's body and face and the booklet's shadow as {svg, fillRule}; faceRect; border, the rim's
	// width around the paper; paperRadius; and wellOffset, how far the paper sits shifted in its sunken well.
	Q_INVOKABLE QVariantMap booklet(qreal windowX, qreal width, qreal height, qreal viewWidth) const;
	// The booklet's well for a paper rect: wall (the paper's rounded rect) and paper (that rect moved by wellOffset and
	// cut to the wall), as {svg, fillRule}.
	Q_INVOKABLE QVariantMap bookletWell(const QRectF &paper, qreal radius, const QPointF &wellOffset) const;
	// themes.corner_radius and groove_radius (a thin slider groove's corners) at the default corner roundness.
	Q_INVOKABLE qreal cornerRadius(qreal base, qreal width, qreal height) const;
	Q_INVOKABLE qreal grooveRadius(qreal width, qreal height) const;
	// Python's round(): halves go to the even neighbour.
	Q_INVOKABLE qreal pythonRound(qreal value) const;
	// QStyle::sliderPositionFromValue and sliderValueFromPosition (src/controls/slider_math.h).
	Q_INVOKABLE int sliderPosition(int minimum, int maximum, int value, int span) const;
	Q_INVOKABLE int sliderValue(int minimum, int maximum, int position, int span) const;
	// TimelineSlider.timestamp_path: text's outline in the bold app font at pixelSize, its bounds centred on
	// (centerX, centerY), as {svg, fillRule}.
	Q_INVOKABLE QVariantMap textPath(const QString &text, const QString &family, int pixelSize, qreal centerX,
		qreal centerY) const;
	// main.transport_icon's drawing of an icon (play, pause, previous, next, ...) in its 32-unit square: pieces of
	// {svg, fillRule, filled, strokeWidth}; strokeWidth is -1 for pieces that are only filled.
	Q_INVOKABLE QVariantList icon(const QString &name) const;
	// QColor::darker, as the Python app shades a control's body (125) and a disabled face (120).
	Q_INVOKABLE QColor darker(const QColor &color, int percent) const;
	// themes.shadow_color for a theme background.
	Q_INVOKABLE QColor shadowColor(const QColor &background) const;
};
