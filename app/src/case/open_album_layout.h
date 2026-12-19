// The open album's layout, ported from open_case.py (AlbumPresentation.layout_rects, arrange, fitted_paper_height,
// tracks_cramped, update_theme, fit_number_column; TrackTable.fit_scrollbar_ends; visible_case_face) and
// case_shell.fitted_case_rect. Checked against the Python app's own numbers (app/tools/check_open_album_layout.py).
#pragma once

#include <QObject>
#include <QRectF>
#include <QStringList>
#include <QVariantMap>

class OpenAlbumLayout : public QObject
{
	Q_OBJECT
	// The track list's text size and vertical spacing (the settings' Track list tab); revision changes with either,
	// and a binding that lays out the booklet reads it too, to be laid out again.
	Q_PROPERTY(int trackFontSize READ trackFontSize WRITE setTrackFontSize NOTIFY revisionChanged)
	Q_PROPERTY(int trackVerticalSpacing READ trackVerticalSpacing WRITE setTrackVerticalSpacing NOTIFY revisionChanged)
	// themes.ui_depth(): the booklet's thickness in pixels (ControlShapes::depth); its surfaces stand out at most
	// SURFACE_MAX_DEPTH of it.
	Q_PROPERTY(qreal uiDepth READ uiDepth WRITE setUiDepth NOTIFY revisionChanged)
	Q_PROPERTY(int revision READ revision NOTIFY revisionChanged)

public:
	using QObject::QObject;

	int trackFontSize() const;
	void setTrackFontSize(int pixelSize);
	int trackVerticalSpacing() const;
	void setTrackVerticalSpacing(int spacing);
	qreal uiDepth() const;
	void setUiDepth(qreal depth);
	int revision() const { return m_revision; }

	// Where the case and the booklet go in the presentation (the open album's area, at presentationX in a window
	// windowWidth wide), landscape and portrait, as AlbumPresentation.layout_rects places them at rest (the case
	// lifted). For each: front (the case's widget rect), caseRect (the case drawn in it, case_shell.fitted_case_rect),
	// booklet (its widget rect at rest), tucked (its widget rect hidden behind the case), covered (too cramped: the
	// booklet lies over the case and fills the presentation) and overflow (the tracks do not all fit at rest).
	// sideRoom is the least room beside a portrait case (the main window's shrink_album_side_room sets it).
	Q_INVOKABLE QVariantMap layouts(qreal presentationX, qreal width, qreal height, qreal sideRoom, qreal windowWidth,
		const QString &title, const QStringList &numbers, const QString &fontFamily) const;

	// The open album in the main window's album page (pageX, pageY, pageWidth, pageHeight, window coordinates), as
	// PlayerWindow.place_album_header and shrink_album_side_room place it: below a width the room beside the album
	// shrinks, the page's margin first, then the room beside a portrait case, down to the case reaching over its own
	// margins. With the app's frame (openingLeft and openingRight: the frame opening's sides, window x) the room
	// from the opening to the page counts too, and the page's right margin leaves the album the same room to the
	// opening's right edge as to its left (clear of the album scroll bar's band); without it (NaN) neither counts
	// and the right margin mirrors the left. Returns the presentation's rect in the window (x, y, width, height),
	// sideRoom, and layouts() for it. portrait says which layout's case the room is measured from; topRoom is the room
	// above it (place_album_header's header_top_gap: WINDOW_MARGIN - FRAME_BAND beside the logo, none compact).
	Q_INVOKABLE QVariantMap presentation(qreal pageX, qreal pageY, qreal pageWidth, qreal pageHeight, qreal windowWidth,
		qreal openingLeft, qreal openingRight, qreal topRoom, bool portrait, const QString &title,
		const QStringList &numbers, const QString &fontFamily) const;

	// QRectF::toRect(), which places the Python app's widgets: the rect on whole pixels.
	Q_INVOKABLE QRectF wholeRect(const QRectF &rect) const { return QRectF(rect.toRect()); }
	// case_shell.fitted_case_rect: the case as large as fits in rect, centred, or onFloor sat on its floor.
	Q_INVOKABLE QRectF fittedCase(const QRectF &rect, bool onFloor) const;

	// scroll_shadows.halftone_mask: the dots of a scrolled list's edge fade, width x height, fading away from the
	// top edge (or the bottom one), as {svg, fillRule}.
	Q_INVOKABLE QVariantMap halftone(int width, int height, bool bottom) const;

	// The booklet's insides for its widget rect (presentation coordinates): face, wellX/wellY, title and table (rects
	// in the booklet), the table's walls (leftWall, rightWall), the track rows (section, firstRowExtra, lineGap,
	// numberWidth), fittedHeight, the scroll bar (scrollBarWidth, scrollBarSide, grooveTop, grooveBottom) and the
	// fonts' pixel sizes (trackFontSize, titleFontSize). numbers are the tracks' numbers as shown.
	Q_INVOKABLE QVariantMap booklet(const QRectF &rect, qreal presentationX, qreal windowWidth, const QString &title,
		const QStringList &numbers, const QString &fontFamily) const;

	// main.NowPlayingCover, the case under "NOW PLAYING", for a cover widget width wide whose left edge is at coverX in
	// a window windowWidth wide: height, the widget's height for that width (heightForWidth); and for a widget of
	// coverHeight (it can be squeezed shorter): caseRect (image_rect, in the widget), shadowBottom (the bottom of the
	// case's shadow, NowPlayingPanel.balance_title_gap), faceTop (the top of the raised case's face, where
	// ArtworkHeading.gap ends), centerX (case_center_x, the
	// middle of the case's face) and widestLeft/widestRight (widest_case_span, where the face's edges are when the
	// case fills the width; the track title is drawn between them).
	Q_INVOKABLE QVariantMap nowPlayingCover(qreal coverX, qreal width, qreal coverHeight, qreal windowWidth) const;

	// The scroll bar's knob (QStyleSheetStyle's handle): its top and length in a groove of grooveLength for a list
	// scrolled to value of maximum, showing pageStep rows.
	// AlbumGrid.set_album_scale, fitted_icon_size and update_grid_size: the grid's case at percent (whole pixels),
	// shrunk to the view's width less 12 when wider, and the cell around it: iconWidth, iconHeight, cellWidth,
	// cellHeight. horizontalSpacing and verticalSpacing are the album spacing settings.
	Q_INVOKABLE QVariantMap gridCell(int percent, qreal viewWidth, int horizontalSpacing, int verticalSpacing) const;
	Q_INVOKABLE QVariantMap scrollKnob(int grooveLength, int value, int maximum, int pageStep) const;

signals:
	void revisionChanged();

private:
	int m_revision = 0;
};
