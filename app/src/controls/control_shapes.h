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
	// themes' Corner roundness (corner_roundness, 0 to 100 percent): how round every control's corners are, and the
	// window frame's. Shared by all ControlShapes; a binding that reads it follows it changing.
	Q_PROPERTY(qreal cornerRoundness READ cornerRoundness WRITE setCornerRoundness NOTIFY cornerRoundnessChanged)

public:
	using QObject::QObject;

	qreal cornerRoundness() const;
	void setCornerRoundness(qreal percent);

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
	// themes.corner_radius and groove_radius (a thin slider groove's corners) at the corner roundness; faster rounds a
	// groove sooner as the roundness rises (UNDERLINE_ROUNDNESS_SCALE for the accent underline).
	Q_INVOKABLE qreal cornerRadius(qreal base, qreal width, qreal height) const;
	Q_INVOKABLE qreal grooveRadius(qreal width, qreal height, qreal faster = 1) const;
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
	// window_frame.frame_paths: the app's own window frame around its content opening, as {face, body} (even-odd
	// {svg, fillRule}). The opening's top is titleHeight below the window's top right of titleLeft and besideTop to its
	// left; it ends at footerTop (NaN: a frame band above the window's bottom) and runs between leftColumnRight and
	// rightColumnLeft (NaN: the frame bands at the window's sides). depth is the surface depth; radius the opening's
	// rounding; outerRadius the window's own corners' (0: square, as Python's frame is; the rewrite rounds them).
	Q_INVOKABLE QVariantMap windowFrame(qreal width, qreal height, qreal titleHeight, qreal titleLeft, qreal besideTop,
		qreal footerTop, qreal depth, qreal radius, qreal leftColumnRight, qreal rightColumnLeft,
		qreal outerRadius) const;
	// themes.surface_depth: how deep raised surfaces (the window frame, the booklet's well) are at the UI thickness.
	Q_INVOKABLE qreal surfaceDepth() const;
	// window_frame.TitleButton: a window button of width x height with its left edge at windowX: shadow, body
	// (undefined when pressed) and face as {svg, fillRule}, and iconRect, the square its icon is drawn in; faceRect,
	// the face as drawn, and restingFaceRect, where it rests at zero thickness.
	Q_INVOKABLE QVariantMap titleButton(qreal windowX, qreal width, qreal height, qreal viewWidth, bool pressed) const;
	// window_frame.title_icon (minimize, maximize, restore, close), drawn like icon() in a 32-unit square.
	Q_INVOKABLE QVariantList titleIcon(const QString &name) const;
	// QColor::darker, as the Python app shades a control's body (125) and a disabled face (120).
	Q_INVOKABLE QColor darker(const QColor &color, int percent) const;
	// themes.shadow_color for a theme background.
	Q_INVOKABLE QColor shadowColor(const QColor &background) const;
	// themes.ChunkyBrand's raised lettering of text in the bold family at pixelSize, at the UI thickness, with the
	// text's pen origin at (0, 0): face (the letters), body (lettering_body: the letters and their extrusion) and
	// shadow (lettering_shadow) as {svg, fillRule}; bounds, the letters' QPainterPath bounding rect; depth (ui_depth)
	// and shadowOffsetY (control_shadow(depth).y, for lettering_span);
	// backgroundHeight (background_rect's); and originY, how far below the logo's top the pen origin sits
	// (lettering_position's y). The lettering's x is the centre it is put on less bounds' middle.
	Q_INVOKABLE QVariantMap logo(const QString &text, const QString &family, int pixelSize) const;
	// QFontMetrics::horizontalAdvance of text in the bold family at pixelSize.
	Q_INVOKABLE int textAdvance(const QString &text, const QString &family, int pixelSize) const;
	// How tall text in the bold family at pixelSize is when word-wrapped to width (QFontMetrics::boundingRect with
	// Qt::TextWordWrap, as a word-wrapped QLabel or list item measures itself): whole lines of the font's height.
	Q_INVOKABLE int wrappedTextHeight(const QString &text, const QString &family, int pixelSize, int width) const;
	// ButtonTextSizing for one button: the largest pixel size up to requested at which text fits its button_text_rect
	// in face (dropdown: with the arrow's room). The window's text buttons all use the smallest of theirs.
	Q_INVOKABLE int fittedButtonTextSize(const QString &text, const QString &family, int requested, const QRectF &face,
		bool dropdown) const;
	// A text button's label (ThemedComboBox.paintEvent with draw_centered_text's fit): the outline in the bold family
	// at pixelSize, centred in button_text_rect of face, elided or shrunk to fit; path ({svg, fillRule}) and textRect.
	Q_INVOKABLE QVariantMap buttonText(const QString &text, const QString &family, int pixelSize, const QRectF &face,
		bool dropdown) const;
	// A widget's whole-pixel font metrics (QWidget::fontMetrics, a QFontMetrics) of the bold UI font at a size:
	// height, ascent, descent and capHeight, as the Python app's widgets measure their text.
	Q_INVOKABLE QVariantMap fontMetrics(const QString &family, int pixelSize) const;
	// themes.draw_centered_text: text's outline in the bold family at pixelSize, its letters centred across on
	// centerX and its capitals' middle on centerY, as {svg, fillRule}; inkWidth, the letters' width; capHeight
	// (QFontMetricsF::capHeight).
	Q_INVOKABLE QVariantMap centeredText(const QString &text, const QString &family, int pixelSize, qreal centerX,
		qreal centerY) const;

	// main.FolderBrowser at the app's frame, a widget width x height with its left edge at windowX, in its own
	// coordinates. topPadding is its top_padding (set_top_padding); the search bar is closed. Gives the padding's
	// result: viewport (the folder rows' rect); well (well_rect), floor (floor_rect) and wellRadius; wall (the well's
	// rounded rect, in WELL_WALL_SHADE) and floorShape (the floor's rounded rect clipped by it) as {svg, fillRule};
	// searchRect (FolderSearchBar's geometry, place_overlays); and the folder scroll bar beside the list: sideBarRect,
	// sideBarMaskWidth (setMask: only its left part shows), sideBarShown (tall enough to use), and its groove
	// margins grooveSide and grooveEnd (the style sheet's margin); scrollBarEndGap, the gap at rest between a scroll
	// bar's knob face and what is above or below the bar, and knobFaceInset, how far that face rests inside the bar's
	// ends. edgeGap is how far the browser's resting left edge
	// is from the window's edge: the search button and the scroll bar are centred between that edge and the list's
	// rim, so their gaps to both are the same (the Python app centres them from the browser's own edge instead).
	Q_INVOKABLE QVariantMap folderBrowser(qreal windowX, qreal width, qreal height, qreal viewWidth,
		qreal topPadding, qreal edgeGap) const;
	// FolderSearchBar: its face's height, the bar's height and the closed bar's width; search_icon_size for the face.
	Q_INVOKABLE QVariantMap searchBar() const;

signals:
	void cornerRoundnessChanged();
};
