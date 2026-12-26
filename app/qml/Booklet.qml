import QtQuick

// One album's booklet in the open album (open_case.TrackListBackground and AlbumPresentation.arrange): a raised rim in
// the album's own background colour with the album's name on it, the paper sunk into it, and the track list on the
// paper. It slides out from behind its case as the album opens and back behind it as it closes, growing or shrinking
// with the flying case and moving with it (AlbumPresentation.advance and layout_rects, CaseFlight.paper_out and
// paper_on_screen); the case is drawn over it all the way. A closing booklet keeps its album and its places, so the
// next album's booklet can come out while it goes, and it removes itself once it is away.
Item {
	id: booklet
	// The open album view, which gives the places the booklet moves between.
	required property var view
	required property var album
	// The album's paper and text colours (ThemeFade.albumColors).
	required property var paperColors
	// Whether this is the open album's booklet, which takes clicks; a closing one does not.
	property bool current: true
	signal trackChosen(int index)
	// A long press on the booklet (windowPoint in the window).
	signal menuRequested(point windowPoint)

	// open_case.py: REVEAL_MS, PAPER_DELAY_MS and PAPER_FADE_SPEED.
	readonly property int revealMs: 420
	readonly property int paperDelayMs: 100
	readonly property real paperFadeSpeed: 4
	// How long the booklet waits before it slides out: PAPER_DELAY_MS behind a flying case, none for a case shown in
	// place (AlbumPresentation.reveal with no origin).
	property int openingDelayMs: booklet.paperDelayMs

	// Its places in the view, following the open album's layout while it is current, kept as they were once it
	// closes: the booklet's widget rect at rest and tucked behind the case, the case's rect, the booklet's insides
	// (OpenAlbumLayout.booklet), whether it lies over the case (too cramped beside it) and whether its tracks
	// overflow at rest (then the scroll bar shows).
	property rect restRect: booklet.view.bookletRect
	property rect tuckedRect: booklet.view.tuckedRect
	property rect caseRect: booklet.view.caseRect
	property var inside: booklet.view.inside
	property bool covered: booklet.view.covered
	property bool overflow: booklet.view.overflow
	// The booklet's resting left edge in the window, for the lean of its raised rim and knob.
	property real windowX: booklet.view.x + booklet.view.bookletRect.x

	// How far out the booklet is: 0 tucked behind the case, 1 at rest.
	property real paperAmount: 0
	// Opening (or open): the booklet moves between the tucked and resting places, around the case's slot. Closing:
	// between the tucked place and where it was when closing began, around where the case was then.
	property bool opening: true
	property rect closingPaperRect
	property rect closingCaseRect
	property real closingOpacity: 1
	// The case while it flies on the stage (window coordinates), which the booklet follows; null once it rests.
	property var followedCase: null

	function easeOutCubic(amount) {
		const rest = amount - 1
		return rest * rest * rest + 1
	}
	function lerpRect(from, to, amount) {
		return Qt.rect(from.x + (to.x - from.x) * amount, from.y + (to.y - from.y) * amount,
			from.width + (to.width - from.width) * amount, from.height + (to.height - from.height) * amount)
	}

	// Where the booklet is drawn, in the view: scaled about the case's rect as the flying case is to it, and moved
	// with the case's middle (scaled_paper and paper_on_screen). A booklet over the case stays where it is.
	readonly property rect paperRect: {
		const place = booklet.lerpRect(booklet.tuckedRect,
			booklet.opening ? booklet.restRect : booklet.closingPaperRect, booklet.paperAmount)
		const flying = booklet.followedCase
		if (!flying || booklet.covered)
			return place
		const anchor = booklet.opening ? booklet.caseRect : booklet.closingCaseRect
		const growth = Math.min(1, flying.width / Math.max(1, anchor.width))
		const anchorX = anchor.x + anchor.width / 2
		const anchorY = anchor.y + anchor.height / 2
		// The view's place now, not when the flight began: the compact album page slides while a case flies to it.
		const viewCorner = booklet.view.mapToItem(null, 0, 0)
		const caseX = flying.x + flying.width / 2 - viewCorner.x
		const caseY = flying.y + flying.height / 2 - viewCorner.y
		return Qt.rect(caseX + (place.x - anchorX) * growth, caseY + (place.y - anchorY) * growth,
			place.width * growth, place.height * growth)
	}
	// How much the booklet is scaled from its resting size while it follows a flying case.
	readonly property real paperGrowth: booklet.paperRect.width / Math.max(1, booklet.restRect.width)
	readonly property real paperOpacity: (booklet.opening ? 1 : booklet.closingOpacity)
		* Math.min(1, booklet.paperAmount * booklet.paperFadeSpeed)

	// Time since the booklet started moving, and how long closing takes it to slide in.
	property real paperElapsed: 0
	property real closingPaperMs: 0
	onPaperElapsedChanged: {
		if (booklet.opening) {
			const reveal = Math.max(0, booklet.paperElapsed - booklet.openingDelayMs) / booklet.revealMs
			booklet.paperAmount = booklet.easeOutCubic(Math.min(1, reveal))
		} else {
			booklet.paperAmount = booklet.closingPaperMs > 0
				? 1 - booklet.easeOutCubic(Math.min(1, booklet.paperElapsed / booklet.closingPaperMs)) : 0
		}
	}
	NumberAnimation {
		id: paperMotion
		target: booklet
		property: "paperElapsed"
		from: 0
		onFinished: {
			if (!booklet.opening)
				booklet.destroy()
		}
	}

	// The followed case's shadow is drawn with the booklet's (one shadow, AlbumView's shadow layer), so the case
	// casts none of its own while it is followed; it gets it back when it lands elsewhere or the booklet goes.
	function follow(albumCase) {
		booklet.followedCase = albumCase
		if (albumCase !== null)
			albumCase.ownShadow = false
	}
	function unfollow() {
		const albumCase = booklet.followedCase
		booklet.followedCase = null
		if (albumCase !== null)
			booklet.view.caseShadowReleased(albumCase, booklet)
	}
	Connections {
		target: booklet.followedCase
		// Landed in another holder (the grid or now playing): the case is no longer on the stage.
		function onParentChanged() {
			if (booklet.followedCase !== null && !booklet.view.stageItem.inFlight(booklet.followedCase))
				booklet.unfollow()
		}
	}
	Component.onDestruction: booklet.unfollow()

	// The case starts flying to the open album: the booklet waits, then slides out (AlbumPresentation.reveal). A case
	// already in its place (inPlace) has the booklet slide out at once.
	function startOpening(albumCase, inPlace) {
		paperMotion.stop()
		booklet.follow(albumCase)
		booklet.opening = true
		booklet.paperAmount = 0
		booklet.openingDelayMs = inPlace === true ? 0 : booklet.paperDelayMs
		paperMotion.to = booklet.openingDelayMs + booklet.revealMs
		paperMotion.duration = Theme.caseDuration(paperMotion.to)
		paperMotion.restart()
	}

	// The case is leaving: the booklet slides back behind it, taking as long as its share of the way out
	// (PlayerWindow.close_album and CaseFlight), and follows it until it lands. Unlike the Python app, the case does
	// not wait for the booklet: it leaves at once (the user's choice); only the booklet waits, when opening.
	function startClosing(albumCase) {
		paperMotion.stop()
		const paperShown = booklet.paperAmount
		booklet.current = false
		// Its places stay as they are now.
		booklet.restRect = Qt.rect(booklet.restRect.x, booklet.restRect.y, booklet.restRect.width, booklet.restRect.height)
		booklet.tuckedRect = Qt.rect(booklet.tuckedRect.x, booklet.tuckedRect.y, booklet.tuckedRect.width,
			booklet.tuckedRect.height)
		booklet.caseRect = Qt.rect(booklet.caseRect.x, booklet.caseRect.y, booklet.caseRect.width, booklet.caseRect.height)
		booklet.inside = booklet.inside
		booklet.covered = booklet.covered
		booklet.overflow = booklet.overflow
		booklet.windowX = booklet.windowX
		booklet.closingPaperRect = booklet.paperRect
		booklet.closingOpacity = booklet.paperOpacity
		const viewCorner = booklet.view.mapToItem(null, 0, 0)
		booklet.closingCaseRect = Qt.rect(albumCase.x - viewCorner.x, albumCase.y - viewCorner.y,
			albumCase.width, albumCase.height)
		booklet.follow(albumCase)
		booklet.opening = false
		booklet.closingPaperMs = booklet.revealMs * paperShown
		booklet.paperElapsed = 0
		booklet.paperAmount = paperShown
		paperMotion.to = Math.max(booklet.closingPaperMs, Theme.caseFlightMs)
		paperMotion.duration = Theme.caseDuration(paperMotion.to)
		paperMotion.restart()
	}

	// The case has come to rest in the open album, which draws its shadow from now on.
	function caseLanded() {
		booklet.followedCase = null
	}

	// Laid out at its resting size and scaled to where it is drawn, so the track list is not laid out again every
	// frame of a flight.
	x: booklet.paperRect.x
	y: booklet.paperRect.y
	width: booklet.restRect.width
	height: booklet.restRect.height
	transform: Scale { xScale: booklet.paperGrowth; yScale: booklet.paperGrowth }
	opacity: booklet.paperOpacity
	visible: booklet.paperAmount > 0
	enabled: booklet.current

	// The rim and the paper's well, built once a frame from what they depend on (a resize or a layout move changes
	// several of these one after another).
	property var rim: ({faceRect: Qt.rect(0, 0, 0, 0), border: 0, paperRadius: 0, wellOffset: Qt.point(0, 0)})
	property var well: ({})
	OncePerFrame {
		inputs: [booklet.windowX, booklet.width, booklet.height, Window.width, booklet.titled, booklet.inside.title.y,
			booklet.inside.title.height, controls.revision]
		onUpdate: {
			booklet.rim = controls.booklet(booklet.windowX, booklet.width, booklet.height, Window.width)
			booklet.well = controls.bookletWell(booklet.paper, booklet.rim.paperRadius, booklet.rim.wellOffset)
		}
	}
	readonly property rect face: booklet.rim.faceRect
	// The border and the well's walls take the album's own background, as the file browser would in its theme.
	readonly property color rimColor: booklet.paperColors.background
	readonly property color textColor: booklet.paperColors.text
	// themes.WELL_WALL_SHADE and paint_control's body shade.
	readonly property int wallDarkerPercent: 125
	readonly property int bodyDarkerPercent: 125
	readonly property real border: booklet.rim.border
	readonly property bool titled: booklet.album !== null && booklet.album.title !== ""
	// TrackListBackground.paintEvent: the paper fills the face inside the border, below the album name's band.
	readonly property real paperTop: booklet.titled
		? 2 * booklet.inside.title.y + booklet.inside.title.height - booklet.face.y
		: booklet.face.y + booklet.border
	readonly property rect paper: Qt.rect(booklet.face.x + booklet.border, booklet.paperTop,
		booklet.face.width - 2 * booklet.border,
		booklet.face.y + booklet.face.height - booklet.border - booklet.paperTop)

	FilledPath { pathData: booklet.rim.body; fill: controls.darker(booklet.rimColor, booklet.bodyDarkerPercent) }
	FilledPath { pathData: booklet.rim.face; fill: booklet.rimColor }
	FilledPath { pathData: booklet.well.wall; fill: controls.darker(booklet.rimColor, booklet.wallDarkerPercent) }
	FilledPath { pathData: booklet.well.paper; fill: booklet.paperColors.paper }

	MouseArea { anchors.fill: parent }  // clicks on the booklet do not close the album

	// The album's name, centred on the paper, on the rim above it; it keeps a gap on the left as wide as the one the
	// track list leaves for its scroll bar (AlbumTitle's contents margin). Double-clicking it plays the album.
	Text {
		readonly property real scrollBarGap: 1
		visible: booklet.titled
		x: booklet.inside.title.x + scrollBarGap
		y: booklet.inside.title.y
		width: booklet.inside.title.width - scrollBarGap
		height: booklet.inside.title.height
		horizontalAlignment: Text.AlignHCenter
		verticalAlignment: Text.AlignVCenter
		wrapMode: Text.Wrap
		text: booklet.album ? booklet.album.title : ""
		color: booklet.textColor
		font.family: Theme.fontFamily
		font.pixelSize: booklet.inside.titleFontSize
		MouseArea {
			anchors.fill: parent
			onDoubleClicked: booklet.trackChosen(0)
		}
	}

	function trackAt(windowPoint) { return trackTable.trackAt(windowPoint) }
	TrackTable {
		id: trackTable
		objectName: "trackTable"
		filter: booklet.view.trackFilter
		x: booklet.inside.table.x
		y: booklet.inside.table.y
		width: booklet.inside.table.width
		height: booklet.inside.table.height
		album: booklet.album
		inside: booklet.inside
		overflow: booklet.overflow
		paperColors: booklet.paperColors
		windowX: booklet.windowX + x
		onTrackChosen: (index) => booklet.trackChosen(index)
	}

	// A finger's press is taken by the booklet's and the tracks' mouse areas, so the album view's MenuPress under the
	// booklet never sees a long press here; this one, over them, only listens. A right click passes the mouse areas
	// and reaches the album view's.
	MenuPress {
		rightClicks: false
		onRequested: (windowPoint) => booklet.menuRequested(windowPoint)
	}
}
