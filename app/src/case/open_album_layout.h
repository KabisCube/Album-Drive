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

public:
	using QObject::QObject;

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
	// margins. Returns the presentation's rect in the window (x, y, width, height), sideRoom, and layouts() for it.
	// portrait says which layout's case the room is measured from.
	Q_INVOKABLE QVariantMap presentation(qreal pageX, qreal pageY, qreal pageWidth, qreal pageHeight, qreal windowWidth,
		bool portrait, const QString &title, const QStringList &numbers, const QString &fontFamily) const;

	// QRectF::toRect(), which places the Python app's widgets: the rect on whole pixels.
	Q_INVOKABLE QRectF wholeRect(const QRectF &rect) const { return QRectF(rect.toRect()); }

	// scroll_shadows.halftone_mask: the dots of a scrolled list's edge fade, width x height, fading away from the
	// top edge (or the bottom one), as {svg, fillRule}.
	Q_INVOKABLE QVariantMap halftone(int width, int height, bool bottom) const;

	// The booklet's insides for its widget rect (presentation coordinates): face, wellX/wellY, title and table (rects
	// in the booklet), the table's walls (leftWall, rightWall), the track rows (section, firstRowExtra, lineGap,
	// numberWidth), fittedHeight, the scroll bar (scrollBarWidth, scrollBarSide, grooveTop, grooveBottom) and the
	// fonts' pixel sizes (trackFontSize, titleFontSize). numbers are the tracks' numbers as shown.
	Q_INVOKABLE QVariantMap booklet(const QRectF &rect, qreal presentationX, qreal windowWidth, const QString &title,
		const QStringList &numbers, const QString &fontFamily) const;

	// The scroll bar's knob (QStyleSheetStyle's handle): its top and length in a groove of grooveLength for a list
	// scrolled to value of maximum, showing pageStep rows.
	Q_INVOKABLE QVariantMap scrollKnob(int grooveLength, int value, int maximum, int pageStep) const;
};
