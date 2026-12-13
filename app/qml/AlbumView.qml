import QtQuick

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

	// The window's album page (window coordinates), which the open album is laid out in (PlayerWindow's album_page).
	property rect pageRect
	// The case stage, which flying cases are on.
	property var stageItem: null
	// How dark the grid behind gets.
	readonly property real dimming: 0.75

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
		if (albumView.album !== null)
			albumView.shownAlbum = albumView.album
	}
	readonly property string shownTitle: albumView.shownAlbum !== null ? albumView.shownAlbum.title : ""
	readonly property var trackNumbers: albumView.shownAlbum === null ? []
		: albumView.shownAlbum.tracks.map((track, index) => String(track.number || index + 1))
	readonly property var placement: openLayout.presentation(albumView.pageRect.x, albumView.pageRect.y,
		albumView.pageRect.width, albumView.pageRect.height, Window.width, albumView.portraitTarget,
		albumView.shownTitle, albumView.trackNumbers, Theme.fontFamily)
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
	readonly property var inside: openLayout.booklet(Qt.rect(albumView.bookletRect.x - albumView.originX,
		albumView.bookletRect.y - albumView.originY, albumView.bookletRect.width, albumView.bookletRect.height),
		albumView.placement.x, Window.width, albumView.shownTitle, albumView.trackNumbers, Theme.fontFamily)

	// The open album's booklet; closing ones go on by themselves.
	property var booklet: null
	Component {
		id: bookletComponent
		Booklet {}
	}

	// The case starts flying here: a new booklet for the album comes out from behind it. A booklet still going
	// away with this same case is gone at once (the case is taken back mid-flight, PlayerWindow.end_case_flight).
	function startOpening(albumCase) {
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
		albumView.booklet.startOpening(albumCase)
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

	Rectangle {
		anchors.fill: parent
		color: Theme.background
		opacity: albumView.isOpen ? albumView.dimming : 0
		Behavior on opacity { NumberAnimation { duration: Theme.caseFlightMs } }
	}
	MouseArea {
		anchors.fill: parent
		enabled: albumView.isOpen
		onClicked: albumView.closeRequested()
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

		Repeater {
			id: bookletShadows
			model: bookletLayer.children
			delegate: Item {
				id: piece
				required property var modelData
				readonly property var source: piece.modelData
				readonly property var flying: piece.source.followedCase ?? null

				Item {
					visible: piece.source.visible
					x: albumView.x + piece.source.x + Theme.floatingShadowX
					y: albumView.y + piece.source.y + Theme.floatingShadowY
					transform: Scale { xScale: piece.source.paperGrowth; yScale: piece.source.paperGrowth }
					FilledPath {
						pathData: piece.source.rim.shadow
						fill: shadows.solid
						opacity: piece.source.paperOpacity
					}
				}
				CaseShadow {
					visible: piece.flying !== null
					albumCase: piece.flying
					fill: shadows.solid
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
	Item {
		id: bookletLayer
		anchors.fill: parent
		z: albumView.covered ? 1 : 0
	}

	Item {
		id: caseSlot
		x: albumView.caseRect.x
		y: albumView.caseRect.y
		width: albumView.caseRect.width
		height: albumView.caseRect.height
	}
}
