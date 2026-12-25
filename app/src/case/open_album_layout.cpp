#include "open_album_layout.h"

#include "controls/raised_shapes.h"
#include "controls/slider_math.h"

#include <QFont>
#include <QFontMetrics>
#include <QFontMetricsF>
#include <QPainterPath>
#include <QRect>
#include <QSizeF>

#include <algorithm>
#include <cmath>

namespace {
// case_geometry and case_shell
constexpr double kCaseWidth = 180.0;
constexpr double kCaseHeight = kCaseWidth * 1050 / 1202;
constexpr double kCaseEdgeInset = 0.4;
constexpr double kCaseDepth = 6.0;
constexpr double kCaseShadowDepth = 8.0;
constexpr double kDefaultGridCaseWidth = 328.0 * 102 / 100;
// themes
constexpr double kControlHeadroom = 12.0;
constexpr double kDefaultUiDepth = 4.0;     // ui_depth() at the default thickness
constexpr double kSurfaceMaxDepth = 4.0;    // SURFACE_MAX_DEPTH
// open_case
constexpr double kTrackListGap = 12.0;
constexpr double kRoomyLandscapeWidth = 1000.0;
constexpr double kCrampedLandscapeWidth = 620.0;
constexpr double kCrampedSideRoom = 0.1;
constexpr int kMinVisibleTracks = 4;
constexpr double kMinTrackListWidth = 230.0;
constexpr double kCoveredPaperMargin = 8.0;
// open_case.track_list_border: the rim around the booklet's paper, narrower on Android.
#ifdef Q_OS_ANDROID
constexpr double kTrackListBorder = 8.0;
#else
constexpr double kTrackListBorder = 13.0;
#endif
constexpr double kTitleBandGap = -3.4;
constexpr double kTrackScrollBarGap = 1.0;
constexpr int kAlbumTitleFontBoost = 2;
// layout_rects
constexpr double kMostWidth = 1200.0;
constexpr double kWidthMargin = 20.0;
constexpr double kHeightMargin = 16.0;
constexpr double kLargestCase = 640.0;
constexpr double kLandscapeCaseShare = 0.55;
constexpr double kPaperToCaseShare = 0.9;
constexpr double kPaperOverlap = 8.0;
constexpr double kPortraitCaseHeightShare = 0.52;
constexpr double kTop = 8.0;
constexpr double kCaseLift = 4.0;
constexpr double kPortraitBottomRoom = 4.0;
constexpr double kPortraitTuck = 28.0;
constexpr double kLandscapeTuck = 16.0;
// update_theme: themes.NUMERIC_DEFAULTS track_list_font_size and track_list_vertical_spacing, row heights.
// themes.NUMERIC_DEFAULTS: the track list's text size and vertical spacing until the settings set them
// (OpenAlbumLayout::trackFontSize, trackVerticalSpacing).
constexpr int kDefaultTrackFontSize = 16;
constexpr int kDefaultTrackVerticalSpacing = -16;
int currentTrackFontSize = kDefaultTrackFontSize;
int currentTrackVerticalSpacing = kDefaultTrackVerticalSpacing;
// The controls' depth now (OpenAlbumLayout::uiDepth), and the raised surfaces' (surface_depth).
double currentUiDepth = kDefaultUiDepth;
double surfaceDepth() { return std::min(currentUiDepth, kSurfaceMaxDepth); }
constexpr int kRowMinimum = 44;
constexpr int kRowTextPadding = 12;
constexpr int kSectionFloor = 20;
constexpr int kSectionTextPadding = 8;
const QString kSectionSample = QStringLiteral("AgjÉ0123456789");
// The scroll bar (themes SCROLLBAR_STYLE, BASE_STYLE and TrackTable.fit_scrollbar_ends).
constexpr int kScrollBarWidth = 60;
constexpr int kScrollBarSide = 6;
constexpr int kScrollKnobMinimum = 36 + 2 * 12;
// main.py: ALBUM_PAGE_SIDE, ALBUM_ROOM_SHRINK_WIDTH and MIN_ALBUM_SIDE_ROOM.
constexpr double kAlbumPageSide = 16.0;
constexpr double kAlbumRoomShrinkWidth = 950.0;
constexpr double kMinAlbumSideRoom = 4.0;
constexpr double kPortraitSideRoom = 16.0;
// scroll_shadows.halftone_mask
constexpr int kHalftoneSpacing = 6;
constexpr double kHalftoneSideStart = 0.02;
constexpr double kHalftoneSideFade = 0.1;

double caseDepth(double width) { return kCaseDepth * width / kDefaultGridCaseWidth; }
double caseShadowDepth(double width) { return kCaseShadowDepth * width / kDefaultGridCaseWidth; }

QPointF controlOffset(double windowCenterX, double windowWidth, double depth)
{
	const double position = std::clamp(1 - 2 * windowCenterX / std::max(1.0, windowWidth), -1.0, 1.0);
	return QPointF(position * depth, depth);
}

// onFloor: case_shell.fitted_case_rect's bottom, the case sat on the floor of the room with any spare height above.
QRectF fittedWith(const QRectF &rect, double depth, double shadowDepth, bool onFloor = false)
{
	const QPointF shadow = raised::controlShadow(shadowDepth);
	const QRectF available = rect.adjusted(depth - shadow.x(), depth, -depth, -shadow.y());
	const QSizeF room(std::max(0.0, available.width()), std::max(0.0, available.height()));
	QRectF target(QPointF(), QSizeF(kCaseWidth, kCaseHeight).scaled(room, Qt::KeepAspectRatio));
	target.moveCenter(available.center());
	if (onFloor)
		target.moveBottom(available.bottom());
	return target;
}

// case_shell.fitted_case_rect
QRectF fittedCaseRect(const QRectF &rect, bool onFloor = false)
{
	const double width = fittedWith(rect, 0, 0, onFloor).width();
	return fittedWith(rect, caseDepth(width), caseShadowDepth(width), onFloor);
}

QRectF caseEdge(const QRectF &target)
{
	const double insetX = target.width() / kCaseWidth * kCaseEdgeInset;
	const double insetY = target.height() / kCaseHeight * kCaseEdgeInset;
	return target.adjusted(insetX, insetY, -insetX, -insetY);
}

// open_case.visible_case_face, for a rect in the presentation at presentationX in the window.
QRectF visibleCaseFace(const QRectF &rect, double presentationX, double windowWidth)
{
	const QRectF fitted = fittedCaseRect(rect);
	const QPointF offset = controlOffset(presentationX + fitted.center().x(), windowWidth, caseDepth(fitted.width()));
	return caseEdge(fitted.translated(-offset));
}

QVariantMap rectMap(const QRectF &rect)
{
	return {{QStringLiteral("x"), rect.x()}, {QStringLiteral("y"), rect.y()}, {QStringLiteral("width"), rect.width()},
		{QStringLiteral("height"), rect.height()}};
}

struct TrackMetrics
{
	int section = 0;
	int lineGap = 0;
	int firstRowExtra = 0;
	int numberWidth = 0;
};

QFont trackFont(const QString &family, int pixelSize)
{
	QFont font(family);
	font.setPixelSize(pixelSize);
	font.setWeight(QFont::Normal);
	return font;
}

// update_theme and fit_number_column
TrackMetrics trackMetrics(const QString &family, const QStringList &numbers)
{
	const QFont font = trackFont(family, currentTrackFontSize);
	const QFontMetricsF metrics(font);
	TrackMetrics result;
	const int rowHeight = std::max(kRowMinimum, QFontMetrics(font).height() + kRowTextPadding);
	const int minimum = std::max(kSectionFloor, int(metrics.tightBoundingRect(kSectionSample).height()) + kSectionTextPadding);
	result.section = std::max(minimum, rowHeight + currentTrackVerticalSpacing);
	result.lineGap = int(raised::pythonRound(result.section - metrics.capHeight()));
	result.firstRowExtra = int(raised::pythonRound(result.lineGap / 2.0));
	double widest = 0;
	for (const QString &number : numbers)
		widest = std::max(widest, metrics.tightBoundingRect(number).width());
	result.numberWidth = int(raised::pythonRound(result.lineGap + widest + result.lineGap));
	return result;
}

struct BookletInside
{
	QRectF face;
	QPoint well;
	int left = 0, top = 0, right = 0, bottom = 0, spacing = 0;
	QRect title;
	QRect table;
	double fittedHeight = 0;
	int headerLength = 0;
};

// AlbumPresentation.arrange (the booklet's layout) and fitted_paper_height, for a booklet widget of rect.
BookletInside bookletInside(const QRect &rect, double presentationX, double windowWidth, const QString &title,
	const TrackMetrics &rows, int rowCount, const QString &family)
{
	BookletInside inside;
	const double windowCenter = presentationX + rect.x() + rect.width() / 2.0;
	// themes.button_paint_rect and control_face
	const QRectF paint = QRectF(0, 0, rect.width(), rect.height()).adjusted(0, raised::kButtonShadow, 0, -raised::kButtonShadow);
	inside.face = paint.adjusted(kControlHeadroom, kControlHeadroom, -kControlHeadroom, 0)
		.translated(-controlOffset(windowCenter, windowWidth, currentUiDepth));
	const QPointF well = controlOffset(windowCenter, windowWidth, surfaceDepth());
	inside.well = QPoint(int(raised::pythonRound(well.x())), int(raised::pythonRound(well.y())));
	const bool titled = !title.isEmpty();
	const QRectF &face = inside.face;
	inside.left = int(raised::pythonRound(face.left() + kTrackListBorder));
	const int contentWidth = int(raised::pythonRound(face.width() - 2 * kTrackListBorder - kTrackScrollBarGap));
	inside.top = int(raised::pythonRound(face.top() + kTrackListBorder + (titled ? kTitleBandGap : inside.well.y())));
	inside.right = rect.width() - inside.left - contentWidth;
	inside.bottom = int(raised::pythonRound(rect.height() - (face.top() + face.height()) + kTrackListBorder));
	inside.spacing = titled ? int(raised::pythonRound(kTrackListBorder + kTitleBandGap + inside.well.y())) : 0;
	int y = inside.top;
	int titleHeight = 0;
	if (titled) {
		// QLabel.heightForWidth with the title's contents margin of one pixel on the left.
		QFont titleFont = trackFont(family, currentTrackFontSize + kAlbumTitleFontBoost);
		titleHeight = QFontMetrics(titleFont).boundingRect(QRect(0, 0, contentWidth - int(kTrackScrollBarGap), INT_MAX / 2),
			Qt::AlignCenter | Qt::TextWordWrap, title).height();
		inside.title = QRect(inside.left, y, contentWidth, titleHeight);
		y += titleHeight + inside.spacing;
	}
	inside.table = QRect(inside.left, y, contentWidth, std::max(0, rect.height() - inside.bottom - y));
	inside.headerLength = rowCount > 0 ? rowCount * rows.section + rows.firstRowExtra : 0;
	// The table's frameWidth(): with its style sheet's padding for the well's walls, the Python app's table reports
	// the larger wall (dumped at every size: 2 for a wall of 2, 1 for 1).
	const int tableFrame = std::max(std::abs(inside.well.x()), 0);
	inside.fittedHeight = inside.top + inside.bottom + 2 * tableFrame + inside.headerLength
		+ (titled ? titleHeight + inside.spacing : 0);
	return inside;
}

struct Placement
{
	QRectF front;
	QRectF paper;
	bool covered = false;
	bool overflow = false;
};

struct PaperFace
{
	double insetLeft = kControlHeadroom;
	double insetRight = kControlHeadroom;
	double top = raised::kButtonShadow + kControlHeadroom - currentUiDepth;
	double bottom = raised::kButtonShadow + currentUiDepth;
};

// AlbumPresentation.layout_rects with the case lifted (lift 1, as it is in flight and at rest).
Placement layoutRects(bool portrait, double progress, double width, double height, double sideRoom,
	double presentationX, double windowWidth, const PaperFace &paperFace, double fittedHeight, int headerLength, int rowCount, int section)
{
	constexpr double lift = 1.0;
	const double usableWidth = std::max(1.0, std::min(width - kWidthMargin, kMostWidth));
	const double availableHeight = std::max(1.0, height - kHeightMargin);
	Placement placement;
	QRectF paper;
	double paperWidth = 0;
	double room = 0;
	double paperHeight = 0;
	QRectF front;
	if (portrait) {
		const double caseWidth = std::min({width - 2 * sideRoom,
			availableHeight * kPortraitCaseHeightShare * kCaseWidth / kCaseHeight, kLargestCase});
		const double caseHeight = caseWidth * kCaseHeight / kCaseWidth;
		// The visible face is centred, and the booklet under it with it (the user's report: centring the case's
		// widget, as the Python app does, left them off centre, the face sitting to one side in it).
		const double widgetLeft = (width - caseWidth) / 2;
		const QRectF widgetFace = visibleCaseFace(QRectF(widgetLeft, kTop - kCaseLift * lift, caseWidth, caseHeight),
			presentationX, windowWidth);
		const double left = widgetLeft + width / 2 - widgetFace.center().x();
		const QRectF caseFace = visibleCaseFace(QRectF(left, kTop - kCaseLift * lift, caseWidth, caseHeight),
			presentationX, windowWidth);
		const double paperLeft = caseFace.left() - paperFace.insetLeft;
		paperWidth = caseFace.width() + paperFace.insetLeft + paperFace.insetRight;
		const double finish = caseFace.bottom() + caseDepth(caseFace.width()) + kTrackListGap - paperFace.top;
		const double caseTall = caseFace.height() + paperFace.top + paperFace.bottom;
		const double fitted = std::max(caseTall, fittedHeight);
		room = kTop + availableHeight - kPortraitBottomRoom - finish;
		placement.overflow = fittedHeight > room;
		paperHeight = std::max(1.0, std::min(room, fitted));
		front = QRectF(0, 0, caseWidth, caseHeight);
		front.moveCenter(QRectF(left, kTop, caseWidth, caseHeight).center());
		const double start = finish - paperHeight - kPortraitTuck;
		paper = QRectF(paperLeft, start + (finish - start) * progress, paperWidth, paperHeight);
	} else {
		const double caseWidth = std::min({usableWidth * kLandscapeCaseShare, availableHeight * kCaseWidth / kCaseHeight,
			kLargestCase});
		const double caseHeight = caseWidth * kCaseHeight / kCaseWidth;
		paperWidth = std::min(usableWidth - caseWidth + kPaperOverlap, caseWidth * kPaperToCaseShare);
		const double caseTop = kTop + (availableHeight - caseHeight) / 2;
		QRectF caseFace = visibleCaseFace(QRectF(0, caseTop - kCaseLift * lift, caseWidth, caseHeight), presentationX,
			windowWidth);
		const auto facesWidth = [&] {
			return caseFace.right() + kTrackListGap - paperFace.insetLeft + paperWidth - paperFace.insetRight - caseFace.left();
		};
		const double cramped = std::clamp((kRoomyLandscapeWidth - width) / (kRoomyLandscapeWidth - kCrampedLandscapeWidth),
			0.0, 1.0);
		paperWidth += std::max(0.0, width - facesWidth()) * cramped * (1 - kCrampedSideRoom);
		const double left = (width - facesWidth()) / 2 - caseFace.left();
		caseFace.translate(left, 0);
		const double top = caseFace.top() - paperFace.top;
		paperHeight = caseFace.height() + paperFace.top + paperFace.bottom;
		placement.overflow = fittedHeight > paperHeight;
		front = QRectF(0, 0, caseWidth, caseHeight);
		front.moveCenter(QRectF(left, caseTop, caseWidth, caseHeight).center());
		const double finish = caseFace.right() + kTrackListGap - paperFace.insetLeft;
		const double start = finish - paperWidth - kLandscapeTuck;
		paper = QRectF(start + (finish - start) * progress, top, paperWidth, paperHeight);
	}
	// tracks_cramped
	const int shownRows = std::max(1, std::min(kMinVisibleTracks, rowCount));
	const double chrome = fittedHeight - headerLength;
	const double height_ = portrait ? room : paperHeight;
	placement.covered = paperWidth < kMinTrackListWidth || height_ - chrome < shownRows * section;
	front.translate(0, -kCaseLift * lift);
	placement.front = front;
	placement.paper = paper;
	if (placement.covered) {
		placement.paper = QRectF(0, 0, width, height).adjusted(kCoveredPaperMargin, kCoveredPaperMargin,
			-kCoveredPaperMargin, -kCoveredPaperMargin);
		placement.overflow = fittedHeight > placement.paper.height();
	}
	return placement;
}

QVariantMap placementMap(const Placement &rest, const Placement &tucked)
{
	const QRect front = rest.front.toRect();
	const QRectF caseRect = fittedCaseRect(QRectF(0, 0, front.width(), front.height())).translated(front.topLeft());
	return {{QStringLiteral("front"), rectMap(QRectF(front))}, {QStringLiteral("caseRect"), rectMap(caseRect)},
		{QStringLiteral("booklet"), rectMap(QRectF(rest.paper.toRect()))},
		{QStringLiteral("tucked"), rectMap(QRectF(tucked.paper.toRect()))},
		{QStringLiteral("covered"), rest.covered}, {QStringLiteral("overflow"), rest.overflow}};
}
}  // namespace

QVariantMap OpenAlbumLayout::layouts(qreal presentationX, qreal width, qreal height, qreal sideRoom, qreal windowWidth,
	const QString &title, const QStringList &numbers, const QString &fontFamily) const
{
	const TrackMetrics rows = trackMetrics(fontFamily, numbers);
	const int rowCount = int(numbers.size());
	QVariantMap result;
	for (const bool portrait : {false, true}) {
		// The Python app lays out with the booklet's face and paper from the last arrange; repeating until they
		// settle gives the layout it comes to rest at.
		constexpr int kSettleRounds = 4;
		PaperFace paperFace;
		BookletInside inside;
		Placement rest;
		for (int round = 0; round < kSettleRounds; ++round) {
			rest = layoutRects(portrait, 1, width, height, sideRoom, presentationX, windowWidth, paperFace, inside.fittedHeight,
				inside.headerLength, rowCount, rows.section);
			const QRect booklet = rest.paper.toRect();
			inside = bookletInside(booklet, presentationX, windowWidth, title, rows, rowCount, fontFamily);
			paperFace.insetLeft = inside.face.left();
			paperFace.insetRight = booklet.width() - inside.face.right();
			paperFace.top = inside.face.top();
			paperFace.bottom = booklet.height() - inside.face.bottom();
		}
		rest = layoutRects(portrait, 1, width, height, sideRoom, presentationX, windowWidth, paperFace, inside.fittedHeight,
			inside.headerLength, rowCount, rows.section);
		const Placement tucked = layoutRects(portrait, 0, width, height, sideRoom, presentationX, windowWidth, paperFace,
			inside.fittedHeight, inside.headerLength, rowCount, rows.section);
		result.insert(portrait ? QStringLiteral("portrait") : QStringLiteral("landscape"), placementMap(rest, tucked));
	}
	return result;
}

QVariantMap OpenAlbumLayout::presentation(qreal pageX, qreal pageY, qreal pageWidth, qreal pageHeight,
	qreal windowWidth, qreal openingLeft, qreal openingRight, qreal topRoom, bool portrait, const QString &title,
	const QStringList &numbers, const QString &fontFamily) const
{
	// The rooms depend on the case, which depends on them; the Python app lays out again until they settle.
	constexpr int kSettleRounds = 4;
	const bool framed = !std::isnan(openingLeft) && !std::isnan(openingRight);
	// place_album_header: the room from the frame's opening to the page (frame_room).
	const double frameRoom = framed ? pageX - openingLeft : 0;
	double faceInset = 0;
	double pageRoom = kAlbumPageSide;
	double sideRoom = kPortraitSideRoom;
	QRectF rect;
	QVariantMap layout;
	for (int round = 0; round < kSettleRounds; ++round) {
		// shrink_album_side_room runs only on the app's frame; without it the page keeps ALBUM_PAGE_SIDE on its left
		// alone (album_page's layout margins) and the album its full side room.
		if (framed) {
			const double fullRoom = frameRoom + kAlbumPageSide + kPortraitSideRoom + faceInset;
			const double squeeze = std::max(0.0, kAlbumRoomShrinkWidth - windowWidth);
			const double room = std::max(kMinAlbumSideRoom, fullRoom - squeeze);
			const double adjustable = room - frameRoom - faceInset;
			pageRoom = std::max(0.0, std::min(kAlbumPageSide, adjustable));
			sideRoom = std::max(-faceInset, std::min(kPortraitSideRoom, adjustable - pageRoom));
		}
		// place_album_header: as much room to the opening's right edge as to its left one.
		const double rightMargin = framed
			? std::max(0.0, pageX + pageWidth - openingRight + (pageX + pageRoom - openingLeft)) : 0;
		rect = QRectF(pageX + pageRoom, pageY + topRoom, std::max(1.0, pageWidth - pageRoom - rightMargin),
			std::max(1.0, pageHeight - topRoom));
		layout = layouts(rect.x(), rect.width(), rect.height(), sideRoom, windowWidth, title, numbers, fontFamily);
		// CaseFront.body_rect: the case's face with the thickness it leans away from, in the front widget.
		const QVariantMap front = layout.value(portrait ? QStringLiteral("portrait") : QStringLiteral("landscape"))
			.toMap().value(QStringLiteral("front")).toMap();
		const QRectF frontRect(front.value(QStringLiteral("x")).toDouble(), front.value(QStringLiteral("y")).toDouble(),
			front.value(QStringLiteral("width")).toDouble(), front.value(QStringLiteral("height")).toDouble());
		const QRectF local(0, 0, frontRect.width(), frontRect.height());
		const QRectF body = fittedCaseRect(local).united(visibleCaseFace(local, rect.x() + frontRect.x(), windowWidth));
		faceInset = std::max(0.0, std::floor(std::min(body.left(), local.width() - body.right())));
	}
	layout.insert(QStringLiteral("x"), rect.x());
	layout.insert(QStringLiteral("y"), rect.y());
	layout.insert(QStringLiteral("width"), rect.width());
	layout.insert(QStringLiteral("height"), rect.height());
	layout.insert(QStringLiteral("sideRoom"), sideRoom);
	return layout;
}

QVariantMap OpenAlbumLayout::halftone(int width, int height, bool bottom) const
{
	QPainterPath dots;
	const double share = std::max(1, width);
	int row = 0;
	for (int distance = 0; distance < height; distance += kHalftoneSpacing, ++row) {
		const double y = bottom ? height - 1 - distance : distance;
		const double origin = (width / 2) % kHalftoneSpacing + (row % 2 ? kHalftoneSpacing / 2.0 : 0);
		const double fading = double(distance) / std::max(1, height);
		const int columns = int(std::ceil(double(width) / kHalftoneSpacing));
		for (int column = -1; column <= columns; ++column) {
			const double x = origin + column * kHalftoneSpacing;
			const double side = std::max(0.0, std::min({1.0, (x / share - kHalftoneSideStart) / kHalftoneSideFade,
				(1 - kHalftoneSideStart - x / share) / kHalftoneSideFade}));
			const double radius = kHalftoneSpacing / 2.0 * std::sqrt((1 - fading) * side);
			if (radius > 0)
				dots.addEllipse(QPointF(x, y), radius, radius);
		}
	}
	dots.setFillRule(Qt::WindingFill);
	return {{QStringLiteral("svg"), raised::svgPathData(dots)}, {QStringLiteral("fillRule"), int(dots.fillRule())}};
}

QVariantMap OpenAlbumLayout::booklet(const QRectF &rect, qreal presentationX, qreal windowWidth, const QString &title,
	const QStringList &numbers, const QString &fontFamily) const
{
	const TrackMetrics rows = trackMetrics(fontFamily, numbers);
	const QRect widget = rect.toRect();
	const BookletInside inside = bookletInside(widget, presentationX, windowWidth, title, rows, int(numbers.size()),
		fontFamily);
	const int gap = rows.lineGap;
	// TrackTable.fit_scrollbar_ends sets these margins from the bar's own geometry; at every size dumped from the
	// Python app (layout-python*.jsonl) they came to these distances from the line gap.
	constexpr int kGrooveTopBelowGap = 8;
	constexpr int kGrooveBottomBelowGap = 12;
	return {{QStringLiteral("face"), rectMap(inside.face)},
		{QStringLiteral("wellX"), inside.well.x()}, {QStringLiteral("wellY"), inside.well.y()},
		{QStringLiteral("title"), rectMap(QRectF(inside.title))},
		{QStringLiteral("table"), rectMap(QRectF(inside.table))},
		{QStringLiteral("leftWall"), std::max(inside.well.x(), 0)},
		{QStringLiteral("rightWall"), std::max(-inside.well.x(), 0)},
		{QStringLiteral("section"), rows.section},
		{QStringLiteral("firstRowExtra"), rows.firstRowExtra},
		{QStringLiteral("lineGap"), gap},
		{QStringLiteral("numberWidth"), rows.numberWidth},
		{QStringLiteral("fittedHeight"), inside.fittedHeight},
		{QStringLiteral("trackFontSize"), currentTrackFontSize},
		{QStringLiteral("titleFontSize"), currentTrackFontSize + kAlbumTitleFontBoost},
		{QStringLiteral("scrollBarWidth"), kScrollBarWidth},
		{QStringLiteral("scrollBarSide"), kScrollBarSide},
		{QStringLiteral("grooveTop"), gap - kGrooveTopBelowGap},
		{QStringLiteral("grooveBottom"), gap - kGrooveBottomBelowGap}};
}

QVariantMap OpenAlbumLayout::gridCell(int percent, qreal viewWidth, int horizontalSpacing, int verticalSpacing) const
{
	// case_geometry.GRID_CASE_WIDTH, and the cell's room around the case before the spacing settings.
	constexpr double kGridCaseWidth = 328.0;
	constexpr double kPercent = 100.0;
	constexpr double kCellSideRoom = 12.0;
	constexpr double kCellVerticalRoom = 16.0;
	constexpr int kViewSideRoom = 12;
	const QSize icon(int(std::nearbyint(kGridCaseWidth * percent / kPercent)),
		int(std::nearbyint(kGridCaseWidth * kCaseHeight / kCaseWidth * percent / kPercent)));
	const int available = std::max(1, int(viewWidth) - kViewSideRoom);
	const QSize fitted = icon.width() > available ? icon.scaled(available, icon.height(), Qt::KeepAspectRatio) : icon;
	const double shrink = double(fitted.width()) / std::max(1, icon.width());
	return {{QStringLiteral("iconWidth"), fitted.width()}, {QStringLiteral("iconHeight"), fitted.height()},
		{QStringLiteral("cellWidth"), int(std::nearbyint(fitted.width() + (kCellSideRoom + horizontalSpacing) * shrink))},
		{QStringLiteral("cellHeight"), int(std::nearbyint(fitted.height() + (kCellVerticalRoom + verticalSpacing) * shrink))}};
}

QVariantMap OpenAlbumLayout::scrollKnob(int grooveLength, int value, int maximum, int pageStep) const
{
	// QCommonStyle's SC_ScrollBarSlider with the style sheet's knob minimum.
	// With nothing to scroll (a bar that is hidden but still laid out) the knob fills the groove at the top.
	if (maximum <= 0 || qint64(maximum) + pageStep <= 0)
		return {{QStringLiteral("top"), 0}, {QStringLiteral("length"), grooveLength}};
	int length = int(qint64(pageStep) * grooveLength / (qint64(maximum) + pageStep));
	length = std::min(grooveLength, std::max(kScrollKnobMinimum, length));
	const int top = sliders::positionFromValue(0, maximum, value, grooveLength - length);
	return {{QStringLiteral("top"), top}, {QStringLiteral("length"), length}};
}

namespace {
// main.NowPlayingCover: setContentsMargins(10, 0, 10, 0), and the least size it keeps (setMinimumSize(64, 64)).
constexpr double kCoverSideMargin = 10.0;
constexpr double kCoverLeastHeight = 64.0;
// widest_case_span: the room it fits the case in is this many times as tall as it is wide (so only the width counts).
constexpr double kWidestRoomTallness = 4.0;
}  // namespace

QRectF OpenAlbumLayout::fittedCase(const QRectF &rect, bool onFloor) const
{
	return fittedCaseRect(rect, onFloor);
}

QVariantMap OpenAlbumLayout::nowPlayingCover(qreal coverX, qreal width, qreal coverHeight, qreal windowWidth) const
{
	const double contentWidth = width - 2 * kCoverSideMargin;
	// heightForWidth, with Python's round (halves to even).
	const double height = std::max(kCoverLeastHeight, std::nearbyint(std::max(1.0, contentWidth) * kCaseHeight / kCaseWidth));
	const QRectF contents(kCoverSideMargin, 0, contentWidth, coverHeight);
	// Centred on its own: fitted_case_rect leaves the room its shadow falls into on the left, which put the case
	// right of the middle (the user's report).
	QRectF caseRect = fittedCaseRect(contents, true);
	caseRect.moveCenter(QPointF(contents.center().x(), caseRect.center().y()));
	const double shift = controlOffset(coverX + caseRect.center().x(), windowWidth, caseDepth(caseRect.width())).x();
	QRectF room = contents;
	room.setHeight(room.width() * kWidestRoomTallness);
	const QRectF widest = fittedCaseRect(room);
	const double widestShift = controlOffset(coverX + widest.center().x(), windowWidth, caseDepth(widest.width())).x();
	const double shadowBottom = caseRect.bottom() + raised::controlShadow(caseShadowDepth(caseRect.width())).y();
	return {{QStringLiteral("height"), height}, {QStringLiteral("caseRect"), caseRect},
		{QStringLiteral("shadowBottom"), shadowBottom},
		{QStringLiteral("faceTop"), caseRect.top() - controlOffset(coverX + caseRect.center().x(), windowWidth,
			caseDepth(caseRect.width())).y()},
		{QStringLiteral("centerX"), caseRect.center().x() - shift},
		{QStringLiteral("widestLeft"), widest.left() - widestShift},
		{QStringLiteral("widestRight"), widest.right() - widestShift}};
}

int OpenAlbumLayout::trackFontSize() const
{
	return currentTrackFontSize;
}

void OpenAlbumLayout::setTrackFontSize(int pixelSize)
{
	if (pixelSize == currentTrackFontSize)
		return;
	currentTrackFontSize = pixelSize;
	++m_revision;
	emit revisionChanged();
}

qreal OpenAlbumLayout::uiDepth() const
{
	return currentUiDepth;
}

void OpenAlbumLayout::setUiDepth(qreal depth)
{
	if (depth == currentUiDepth)
		return;
	currentUiDepth = depth;
	++m_revision;
	emit revisionChanged();
}

int OpenAlbumLayout::trackVerticalSpacing() const
{
	return currentTrackVerticalSpacing;
}

void OpenAlbumLayout::setTrackVerticalSpacing(int spacing)
{
	if (spacing == currentTrackVerticalSpacing)
		return;
	currentTrackVerticalSpacing = spacing;
	++m_revision;
	emit revisionChanged();
}
