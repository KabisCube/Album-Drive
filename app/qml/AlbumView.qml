import QtQuick
import QtQuick.Effects

// An open album over the dimmed grid: its case and the booklet with the track list, side by side in a wide window
// and the booklet under the case in a tall one (open_case.AlbumPresentation.layout_rects, ported to
// OpenAlbumLayout). Turning the window between the two moves them over 350 ms. Clicking a track plays the album from
// there; clicking beside them closes the album.
//
// The booklet slides out from behind the case as it opens and back behind it as it closes (AlbumPresentation.advance,
// CaseFlight.paper_out and paper_on_screen). While the case flies, the booklet grows or shrinks with it and moves with
// it; the case is drawn over the booklet all the way.
Item {
	id: albumView
	property var album: null
	readonly property bool isOpen: albumView.album !== null
	signal closeRequested()
	signal trackChosen(int index)
	// A right-click menu asked for on the open album, over one of its tracks (its place in the album) or -1.
	signal menuRequested(point windowPoint, int trackIndex)
	// The open album's track search (user's design); another album starts without it.
	property string trackFilter: ""

	// The window's album page (window coordinates), which the open album is laid out in (PlayerWindow's album_page).
	property rect pageRect
	// The app frame's opening sides (window x; window_frame.opening_sides), or NaN without the app's frame.
	// The room above the album on its page (set by the window; place_album_header's header_top_gap).
	property real topRoom: 8
	property real openingLeft: NaN
	property real openingRight: NaN
	// The case stage, which flying cases are on.
	property var stageItem: null
	// How far the grid behind fades: PlayerWindow.set_album_backdrop_opacity leaves the albums at
	// ALBUM_BACKDROP_OPACITY (0.2) over the well under them, which keeps its colour.
	readonly property real albumBackdropOpacity: 0.2
	readonly property real dimming: 1 - albumView.albumBackdropOpacity

	// open_case: PORTRAIT_ASPECT_RATIO (the window is tall below this width to height) and the layout animation.
	readonly property real portraitAspectRatio: 1.1
	readonly property int layoutMs: 350
	readonly property bool portraitTarget: Window.width < Window.height * albumView.portraitAspectRatio
	// 0 landscape, 1 portrait, between while the layout moves.
	property real portraitMix: albumView.portraitTarget ? 1 : 0
	onPortraitTargetChanged: {
		layoutMotion.stop()
		if (!albumView.isOpen) {
			albumView.portraitMix = albumView.portraitTarget ? 1 : 0
			return
		}
		layoutMotion.from = albumView.portraitMix
		layoutMotion.to = albumView.portraitTarget ? 1 : 0
		layoutMotion.start()
	}
	// AlbumPresentation.arrange: an album shown afresh takes the window's layout at once.
	onIsOpenChanged: {
		if (albumView.isOpen) {
			layoutMotion.stop()
			albumView.portraitMix = albumView.portraitTarget ? 1 : 0
		}
	}
	NumberAnimation {
		id: layoutMotion
		target: albumView
		property: "portraitMix"
		duration: albumView.layoutMs
		easing.type: Easing.InOutCubic
	}

	// The album laid out: the open one, or the last one while nothing is open, so a closing booklet's places hold.
	property var shownAlbum: null
	onAlbumChanged: {
		if (albumView.album === null)
			return
		if (albumView.shownAlbum === null || albumView.shownAlbum.key !== albumView.album.key)
			albumView.trackFilter = ""
		albumView.shownAlbum = albumView.album
	}
	readonly property string shownTitle: albumView.shownAlbum !== null ? albumView.shownAlbum.title : ""
	readonly property var trackNumbers: albumView.shownAlbum === null ? []
		: albumView.shownAlbum.tracks.map((track, index) => String(track.number || index + 1))
	readonly property var placement: (openLayout.revision, openLayout.presentation(albumView.pageRect.x, albumView.pageRect.y,
		albumView.pageRect.width, albumView.pageRect.height, Window.width, albumView.openingLeft, albumView.openingRight,
		albumView.topRoom, albumView.portraitTarget,
		albumView.shownTitle, albumView.trackNumbers, Theme.fontFamily))
	// The presentation's top left in this item.
	readonly property real originX: albumView.placement.x - albumView.x
	readonly property real originY: albumView.placement.y - albumView.y

	function lerpRect(from, to, amount) {
		return Qt.rect(from.x + (to.x - from.x) * amount, from.y + (to.y - from.y) * amount,
			from.width + (to.width - from.width) * amount, from.height + (to.height - from.height) * amount)
	}
	// One of the layouts' rects, between landscape and portrait as the layout moves, in this item; whole: on whole
	// pixels, as the Python app's widgets are (QRectF.toRect).
	function placed(name, whole) {
		const between = albumView.lerpRect(albumView.placement.landscape[name], albumView.placement.portrait[name],
			albumView.portraitMix)
		const rect = whole ? openLayout.wholeRect(between) : between
		return Qt.rect(rect.x + albumView.originX, rect.y + albumView.originY, rect.width, rect.height)
	}
	readonly property rect caseRect: albumView.placed("caseRect", false)
	readonly property rect bookletRect: albumView.placed("booklet", true)
	readonly property rect tuckedRect: albumView.placed("tucked", true)
	readonly property var restingLayout: albumView.portraitMix >= 0.5 ? albumView.placement.portrait
		: albumView.placement.landscape
	readonly property bool covered: albumView.restingLayout.covered
	// show_scroll_bar_when_resting_overflows: measured in the layout the window is turning to.
	readonly property bool overflow: (albumView.portraitTarget ? albumView.placement.portrait
		: albumView.placement.landscape).overflow
	readonly property var inside: (openLayout.revision, openLayout.booklet(Qt.rect(albumView.bookletRect.x - albumView.originX,
		albumView.bookletRect.y - albumView.originY, albumView.bookletRect.width, albumView.bookletRect.height),
		albumView.placement.x, Window.width, albumView.shownTitle, albumView.trackNumbers, Theme.fontFamily))

	// The open album's booklet; closing ones go on by themselves.
	property var booklet: null
	Component {
		id: bookletComponent
		Booklet {}
	}

	// The case starts flying here: a new booklet for the album comes out from behind it. A booklet still going
	// away with this same case is gone at once (the case is taken back mid-flight, PlayerWindow.end_case_flight).
	function startOpening(albumCase, inPlace) {
		for (const leaving of bookletLayer.children) {
			if (leaving !== albumView.booklet && leaving.followedCase === albumCase)
				leaving.destroy()
		}
		if (albumView.booklet !== null)
			albumView.booklet.destroy()
		albumView.booklet = bookletComponent.createObject(bookletLayer, {
			view: albumView, album: albumView.album, paperColors: themeColors.albumColors(albumView.album.key)
		})
		albumView.booklet.trackChosen.connect(albumView.trackChosen)
		const opened = albumView.booklet
		// Not from a booklet going back behind its case.
		opened.menuRequested.connect((windowPoint) => {
			if (albumView.booklet === opened)
				albumView.menuRequested(windowPoint, opened.trackAt(windowPoint))
		})
		albumView.booklet.startOpening(albumCase, inPlace)
	}

	// The case is leaving: its booklet slides back behind it and goes.
	function startClosing(albumCase) {
		albumView.restingCase = null
		if (albumView.booklet !== null)
			albumView.booklet.startClosing(albumCase)
		albumView.booklet = null
	}

	// Closing with no case to follow: the booklet goes at once.
	function dropPaper() {
		albumView.restingCase = null
		if (albumView.booklet !== null)
			albumView.booklet.destroy()
		albumView.booklet = null
	}

	// A booklet stopped following a case: the case casts its own shadow again, unless this view still draws it.
	function caseShadowReleased(albumCase, releasingBooklet) {
		if (albumCase === null || albumCase === albumView.restingCase)
			return
		for (const other of bookletLayer.children) {
			if (other !== releasingBooklet && other.followedCase === albumCase)
				return
		}
		albumCase.ownShadow = true
	}

	property alias slot: caseSlot
	// An open album's case floats: its shadow falls FLOATING_SHADOW away.
	readonly property real caseFloating: 1
	// The case resting here, whose shadow this view draws with the booklet's.
	property var restingCase: null
	function adoptCase(albumCase) {
		if (albumView.booklet !== null)
			albumView.booklet.caseLanded()
		albumView.restingCase = albumCase
		albumCase.ownShadow = false
		albumCase.floating = albumView.caseFloating
		albumCase.parent = caseSlot
		albumCase.x = 0
		albumCase.y = 0
		albumCase.width = Qt.binding(() => caseSlot.width)
		albumCase.height = Qt.binding(() => caseSlot.height)
		albumCase.angle = 0
		albumCase.opacity = 1
		albumCase.windowX = Qt.binding(() => { albumView.width; albumView.x; caseSlot.x; return caseSlot.mapToItem(null, 0, 0).x })
		albumCase.windowY = Qt.binding(() => { albumView.height; albumView.y; caseSlot.y; return caseSlot.mapToItem(null, 0, 0).y })
	}

	// How dim the grid is now, as it fades in and out; flying cases going into or out of it match it.
	readonly property real gridDimming: dimmer.opacity
	// The dimming it is fading toward (and has once settled).
	readonly property real gridDimmingTarget: albumView.isOpen ? albumView.dimming : 0
	readonly property color dimColor: dimmer.color
	// Inside the window frame's opening it is cut to the opening's rounded corners, so it never lies square over
	// the frame's rim (the user's report: it showed in the opening's corners on Android).
	Item {
		id: dimmer
		anchors.fill: parent
		clip: true
		readonly property color color: Theme.panel
		readonly property bool followsOpening: (albumView.openingShape?.svg ?? "") !== ""
		opacity: albumView.isOpen ? albumView.dimming : 0
		// PlayerWindow.fade_album_backdrop
		Behavior on opacity { NumberAnimation { duration: Theme.caseDuration(Theme.caseFlightMs) } }
		Rectangle {
			anchors.fill: parent
			visible: !dimmer.followsOpening
			color: dimmer.color
		}
		FilledPath {
			visible: dimmer.followsOpening
			x: -albumView.x
			y: -albumView.y
			pathData: albumView.openingShape
			fill: dimmer.color
		}
	}
	MouseArea {
		anchors.fill: parent
		enabled: albumView.isOpen
		// Not the lift of a long press, which asked for the menu.
		onClicked: if (!TouchPress.held) albumView.closeRequested()
	}
	MenuPress {
		enabled: albumView.isOpen
		onRequested: (windowPoint) => albumView.menuRequested(windowPoint,
			albumView.booklet !== null ? albumView.booklet.trackAt(windowPoint) : -1)
	}

	// Cases flying between now playing and the grid while an album is open pass behind it: under its shadows, booklets
	// and case. (The Python app's CaseFlight.behind leaves out only the case and booklet, so its flights cross over
	// the shadows; the open album's shadows falling on them was asked for instead.) Its origin is the window's, like
	// the case stage's layers. They are cut off above flightFloor (window y: the top of the transport bar's band,
	// which has no background of its own), so one never shows behind the bar's controls and lands in a cell the bar
	// half covers without a jump.
	property real flightFloor: Window.height
	// The main window frame's opening (WindowFrame.openingShape; its svg empty for none): the shadows of the album
	// resting open are cut to its rounded corners, so none falls onto the frame (in a short window they reach past
	// its bottom). Not while a booklet follows a flying case, whose shadow may be beyond the opening.
	property var openingShape: null
	readonly property bool openingCut: (albumView.openingShape?.svg ?? "") !== ""
		&& !Array.from(bookletLayer.children).some(child => (child.followedCase ?? null) !== null)
	property alias behindFlights: behindFlights
	Item {
		x: -albumView.x
		y: -albumView.y
		width: Window.width
		height: albumView.flightFloor
		clip: true
		Item {
			id: behindFlights
			width: Window.width
			height: Window.height
		}
	}

	// The open album's shadows, drawn once together so they never darken each other where they overlap
	// (AlbumPresentation.paintEvent): every booklet's, while it comes out, rests or goes back, the case each booklet
	// follows while it flies, and the resting case's. Those cases leave their shadows to this layer meanwhile. All
	// fall FLOATING_SHADOW away. It covers the window, as flying cases go beyond the album view.
	Item {
		id: shadows
		x: -albumView.x
		y: -albumView.y
		width: Window.width
		height: Window.height
		readonly property color color: controls.shadowColor(Theme.background)
		readonly property color solid: Qt.rgba(shadows.color.r, shadows.color.g, shadows.color.b, 1)
		readonly property bool anything: bookletShadows.count > 0 || albumView.restingCase !== null
		visible: shadows.anything
		opacity: shadows.color.a
		layer.enabled: shadows.visible
		layer.effect: MultiEffect {
			maskEnabled: albumView.openingCut
			maskSource: shadowCut
			maskThresholdMin: 0.5
			maskSpreadAtMin: 1
		}
		OpeningCut {
			id: shadowCut
			opening: albumView.openingShape
		}

		Repeater {
			id: bookletShadows
			model: bookletLayer.children
			delegate: Item {
				id: piece
				required property var modelData
				readonly property var source: piece.modelData
				readonly property var flying: piece.source.followedCase ?? null

				// Cut off where the booklet is.
				Item {
					x: albumView.bookletArea.x
					y: albumView.bookletArea.y
					width: albumView.bookletArea.width
					height: albumView.bookletArea.height
					clip: true
					Item {
						visible: piece.source.visible
						x: albumView.x + piece.source.x + Theme.floatingShadowX - parent.x
						y: albumView.y + piece.source.y + Theme.floatingShadowY - parent.y
						transform: Scale { xScale: piece.source.paperGrowth; yScale: piece.source.paperGrowth }
						FilledPath {
							pathData: piece.source.rim.shadow
							fill: shadows.solid
							opacity: piece.source.paperOpacity
						}
					}
				}
				// Cut off where the case is: a case lifted out of a half hidden cell is drawn only inside the albums'
				// area until it is all inside it, and so is its shadow.
				Item {
					readonly property rect bounds: piece.flying !== null && albumView.stageItem !== null
						? albumView.stageItem.drawnArea(piece.flying) : Qt.rect(0, 0, shadows.width, shadows.height)
					x: bounds.x
					y: bounds.y
					width: bounds.width
					height: bounds.height
					clip: true
					CaseShadow {
						x: (piece.flying !== null ? piece.flying.x : 0) - parent.x
						y: (piece.flying !== null ? piece.flying.y : 0) - parent.y
						visible: piece.flying !== null
						albumCase: piece.flying
						fill: shadows.solid
					}
				}
			}
		}
		Item {
			x: albumView.x + caseSlot.x
			y: albumView.y + caseSlot.y
			FilledPath {
				x: Theme.floatingShadowX
				y: Theme.floatingShadowY
				pathData: albumView.restingCase !== null ? albumView.restingCase.geometry.shadow : undefined
				fill: shadows.solid
			}
		}
	}

	// Before the case's slot, so a resting case is drawn over the booklets sliding out from behind it; after it when
	// the booklet is too cramped beside the case and lies over it.
	// Booklets are cut off at the bottom of the albums' area (PlayerWindow.library_pages, which the Python app's booklet
	// and a closing case's paper are drawn in), so one going back with its case never shows behind the transport bar.
	readonly property rect albumsArea: albumView.stageItem !== null
		? albumView.stageItem.albumsArea : Qt.rect(albumView.x, albumView.y, albumView.width, albumView.height)
	// Unlike the Python app's, the cut reaches the window's left edge (user, 2026-12-23), so a booklet going to or
	// coming from now playing with its case is drawn over the sidebar, as the case is.
	readonly property rect bookletArea: Qt.rect(0, albumView.albumsArea.y,
		albumView.albumsArea.x + albumView.albumsArea.width, albumView.albumsArea.height)
	Item {
		x: albumView.bookletArea.x - albumView.x
		y: albumView.bookletArea.y - albumView.y
		width: albumView.bookletArea.width
		height: albumView.bookletArea.height
		clip: true
		z: albumView.covered ? 1 : 0
		Item {
			id: bookletLayer
			x: -parent.x
			y: -parent.y
			width: albumView.width
			height: albumView.height
		}
	}

	Item {
		id: caseSlot
		x: albumView.caseRect.x
		y: albumView.caseRect.y
		width: albumView.caseRect.width
		height: albumView.caseRect.height
	}
}
