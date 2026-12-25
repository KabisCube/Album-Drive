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

#include <limits>

class ControlShapes : public QObject
{
	Q_OBJECT
	// themes' Corner roundness (corner_roundness, 0 to 100 percent): how round every control's corners are, and the
	// window frame's. Shared by all ControlShapes; a binding that reads it follows it changing.
	Q_PROPERTY(qreal cornerRoundness READ cornerRoundness WRITE setCornerRoundness NOTIFY cornerRoundnessChanged)
	// The button thickness (ui_thickness, a percentage: 100 is 4 px of depth); and a number that changes whenever the
	// roundness or the thickness does: the shapes built here depend on both, so a binding that builds one reads
	// revision too, to be built again.
	Q_PROPERTY(qreal thickness READ thickness WRITE setThickness NOTIFY thicknessChanged)
	// themes.button_scale (the Button size setting over 44): the search bar's face and the check box's box take it.
	Q_PROPERTY(qreal buttonScale READ buttonScale WRITE setButtonScale NOTIFY revisionChanged)
	Q_PROPERTY(int revision READ revision NOTIFY revisionChanged)
	// TITLE_BUTTON_MAX_DEPTH: the title bar's controls (the window buttons and the album header in it) are no deeper.
	Q_PROPERTY(qreal titleDepthCap READ titleDepthCap CONSTANT)
	// themes.ui_depth(): how far the controls stand out at this thickness, in pixels.
	Q_PROPERTY(qreal depth READ depth NOTIFY revisionChanged)
	// The file browser's empty room under its list (its style sheet's bottom padding).
	Q_PROPERTY(qreal browserBottomPadding READ browserBottomPadding CONSTANT)

public:
	using QObject::QObject;

	qreal cornerRoundness() const;
	qreal thickness() const;
	void setThickness(qreal percent);
	qreal buttonScale() const;
	void setButtonScale(qreal scale);
	int revision() const { return m_revision; }
	qreal titleDepthCap() const;
	qreal depth() const;
	qreal browserBottomPadding() const;
	void setCornerRoundness(qreal percent);

	// A ThemedButton's shapes. The widget is width x height with its top left at windowX in a window viewWidth wide
	// (the body leans away from the window's middle, themes.control_offset). Returns, in the widget's coordinates:
	// shadow, body (undefined when pressed) and face as {svg, fillRule}, and iconRect, the whole-pixel square an icon of
	// iconSize is drawn in. centerFlatFace: the transport buttons' shorter paint rect (button_paint_rect).
	// maxDepth: the depth is capped there (a parent's maxThickness in Python: titleDepthCap on the title bar).
	// growth: the capped depth is scaled by it while the button springs up from flat after appearing
	// (thickness_growth; past 1 as the spring overshoots).
	Q_INVOKABLE QVariantMap button(qreal windowX, qreal width, qreal height, qreal viewWidth, bool pressed,
		bool centerFlatFace, qreal iconSize, qreal maxDepth = std::numeric_limits<qreal>::infinity(),
		qreal growth = 1) const;
	// A slider knob (KnobIcon.paint) in a handle of handleWidth x handleHeight whose left edge is at windowX:
	// shadow, body and face as {svg, fillRule}, in the handle's coordinates.
	Q_INVOKABLE QVariantMap knob(qreal windowX, qreal handleWidth, qreal handleHeight, qreal viewWidth,
		qreal maxDepth = std::numeric_limits<qreal>::infinity()) const;
	// A control painted by themes.paint_control in a rect of width x height whose left edge is at windowX, with the
	// buttons' corner radius (the scroll bar's knob, live_scrollbars): shadow, body and face, and faceRect.
	Q_INVOKABLE QVariantMap control(qreal windowX, qreal width, qreal height, qreal viewWidth) const;
	// themes.paint_control in any rect of an item whose left edge is at windowX (the tab bar's tab faces): shadow,
	// body (undefined when pressed) and face, and faceRect, in the item's coordinates.
	Q_INVOKABLE QVariantMap controlIn(const QRectF &rect, qreal windowX, qreal viewWidth, bool pressed) const;
	// The scroll bars in the window's side strips (SCROLLBAR_STYLE and the user's end gaps): width, grooveSide,
	// grooveEnd, endGap (the knob's face to the end of the area it scrolls, at rest) and knobFaceInset (the bar's
	// end to its knob's face).
	Q_INVOKABLE QVariantMap scrollBarMetrics() const;
	// themes.ChunkyCheckBox in a control height tall whose left edge is at windowX: shadow, body (undefined when
	// pressed), face, faceRect and tick (the check mark's open path, drawn with a 3 px round pen).
	Q_INVOKABLE QVariantMap checkBox(qreal windowX, qreal height, qreal viewWidth, bool pressed) const;
	// The text functions below measure and draw in the family's bold face unless bold is false: the Python app's
	// interface font is bold only when it is the default Album Round (apply_settings' interface_font, Theme's
	// interfaceBold); its headings and the logo are bold whatever the font.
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
		qreal centerY, bool bold = true) const;
	// main.transport_icon's drawing of an icon (play, pause, previous, next, ...) in its 32-unit square: pieces of
	// {svg, fillRule, filled, strokeWidth}; strokeWidth is -1 for pieces that are only filled.
	Q_INVOKABLE QVariantList icon(const QString &name) const;
	// window_frame.frame_paths: the app's own window frame around its content opening, as {face, body} (even-odd
	// {svg, fillRule}), and the opening alone (opening, empty while the frame is too narrow for one). The opening's top is titleHeight below the window's top right of titleLeft and besideTop to its
	// left; it ends at footerTop (NaN: a frame band above the window's bottom) and runs between leftColumnRight and
	// rightColumnLeft (NaN: the frame bands at the window's sides). depth is the surface depth; radius the opening's
	// rounding; outerRadius the window's own corners' (0: square, as Python's frame is; the rewrite rounds them).
	Q_INVOKABLE QVariantMap windowFrame(qreal width, qreal height, qreal titleHeight, qreal titleLeft, qreal besideTop,
		qreal footerTop, qreal depth, qreal radius, qreal leftColumnRight, qreal rightColumnLeft,
		qreal outerRadius) const;
	// themes.surface_depth: how deep raised surfaces (the window frame, the booklet's well) are at the UI thickness.
	Q_INVOKABLE qreal surfaceDepth() const;
	// themes.paint_raised_surface / raised_surface_face: a large panel (the browser column, the album header's panel, the
	// logo's background) with the controls' body: its face (the rect less the room the body extrudes into), the face's
	// rounded path (corner_radius of baseRadius) and the body below it (the fill darker by 125 %), or no body at zero
	// thickness. rect is in the item's coordinates, windowX the item's left in the window. depth < 0: surfaceDepth().
	Q_INVOKABLE QVariantMap raisedSurface(const QRectF &rect, qreal windowX, qreal viewWidth, qreal baseRadius = 8,
		qreal depth = -1) const;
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
	// How wide a one-line QLabel of text in the bold family at pixelSize asks to be (its sizeHint: QFontMetrics::
	// boundingRect of the text, which rounds the ink's extent out to whole pixels).
	Q_INVOKABLE int labelWidth(const QString &text, const QString &family, int pixelSize, bool bold = true) const;
	// QFontMetrics::horizontalAdvance of text in the bold family at pixelSize.
	Q_INVOKABLE int textAdvance(const QString &text, const QString &family, int pixelSize, bool bold = true) const;
	// How tall text in the bold family at pixelSize is when word-wrapped to width (QFontMetrics::boundingRect with
	// Qt::TextWordWrap, as a word-wrapped QLabel or list item measures itself): whole lines of the font's height.
	Q_INVOKABLE int wrappedTextHeight(const QString &text, const QString &family, int pixelSize, int width,
		bool bold = true) const;
	// How wide that text is, word-wrapped to width (the widest line: QFontMetrics::boundingRect's width).
	Q_INVOKABLE int wrappedTextWidth(const QString &text, const QString &family, int pixelSize, int width,
		bool bold = true) const;
	// ButtonTextSizing for one button: the largest pixel size up to requested at which text fits its button_text_rect
	// in face (dropdown: with the arrow's room), by height only (the width never shrinks text: the user's design).
	// The window's text buttons all use the smallest of theirs.
	Q_INVOKABLE int fittedButtonTextSize(const QString &text, const QString &family, int requested, const QRectF &face,
		bool dropdown, bool bold = true) const;
	// The least width of a text button: its text's letters at pixelSize, the least padding on both sides of them and a
	// headroom on both sides of the face (no button is narrower than its text: the user's design). 0 without text.
	Q_INVOKABLE qreal leastButtonWidth(const QString &text, const QString &family, int pixelSize, bool bold = true) const;
	// A text button's label (ThemedComboBox.paintEvent with draw_centered_text's fit): the outline in the bold family
	// at pixelSize, centred in button_text_rect of face (widened for it), a dropdown's elided; path ({svg, fillRule}), textRect and
	// scale (below 1 only when even the least padding cannot hold the text: a last resort).
	Q_INVOKABLE QVariantMap buttonText(const QString &text, const QString &family, int pixelSize, const QRectF &face,
		bool dropdown, bool bold = true) const;
	// A widget's whole-pixel font metrics (QWidget::fontMetrics, a QFontMetrics) of the bold UI font at a size:
	// height, ascent, descent and capHeight, as the Python app's widgets measure their text.
	Q_INVOKABLE QVariantMap fontMetrics(const QString &family, int pixelSize, bool bold = true) const;
	// themes.draw_centered_text: text's outline in the bold family at pixelSize, its letters centred across on
	// centerX and its capitals' middle on centerY, as {svg, fillRule}; inkWidth, the letters' width; capHeight
	// (QFontMetricsF::capHeight).
	Q_INVOKABLE QVariantMap centeredText(const QString &text, const QString &family, int pixelSize, qreal centerX,
		qreal centerY, bool bold = true) const;

	// main.FolderBrowser at the app's frame, a widget width x height with its left edge at windowX, in its own
	// coordinates. topPadding is its top_padding (set_top_padding). Gives the padding's result: viewport (the folder
	// rows' rect); well (well_rect), floor (floor_rect) and wellRadius; wall (the well's rounded rect, in
	// WELL_WALL_SHADE) and floorShape (the floor's rounded rect clipped by it) as {svg, fillRule}; and the folder
	// scroll bar beside the list: sideBarRect, sideBarMaskWidth (setMask: only its part left of the list shows),
	// sideBarShown (tall enough to use), and its groove margins grooveSide and grooveEnd (the style sheet's margin);
	// scrollBarEndGap, the gap at rest between a scroll bar's knob face and the ends of what it scrolls, and
	// knobFaceInset, how far that face rests inside the bar's ends.
	// The scroll bar has a strip of its own left of the list only while the list scrolls (user's design; Python's
	// strip is always there and holds the search button above the bar): stripShare 1 keeps the strip, 0 widens the
	// list to the search button's left edge, and in between it slides. stripRight is where the list's rim rests with
	// the strip. edgeGap is how far the browser's resting left edge is from the window's edge: the scroll bar is
	// centred between that edge and the strip's rim, so its gaps to both are the same (the Python app centres it
	// from the browser's own edge instead).
	// The search bar (FolderSearchBar) rests beside the logo, where Python's settings button is (user's design):
	// searchLeft is its left edge, centred like the scroll bar, searchFaceLeft its face's left edge, and searchWidth
	// its width when open, unrolled over the logo to the list's right edge (BROWSER_PADDING from the browser's right
	// edge, as Python's; with rightLikeLeft, the left rim's gap). listBottom is the list's resting bottom.
	// rimInset, when given: the list's rim sits that far inside the browser's left and right edges (negative:
	// outside them), whatever the strip (Android's compact page lines its well up with the frame's opening).
	Q_INVOKABLE QVariantMap folderBrowser(qreal windowX, qreal width, qreal height, qreal viewWidth,
		qreal topPadding, qreal edgeGap, qreal stripShare,
		bool rightLikeLeft = false, qreal rimInset = std::numeric_limits<qreal>::quiet_NaN()) const;
	// FolderSearchBar unrolled to outerWidth (from the closed width to the open one), in a bar height tall: a button's
	// face, body and shadow (see button), faceRect; iconRect and clearRect, the search or collapse icon's and the
	// clear icon's rects, in the face's left and right squares iconCell and clearCell; fieldRect, the text field's rect
	// (place_field) and innerWidth, the room between the squares; lineHeight, lineAscent and placeholderIndent, how
	// QLineEdit sets out its line in the field's font.
	Q_INVOKABLE QVariantMap searchBarParts(qreal windowX, qreal outerWidth, qreal height, qreal viewWidth, bool pressed,
		const QString &fieldFamily, int fieldPixelSize, bool fieldBold = true) const;
	// QFontMetrics::elidedText's advance: how wide the bold text is once elided at its right to fit the width.
	Q_INVOKABLE int elidedTextAdvance(const QString &text, const QString &family, int pixelSize, int width,
		bool bold = true) const;
	// QFontMetrics::elidedText in the bold font, its middle left out to fit the width (QLabel's elided paths).
	Q_INVOKABLE QString middleElidedText(const QString &text, const QString &family, int pixelSize, int width,
		bool bold = true) const;
	// FolderSearchBar: its face's height, the bar's height and the closed bar's width; search_icon_size for the face.
	Q_INVOKABLE QVariantMap searchBar() const;

signals:
	void cornerRoundnessChanged();
	void thicknessChanged();
	void revisionChanged();
private:
	int m_revision = 0;
};
