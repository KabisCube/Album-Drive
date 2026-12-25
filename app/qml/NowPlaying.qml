import QtQuick
import QtQuick.Shapes

// The playing album's case above the file browser (main.NowPlayingPanel turned round, the user's design): the case's
// widget (NowPlayingCover) at the top, the track's title (MarqueeTitle) under it, and the NOW PLAYING heading below
// the title, the grip, centred in the gap down to the file browser's list. Clicking the case opens the album. Its
// height follows from its width, as the Python app's layout makes it.
Item {
	id: nowPlaying
	signal caseClicked()
	// The whole panel is a grip, the heading at its bottom the handle (ArtworkHeading and NowPlayingCover): dragging
	// it up or down resizes the panel (dragged: the pointer's move down since the last), and letting go says how
	// fast it was moving (dragFinished: px/s, 0 when it was held still first, release_velocity).
	signal dragged(real delta)
	signal dragFinished(real velocity)
	// A right-click menu asked for on the case (show_playing_metadata_menu).
	signal menuRequested(point windowPoint)
	// Where its left edge is in the window, and the window's width (the case leans from the window's middle).
	property alias headingItem: heading
	required property real windowX
	required property real viewWidth
	// The cases' colours (factory.palette): the footprint's.
	required property var caseColors
	// The heading sits this far from the title's letters and from the list's top (user's choice: Python leaves about
	// 19 px above the letters and 5 below them); the panel ends listGap below the title's letters, where the holder
	// starts the list's well.
	readonly property real headingMargin: 8
	readonly property real listGap: 2 * nowPlaying.headingMargin + nowPlaying.headingMetrics.capHeight

	// NowPlayingPanel's layout: setSpacing(2) between its three parts.
	readonly property real spacing: 2
	// ArtworkHeading.sizeHint: a quarter flatter (HEADING_FLATTEN) than the text plus the sidebar's spacing above it
	// (the Fusion style's layout spacing, 6), never shorter than the text.
	readonly property real headingFlatten: 0.75
	readonly property real headingTopRoom: 6
	// MarqueeTitle.sizeHint: the text's height and this much more.
	readonly property real titleExtraHeight: 4

	// Python's widgets measure in whole pixels (QFontMetrics), so these do too.
	readonly property var headingMetrics: controls.fontMetrics(Theme.fontFamily, Theme.nowPlayingHeadingFontSize, Theme.interfaceBold)
	readonly property var titleMetrics: controls.fontMetrics(Theme.fontFamily, Theme.nowPlayingFontSize, Theme.interfaceBold)

	readonly property real headingHeight: Math.max(nowPlaying.headingMetrics.height,
		Math.round((nowPlaying.headingMetrics.height + nowPlaying.headingTopRoom) * nowPlaying.headingFlatten))
	readonly property real titleHeight: nowPlaying.titleMetrics.height + nowPlaying.titleExtraHeight
	// set_resizable: in the compact layout the panel's height is set from outside (the browser column's split) and
	// the case's widget takes what the heading and the title leave, up to the height its width asks.
	property bool resizable: false
	// The case's widget: as tall as its width asks (NowPlayingCover.heightForWidth), or less while resizable.
	readonly property real coverY: 0
	// The case's face top in this item (ArtworkHeading.gap rounds it in the cover's own coordinates).
	readonly property real caseFaceTop: nowPlaying.coverY + Math.round(nowPlaying.cover.faceTop)
	readonly property real fullCoverHeight: openLayout.nowPlayingCover(nowPlaying.windowX, nowPlaying.width, 0,
		nowPlaying.viewWidth).height
	readonly property var fullCover: openLayout.nowPlayingCover(nowPlaying.windowX, nowPlaying.width,
		nowPlaying.fullCoverHeight, nowPlaying.viewWidth)
	// NowPlayingPanel.arrange: everything but the case's widget: the spacing, the title down to its letters' bottom
	// and the heading's gap.
	readonly property real otherHeight: nowPlaying.spacing + nowPlaying.titleTextBottom + nowPlaying.listGap
	readonly property real fullHeight: nowPlaying.otherHeight + nowPlaying.fullCoverHeight
	// now_playing_limits' least height: the title and heading, never under a touch target (MINIMUM_TOUCH_TARGET).
	readonly property real minimumTouchTarget: 48
	readonly property real leastHeight: Math.max(nowPlaying.minimumTouchTarget, nowPlaying.otherHeight)
	// NowPlayingPanel.cover_limit: on the desktop the panel sizes itself to its content, so a drag there limits the
	// case's height instead (Infinity: the full height its width asks).
	property real coverLimit: Infinity
	readonly property real coverHeight: nowPlaying.resizable
		? Math.min(nowPlaying.fullCoverHeight, Math.max(0, nowPlaying.height - nowPlaying.otherHeight))
		: Math.min(nowPlaying.fullCoverHeight, Math.max(0, nowPlaying.coverLimit))
	readonly property var cover: nowPlaying.coverHeight < nowPlaying.fullCoverHeight
		? openLayout.nowPlayingCover(nowPlaying.windowX, nowPlaying.width, nowPlaying.coverHeight, nowPlaying.viewWidth)
		: nowPlaying.fullCover
	readonly property real titleY: nowPlaying.coverY + nowPlaying.coverHeight + nowPlaying.spacing
	// MarqueeTitle.paintEvent: the text's baseline, the line centred in the title's height.
	readonly property real titleBaseline: (nowPlaying.titleHeight - nowPlaying.titleMetrics.height) / 2 + nowPlaying.titleMetrics.ascent
	// The title's letters' bottom, from the title's top: their baseline, where the letters without descenders end
	// (the user's report: from the font's descent below it the heading looked low, its gap above the larger by
	// the descent). Descenders reach into the heading's margin.
	readonly property real titleTextBottom: nowPlaying.titleBaseline
	// The size the panel asks for on the desktop, read only there: never from its own height, so the moment the layout
	// turns resizable before its height follows can't loop.
	implicitHeight: nowPlaying.otherHeight + Math.min(nowPlaying.fullCoverHeight, Math.max(0, nowPlaying.coverLimit))

	// The holder interface the case stage uses: where the case rests, and taking it there.
	property alias slot: caseSlot
	function adoptCase(albumCase) {
		albumCase.parent = caseSlot
		albumCase.x = 0
		albumCase.y = 0
		albumCase.width = Qt.binding(() => caseSlot.width)
		albumCase.height = Qt.binding(() => caseSlot.height)
		albumCase.angle = 0
		albumCase.opacity = 1
		albumCase.windowX = Qt.binding(() => { nowPlaying.width; nowPlaying.x; nowPlaying.y; return caseSlot.mapToItem(null, 0, 0).x })
		albumCase.windowY = Qt.binding(() => { nowPlaying.height; nowPlaying.x; nowPlaying.y; return caseSlot.mapToItem(null, 0, 0).y })
	}

	// ArtworkHeading.paintEvent: NOW PLAYING centred on the case's face, in the gap between the title's letters and the
	// file browser's list (the panel's bottom); two rows of three dots either side, in the raised panels' side shade.
	Item {
		id: heading
		y: nowPlaying.titleY + nowPlaying.titleTextBottom
		width: nowPlaying.width
		height: nowPlaying.listGap
		readonly property string text: "NOW PLAYING"
		readonly property real middleY: heading.height / 2
		readonly property real middleX: nowPlaying.cover.centerX
		readonly property var letters: controls.centeredText(heading.text, Theme.fontFamily,
			Theme.nowPlayingHeadingFontSize, heading.middleX, heading.middleY, Theme.interfaceBold)
		FilledPath { pathData: heading.letters.path; fill: Theme.text }

		// paint_grips.
		readonly property real dot: Math.max(3, nowPlaying.headingMetrics.capHeight * 0.32)
		readonly property real pitch: heading.dot * 1.7
		readonly property real gripWidth: 2 * heading.pitch + heading.dot
		readonly property real gripHeight: heading.pitch + heading.dot
		readonly property real gripGap: Math.max(6, nowPlaying.headingMetrics.capHeight * 0.7)
		readonly property real halfInk: heading.letters.inkWidth / 2
		readonly property int bodyDarkerPercent: 125  // paint_raised_surface's side shade
		Repeater {
			model: 2 * 2 * 3  // two grips, two rows, three columns
			delegate: Rectangle {
				required property int index
				readonly property int grip: Math.floor(index / 6)
				readonly property int row: Math.floor(index / 3) % 2
				readonly property int column: index % 3
				readonly property real gripLeft: grip === 0
					? heading.middleX - heading.halfInk - heading.gripGap - heading.gripWidth
					: heading.middleX + heading.halfInk + heading.gripGap
				x: gripLeft + column * heading.pitch
				y: heading.middleY - heading.gripHeight / 2 + row * heading.pitch
				width: heading.dot
				height: heading.dot
				radius: heading.dot / 2
				antialiasing: true
				color: controls.darker(Theme.background, heading.bodyDarkerPercent)
			}
		}
	}

	// NowPlayingCover.paintEvent: while the case is away (flying, or open in the album view) its slot shows the faint
	// footprint it left (case_shell.paint_case_base: case_edge, the case's corner radius at its scale).
	// case_geometry.CASE_WIDTH and CASE_HEIGHT, case_shell.CASE_RADIUS and CASE_EDGE_INSET.
	readonly property real caseUnitsWide: 180
	readonly property real caseUnitsHigh: nowPlaying.caseUnitsWide * 1050 / 1202
	readonly property real caseRadius: 2.4
	readonly property real caseEdgeInset: 0.4
	Shape {
		id: footprint
		visible: !caseSlot.holdsCase
		readonly property real scaleX: caseSlot.width / nowPlaying.caseUnitsWide
		readonly property real scaleY: caseSlot.height / nowPlaying.caseUnitsHigh
		readonly property real insetX: nowPlaying.caseEdgeInset * footprint.scaleX
		readonly property real insetY: nowPlaying.caseEdgeInset * footprint.scaleY
		x: caseSlot.x + footprint.insetX
		y: caseSlot.y + footprint.insetY
		preferredRendererType: Shape.CurveRenderer
		ShapePath {
			strokeWidth: -1
			strokeColor: "transparent"
			fillColor: nowPlaying.caseColors.footprint
			PathRectangle {
				width: Math.max(0, caseSlot.width - 2 * footprint.insetX)
				height: Math.max(0, caseSlot.height - 2 * footprint.insetY)
				radius: nowPlaying.caseRadius * Math.min(footprint.scaleX, footprint.scaleY)
			}
		}
	}

	Item {
		id: caseSlot
		x: nowPlaying.cover.caseRect.x
		y: nowPlaying.coverY + nowPlaying.cover.caseRect.y
		width: nowPlaying.cover.caseRect.width
		height: nowPlaying.cover.caseRect.height
		// Whether the playing album's case rests here (adoptCase), rather than flying or open.
		property bool holdsCase: false
		onChildrenChanged: caseSlot.holdsCase = Array.from(caseSlot.children).some(child => child.trayColor !== undefined)
		MenuPress { onRequested: (windowPoint) => nowPlaying.menuRequested(windowPoint) }
	}

	// The grip: the whole panel, the case clickable within it (on Android by touch too, add_touch), past the touch
	// slop. A drag starts once the pointer has moved 3 px (the heading's threshold) or 6 px on the case.
	readonly property bool touchDrags: Qt.platform.os === "android"
	readonly property real headingDragThreshold: 3
	readonly property real caseDragThreshold: 6
	readonly property real touchSlop: 12
	readonly property int flickHoldMs: 80
	// touch_input.LONG_PRESS_MS: a finger held still this long on the case asks for its menu.
	readonly property int longPressMs: 450
	MouseArea {
		id: grip
		width: nowPlaying.width
		height: nowPlaying.height
		hoverEnabled: !nowPlaying.touchDrags
		function onCase(x, y) {
			return x >= caseSlot.x && x < caseSlot.x + caseSlot.width && y >= caseSlot.y && y < caseSlot.y + caseSlot.height
		}
		cursorShape: nowPlaying.touchDrags ? Qt.ArrowCursor
			: grip.onCase(grip.mouseX, grip.mouseY) && !grip.dragging ? Qt.PointingHandCursor : Qt.SizeVerCursor
		property bool pressedOnCase: false
		property bool dragging: false
		// The press became a long press (open_context_menu): its lift is no tap.
		property bool held: false
		pressAndHoldInterval: nowPlaying.longPressMs
		onPressAndHold: (mouse) => {
			if (!nowPlaying.touchDrags || grip.dragging || !grip.pressedOnCase)
				return
			grip.held = true
			nowPlaying.menuRequested(grip.mapToItem(null, mouse.x, mouse.y))
		}
		property real pressY: 0
		property real lastY: 0
		property real velocity: 0
		property double lastMoveTime: 0
		onPressed: (mouse) => {
			const windowY = grip.mapToItem(null, mouse.x, mouse.y).y
			grip.pressedOnCase = grip.onCase(mouse.x, mouse.y)
			grip.dragging = false
			grip.held = false
			grip.pressY = grip.lastY = windowY
			grip.velocity = 0
			grip.lastMoveTime = Date.now()
		}
		onPositionChanged: (mouse) => {
			if (!grip.pressed)
				return
			const windowY = grip.mapToItem(null, mouse.x, mouse.y).y
			const threshold = nowPlaying.touchDrags ? nowPlaying.touchSlop
				: grip.pressedOnCase ? nowPlaying.caseDragThreshold : nowPlaying.headingDragThreshold
			if (!grip.dragging && !grip.held && Math.abs(windowY - grip.pressY) >= threshold) {
				grip.dragging = true
				grip.lastY = grip.pressY
			}
			if (!grip.dragging)
				return
			const delta = windowY - grip.lastY
			const now = Date.now()
			grip.velocity = delta * 1000 / Math.max(1, now - grip.lastMoveTime)
			grip.lastMoveTime = now
			grip.lastY = windowY
			if (delta !== 0)
				nowPlaying.dragged(delta)
		}
		onReleased: (mouse) => {
			if (grip.held) {
				grip.held = false
			} else if (grip.dragging) {
				grip.dragging = false
				const held = Date.now() - grip.lastMoveTime > nowPlaying.flickHoldMs
				nowPlaying.dragFinished(held ? 0 : grip.velocity)
			} else if (grip.pressedOnCase && grip.onCase(mouse.x, mouse.y)) {
				nowPlaying.caseClicked()
			}
		}
	}

	MarqueeTitle {
		y: nowPlaying.titleY
		width: nowPlaying.width
		height: nowPlaying.titleHeight
		spanLeft: nowPlaying.cover.widestLeft
		spanRight: nowPlaying.cover.widestRight
		textBaseline: nowPlaying.titleBaseline
		text: playback.trackTitle
		pixelSize: Theme.nowPlayingFontSize
	}
}
