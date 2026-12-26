import QtQuick
import QtQuick.Effects
import QtQuick.Shapes

// The albums of the folder being browsed, as cases in a grid. A cell holds its album's case unless the case is away
// (open, in now playing or flying); then the cell shows the faint footprint the case left (case_shell.paint_case_base).
Item {
	id: albumGrid
	required property CaseStage stage
	required property var caseColors
	// The window frame's opening (WindowFrame.openingShape, null or an empty svg for none), in the window's
	// coordinates: the albums, their background and the edge fades are cut to its rounded corners, so nothing square
	// shows over the frame's rim (the user's report; the grid reaches the opening's corners on Android).
	property var openingShape: null
	readonly property bool cutsToOpening: (albumGrid.openingShape?.svg ?? "") !== ""
	layer.enabled: albumGrid.cutsToOpening
	layer.effect: MultiEffect {
		maskEnabled: true
		maskSource: gridCut
		maskThresholdMin: 0.5
		maskSpreadAtMin: 1
	}
	OpeningCut {
		id: gridCut
		opening: albumGrid.openingShape
		offset: Qt.point(albumGrid.x, albumGrid.y)
	}
	signal albumClicked(int row)
	// A right-click menu asked for on the grid, over an album (its row) whose case is in its cell, or -1
	// (show_album_metadata_menu: itemAt, and not away_at).
	signal menuRequested(point windowPoint, int row)
	// A two-finger pinch on Android: begun, its scale since it began, and ended.
	signal pinchStarted()
	signal pinchScaled(real factor)
	signal pinchFinished()
	// PlayerWindow.reveal_album_in_grid: the album scrolled to the middle of the grid; false when it isn't shown.
	function revealAlbum(key) {
		const row = albums.rowOf(key)
		if (row < 0)
			return false
		grid.positionViewAtIndex(row, GridView.Center)
		return true
	}
	// QListWidget.scrollToItem: the album scrolled just into sight.
	function showAlbum(key) {
		const row = albums.rowOf(key)
		if (row >= 0)
			grid.positionViewAtIndex(row, GridView.Contain)
	}
	// For Drive.qml.
	readonly property alias view: grid

	// case_shell: CASE_RADIUS and CASE_EDGE_INSET in case units of a 180-unit-wide case.
	readonly property real caseUnits: 180
	readonly property real caseRadius: 2.4
	readonly property real caseEdgeInset: 0.4
	// album_grid: the reflow animation's length.
	readonly property int reflowMs: 260

	// The album size slider's percentage (album_scale; set by the holder) and the spacing settings' defaults
	// (NUMERIC_DEFAULTS album_horizontal_spacing and album_vertical_spacing). AlbumGrid.update_grid_size: the case is
	// GRID_CASE_WIDTH at that percentage, shrunk to fit a narrow view, and the cell is the case and its room.
	property int albumScale: 102
	readonly property int horizontalSpacing: Theme.albumHorizontalSpacing
	readonly property int verticalSpacing: Theme.albumVerticalSpacing
	readonly property var cellSize: openLayout.gridCell(albumGrid.albumScale, albumGrid.viewWidth,
		albumGrid.horizontalSpacing, albumGrid.verticalSpacing)
	readonly property real cellWidth: albumGrid.cellSize.cellWidth
	readonly property real cellHeight: albumGrid.cellSize.cellHeight
	readonly property real caseWidth: albumGrid.cellSize.iconWidth
	readonly property real caseHeight: albumGrid.cellSize.iconHeight
	// AlbumGrid.center_items: as many columns as fit, but no more than there are albums, and every row centred on its
	// own, a short last row included.
	// setViewportMargins' right margin: the albums stop short of the scroll bar on the frame's widened band.
	property real viewRightMargin: 0
	readonly property real viewWidth: albumGrid.width - albumGrid.viewRightMargin
	readonly property int columns: Math.max(1, Math.min(albums.count, Math.floor(albumGrid.viewWidth / albumGrid.cellWidth)))
	// AlbumGrid.center_items: the rows start top_inset down (the header's gap; set by the holder) and the content
	// ends this much below the last row.
	property real topInset: 0
	readonly property real bottomRoom: 4
	// The view's scroll range, for the scroll bar outside it.
	readonly property real scrollTop: grid.originY - grid.topMargin
	readonly property int scrollMaximum: Math.max(0, Math.round(grid.topMargin + grid.contentHeight + grid.bottomMargin
		- grid.height))
	readonly property int scrollValue: Math.round(grid.contentY - albumGrid.scrollTop)
	function scrollTo(value) { grid.contentY = albumGrid.scrollTop + value }
	// A scroll bar elsewhere that scrolls these albums (add_outside_scroll_bar): while it is held the rows wait.
	property bool scrollBarHeld: false

	// AlbumGrid's whole rows: the top row always keeps the gap the first row has above it, except at the very bottom.
	// row_snaps: every row pitch (the cell's height) down from the top, and the end.
	function rowSnaps() {
		const pitch = Math.max(1, albumGrid.cellHeight)
		const snaps = []
		for (let snap = 0; snap < albumGrid.scrollMaximum; snap += pitch)
			snaps.push(snap)
		snaps.push(albumGrid.scrollMaximum)
		return snaps
	}
	function nearestRowSnap(value) {
		return albumGrid.rowSnaps().reduce((best, snap) => Math.abs(snap - value) < Math.abs(best - value) ? snap : best)
	}
	// The scroll animation (240 ms, OutCubic) and ROW_SNAP_SETTLE_MS; a touchpad moves a row every PIXEL_ROW_STEP.
	readonly property int rowGlideMs: 240
	readonly property int rowSnapSettleMs: 180
	readonly property real pixelRowStep: 80
	property real rowGlidePosition: 0
	property real rowGlideTarget: 0
	property bool rowGliding: false
	property real pixelRemainder: 0
	function glideToRow(target) {
		albumGrid.rowGlideTarget = target
		rowGlide.stop()
		rowGlide.from = albumGrid.scrollValue
		rowGlide.to = target
		rowGlide.start()
	}
	onRowGlidePositionChanged: {
		if (rowGlide.running)
			albumGrid.scrollTo(Math.round(albumGrid.rowGlidePosition))
	}
	NumberAnimation {
		id: rowGlide
		target: albumGrid
		property: "rowGlidePosition"
		duration: albumGrid.rowGlideMs
		easing.type: Easing.OutCubic
		onFinished: rowSettle.restart()
	}
	onScrollValueChanged: { rowSettle.restart(); albumGrid.refreshHover() }
	onScrollBarHeldChanged: if (!albumGrid.scrollBarHeld) rowSettle.restart()
	// snap_to_row: once nothing holds or moves the albums, the nearest row glides to the top.
	Timer {
		id: rowSettle
		interval: albumGrid.rowSnapSettleMs
		onTriggered: {
			if (!albumGrid.visible)
				return
			if (albumGrid.scrollBarHeld || rowGlide.running) {
				rowSettle.restart()
				return
			}
			const target = albumGrid.nearestRowSnap(albumGrid.scrollValue)
			if (target !== albumGrid.scrollValue) {
				if (wheelLog.enabled)
					wheelLog.write("settle " + JSON.stringify({from: albumGrid.scrollValue, to: target}))
				albumGrid.glideToRow(target)
			}
		}
	}
	WheelClicks { id: rowClicks }
	// AlbumGrid.wheelEvent: a wheel click, or PIXEL_ROW_STEP of touchpad, moves a row from the nearest row.
	// wheelLog (ALBUM_DRIVE_WHEEL_LOG): the event's raw values and what the grid did with it, as one line.
	function logWheel(details, steps, base) {
		wheelLog.write("wheel " + JSON.stringify(Object.assign(details, {steps: steps,
			pixelRemainder: albumGrid.pixelRemainder, scroll: albumGrid.scrollValue, maximum: albumGrid.scrollMaximum,
			gliding: rowGlide.running, base: base, target: albumGrid.rowGlideTarget})))
	}
	function wheel(angleDelta, pixelDelta, details) {
		let steps = 0
		if (pixelDelta !== 0) {
			// A swipe the other way starts from nothing (the user's change: Python keeps the leftover, which ate the
			// start of a reversed swipe, up to a whole row of it).
			if (albumGrid.pixelRemainder !== 0 && (pixelDelta > 0) !== (albumGrid.pixelRemainder > 0))
				albumGrid.pixelRemainder = 0
			albumGrid.pixelRemainder += pixelDelta
			steps = Math.trunc(albumGrid.pixelRemainder / albumGrid.pixelRowStep)
			albumGrid.pixelRemainder -= steps * albumGrid.pixelRowStep
		} else if (angleDelta !== 0) {
			steps = rowClicks.add(angleDelta)
		}
		if (steps === 0) {
			if (wheelLog.enabled)
				albumGrid.logWheel(details, 0, null)
			return
		}
		const base = albumGrid.nearestRowSnap(rowGlide.running ? albumGrid.rowGlideTarget : albumGrid.scrollValue)
		albumGrid.glideToRow(albumGrid.nearestRowSnap(Math.max(0, Math.min(albumGrid.scrollMaximum,
			base - steps * Math.max(1, albumGrid.cellHeight)))))
		if (wheelLog.enabled)
			albumGrid.logWheel(details, steps, base)
	}

	// The cell showing an album, or null; cells register themselves as they are made and dropped.
	property var cells: ({})
	function cellOf(key) {
		const cell = albumGrid.cells[key]
		return cell === undefined ? null : cell
	}

	// AlbumGrid.set_hover: the album under the pointer (its key, "" for none) lifts, grows and turns a random angle up
	// to the Random rotation either way (Theme.hover*); the one it leaves settles back. Lifting takes liftMs
	// (OutCubic), turning tiltMs (InOutCubic). A pointer over a case that is away (open or in now playing), off the
	// cases, or the grid covered (hoverAllowed false: a menu or an open album over it, as Python's grid gets a
	// leave event then) hovers nothing.
	property string hoverKey: ""
	property bool hoverAllowed: true
	readonly property int liftMs: 180
	readonly property int tiltMs: 180
	// random.uniform(-1, 1) for the turn (Drive.qml fixes it to compare with the Python app).
	property var randomTurn: () => 2 * Math.random() - 1
	// The pointer's last place over the view, while it is there.
	property point hoverPoint: Qt.point(NaN, NaN)
	function setHover(key) {
		if (key === albumGrid.hoverKey)
			return
		const left = albumGrid.cellOf(albumGrid.hoverKey)
		if (left !== null) {
			left.animateLift(0)
			left.animateTilt(0)
		}
		albumGrid.hoverKey = key
		const entered = albumGrid.cellOf(key)
		if (entered !== null) {
			entered.animateLift(1)
			entered.animateTilt(Theme.hoverRotation * albumGrid.randomTurn())
		}
	}
	// indexAt: the album whose cell (the last row's moved to centre it) holds the point, in the view's coordinates.
	function keyAt(point) {
		if (isNaN(point.x))
			return ""
		const contentPoint = Qt.point(point.x - grid.x, point.y + grid.contentY)
		for (const key in albumGrid.cells) {
			const cell = albumGrid.cells[key]
			const left = cell.x + cell.rowShift
			if (contentPoint.x >= left && contentPoint.x < left + grid.cellWidth && contentPoint.y >= cell.y
					&& contentPoint.y < cell.y + grid.cellHeight)
				return cell.albumCase !== null && !albumGrid.stage.isAway(key) ? key : ""
		}
		return ""
	}
	// mouseMoveEvent: a real move of the pointer picks the album under it (not while an album is dragged: Python's
	// drag takes the pointer's moves).
	function pointerMoved(point) {
		if (point.x === albumGrid.hoverPoint.x && point.y === albumGrid.hoverPoint.y)
			return
		albumGrid.hoverPoint = point
		if (albumGrid.dragKey !== "")
			return
		// The pointer's place given again where a drag was let go is no move.
		if (!isNaN(albumGrid.dragEndPoint.x)) {
			const same = Math.abs(point.x - albumGrid.dragEndPoint.x) < albumGrid.samePointTolerance
				&& Math.abs(point.y - albumGrid.dragEndPoint.y) < albumGrid.samePointTolerance
			albumGrid.dragEndPoint = Qt.point(NaN, NaN)
			if (same)
				return
		}
		albumGrid.keyHover = false
		albumGrid.setHover(albumGrid.hoverAllowed ? albumGrid.keyAt(point) : "")
	}
	function pointerLeft() {
		albumGrid.hoverPoint = Qt.point(NaN, NaN)
		if (!albumGrid.keyHover)
			albumGrid.setHover("")
	}
	// refresh_hover: when the albums move under a still pointer (a scroll) and another album comes under it, the
	// hovered one settles and nothing new lifts until the pointer moves ("layout/settings updates must not create
	// new tilts").
	function refreshHover() {
		if (albumGrid.keyHover)
			return
		if (albumGrid.hoverKey !== "" && albumGrid.keyAt(albumGrid.hoverPoint) !== albumGrid.hoverKey)
			albumGrid.setHover("")
	}
	onHoverAllowedChanged: if (!albumGrid.hoverAllowed) albumGrid.setHover("")
	// set_album_scale and hideEvent settle the hovered album.
	onAlbumScaleChanged: {
		albumGrid.setHover("")
		if (albumGrid.keyHover)
			Qt.callLater(albumGrid.showKeyFocus)
	}
	onVisibleChanged: if (!albumGrid.visible) albumGrid.setHover("")
	// set_hover_options: a new Random rotation turns the turned cases in proportion, at once. A case still turning
	// goes on to its target in proportion (Python stops it where it is, which can leave a settling case turned).
	property real appliedRotation: Theme.hoverRotation
	Connections {
		target: Theme
		function onHoverRotationChanged() {
			const ratio = albumGrid.appliedRotation !== 0 ? Theme.hoverRotation / albumGrid.appliedRotation : 0
			albumGrid.appliedRotation = Theme.hoverRotation
			for (const key in albumGrid.cells)
				albumGrid.cells[key].scaleTilt(ratio)
		}
	}
	// ---- The custom order (set_custom_order, startDrag, dropEvent and move_album) ----
	// While the albums are in the custom order, a case dragged with the mouse moves its album: a copy of the case,
	// drawn once as it was picked up (Python's drag pixmap, at its lift and turn, its lean where it was), follows
	// the pointer, held where it was taken; let go over an album's cell, the dragged album takes that album's place
	// (over no album, the last place) and the order is saved. The others glide to their new places, and the dropped
	// one from where it was let go. Let go outside the albums, nothing moves. The hover lets go as the drag starts.
	readonly property bool customOrder: albums.sortMode === "custom"
	property string dragKey: ""
	property var dragPreview: null
	property point dragGrab: Qt.point(0, 0)
	// Where the press was and where the case rested then, in the content's coordinates.
	property point dragPressContent: Qt.point(0, 0)
	property point dragRestPlace: Qt.point(0, 0)
	// Over the albums and their cases' flights.
	readonly property int dragPreviewZ: 10
	// Where the drag was let go (the view's coordinates; NaN once the pointer has moved on): the press held the pointer
	// from the hover, which is given its place again at the release, and that is no move (after Python's drop
	// nothing lifts until the pointer moves). Within this much of it the place counts as the same.
	property point dragEndPoint: Qt.point(NaN, NaN)
	readonly property real samePointTolerance: 1
	// Where a dropped album's case is shown as its cell moves (the drop's place), by key, for retarget.
	property var dropPlaces: ({})
	function contentPointOf(windowPoint) {
		const point = grid.mapFromItem(null, windowPoint.x, windowPoint.y)
		return Qt.point(point.x + grid.contentX, point.y + grid.contentY)
	}
	function startDrag(cell, windowPoint) {
		albumGrid.setHover("")
		const albumCase = cell.albumCase
		const corner = albumCase.mapToItem(null, 0, 0)
		const preview = albumGrid.stage.makeCase({key: cell.key, trayColor: cell.trayColor, artworkUrl: cell.artworkUrl,
			caseColors: albumGrid.stage.caseColors, windowX: albumCase.windowX, windowY: albumCase.windowY})
		preview.z = albumGrid.dragPreviewZ
		preview.x = corner.x
		preview.y = corner.y
		preview.width = albumCase.width
		preview.height = albumCase.height
		preview.angle = albumCase.angle
		albumGrid.dragPreview = preview
		albumGrid.dragGrab = Qt.point(windowPoint.x - corner.x, windowPoint.y - corner.y)
		albumGrid.dragPressContent = albumGrid.contentPointOf(cell.pressWindowPoint)
		albumGrid.dragRestPlace = Qt.point(cell.targetX, cell.targetY)
		albumGrid.dragKey = cell.key
		albumGrid.moveDrag(windowPoint)
	}
	function moveDrag(windowPoint) {
		if (albumGrid.dragPreview === null)
			return
		albumGrid.dragPreview.x = windowPoint.x - albumGrid.dragGrab.x
		albumGrid.dragPreview.y = windowPoint.y - albumGrid.dragGrab.y
	}
	function endDrag(windowPoint) {
		if (albumGrid.dragKey !== "" && windowPoint !== undefined)
			albumGrid.dragEndPoint = albumGrid.mapFromItem(null, windowPoint.x, windowPoint.y)
		if (albumGrid.dragPreview !== null)
			albumGrid.dragPreview.destroy()
		albumGrid.dragPreview = null
		albumGrid.dragKey = ""
	}
	// indexAt: the album whose cell (the last row's moved to centre it) holds the point, in the view's coordinates,
	// away or not; -1 for none.
	function rowAt(point) {
		const contentPoint = Qt.point(point.x - grid.x, point.y + grid.contentY)
		for (const key in albumGrid.cells) {
			const cell = albumGrid.cells[key]
			const left = cell.x + cell.rowShift
			if (contentPoint.x >= left && contentPoint.x < left + grid.cellWidth && contentPoint.y >= cell.y
					&& contentPoint.y < cell.y + grid.cellHeight)
				return cell.index
		}
		return -1
	}
	function drop(windowPoint) {
		const key = albumGrid.dragKey
		albumGrid.endDrag(windowPoint)
		const viewPoint = albumGrid.mapFromItem(null, windowPoint.x, windowPoint.y)
		if (key === "" || viewPoint.x < 0 || viewPoint.y < 0 || viewPoint.x >= albumGrid.viewWidth
				|| viewPoint.y >= albumGrid.height)
			return
		const source = albums.rowOf(key)
		const found = albumGrid.rowAt(viewPoint)
		const target = found >= 0 ? found : albums.count - 1
		if (source < 0 || source === target)
			return
		// The dropped case starts where it was let go: its resting place moved as far as the pointer moved.
		const contentPoint = albumGrid.contentPointOf(windowPoint)
		albumGrid.dropPlaces[key] = Qt.point(albumGrid.dragRestPlace.x + contentPoint.x - albumGrid.dragPressContent.x,
			albumGrid.dragRestPlace.y + contentPoint.y - albumGrid.dragPressContent.y)
		// Row-based hover animations must not pass to another album: every lift and turn ends at once.
		albumGrid.hoverKey = ""
		for (const cellKey in albumGrid.cells)
			albumGrid.cells[cellKey].settleNow()
		if (albums.moveAlbum(source, target))
			albumGrid.focusKey = key
		else
			delete albumGrid.dropPlaces[key]
	}
	onCustomOrderChanged: if (!albumGrid.customOrder) albumGrid.endDrag()
	// QDrag's Escape: the drag ends where it is and nothing moves; the release that follows is no drop.
	Shortcut {
		sequences: ["Esc"]
		enabled: albumGrid.dragKey !== ""
		onActivated: albumGrid.endDrag()
	}

	// Where each album's case was shown as the model was made again (the sort changed, or the folder was read
	// again): the new cells' cases glide from there to their own places, as a reflow does. Kept for one reflow's
	// time, so a cell made later (scrolled to) does not glide from an old place.
	property var placesBefore: ({})
	function nearView(top) {
		return top + albumGrid.caseHeight > grid.contentY - grid.height && top < grid.contentY + 2 * grid.height
	}
	Connections {
		target: albums
		function onModelAboutToBeReset() {
			// clear: the hover belongs to the old cells (a key focus lifts its album again once the new ones are in).
			albumGrid.hoverKey = ""
			const places = {}
			for (const key in albumGrid.cells) {
				const cell = albumGrid.cells[key]
				places[key] = Qt.point(cell.lastTargetX + Math.round(cell.offsetX),
					cell.lastTargetY + Math.round(cell.offsetY))
			}
			albumGrid.placesBefore = places
			placesExpiry.restart()
		}
		function onModelReset() {
			if (albumGrid.keyHover)
				Qt.callLater(albumGrid.showKeyFocus)
		}
	}

	// Keys (the user's addition, 2026-12-19: Python's event filter swallows them in its grid). Tab gives the grid the
	// focus; while it came by key (KeyboardFocus.shows) the focused album lifts and turns as a hovered one does, until
	// the pointer moves. The arrows go to the album beside, above or below (the nearest across, as short rows are
	// centred), Home and End to the first and last, Page Up and Page Down a view's worth of rows; the grid glides a
	// whole row at a time to keep it in sight. Return and Enter open it as a click does. A click gives the grid the
	// focus (on the clicked album) without showing it, as for every control. An arrow at the grid's edge (Left at a
	// row's start, Right at its end, Up on the top row, Down on the last) goes on to the next control that way
	// (KeyboardFocus.toward, the user's design).
	property string focusKey: ""
	// The hover shows the focused album, not the one under the pointer.
	property bool keyHover: false
	readonly property bool showsKeyFocus: KeyboardFocus.shows(grid) && albumGrid.hoverAllowed
	onShowsKeyFocusChanged: {
		if (albumGrid.showsKeyFocus) {
			albumGrid.showKeyFocus()
		} else if (albumGrid.keyHover) {
			albumGrid.keyHover = false
			albumGrid.setHover(albumGrid.hoverAllowed ? albumGrid.keyAt(albumGrid.hoverPoint) : "")
		}
	}
	function rowCountOf(row) { return Math.min(albumGrid.columns, albums.count - row * albumGrid.columns) }
	function rowShiftOf(row) { return (albumGrid.columns - albumGrid.rowCountOf(row)) * albumGrid.cellWidth / 2 }
	// Rows in scroll coordinates: row r's cells start topInset + r rows down.
	function rowTopOf(row) { return albumGrid.topInset + row * albumGrid.cellHeight }
	function rowSeen(row) {
		const top = albumGrid.rowTopOf(row)
		return top + albumGrid.cellHeight > albumGrid.scrollValue && top < albumGrid.scrollValue + albumGrid.height
	}
	// The first album of the first row wholly in sight.
	function firstSeenIndex() {
		const pitch = Math.max(1, albumGrid.cellHeight)
		const row = Math.max(0, Math.ceil((albumGrid.scrollValue - albumGrid.topInset) / pitch))
		return Math.min(albums.count - 1, row * albumGrid.columns)
	}
	// The focused album, kept while it is in the folder and in sight; else the first one in sight.
	function showKeyFocus() {
		if (albums.count === 0 || !albumGrid.showsKeyFocus)
			return
		const index = albums.rowOf(albumGrid.focusKey)
		if (index < 0 || !albumGrid.rowSeen(Math.floor(index / albumGrid.columns)))
			albumGrid.focusKey = albums.album(albumGrid.firstSeenIndex()).key
		albumGrid.keyHover = true
		albumGrid.setHover(albumGrid.focusKey)
	}
	readonly property int pageRows: Math.max(1, Math.floor((albumGrid.height - albumGrid.topInset)
		/ Math.max(1, albumGrid.cellHeight)))
	// The album in row targetRow nearest across to the album at index.
	function nearestInRow(index, targetRow) {
		const columns = albumGrid.columns
		const row = Math.floor(index / columns)
		const middle = albumGrid.rowShiftOf(row) + (index % columns + 0.5) * albumGrid.cellWidth
		const column = Math.round((middle - albumGrid.rowShiftOf(targetRow)) / albumGrid.cellWidth - 0.5)
		return targetRow * columns + Math.max(0, Math.min(albumGrid.rowCountOf(targetRow) - 1, column))
	}
	// The album a key moves the focus to, or undefined for a key the grid has no use for.
	function keyTarget(key, index) {
		const last = albums.count - 1
		const row = Math.floor(index / albumGrid.columns)
		const lastRow = Math.floor(last / albumGrid.columns)
		const toRow = (rowStep) => albumGrid.nearestInRow(index, Math.max(0, Math.min(lastRow, row + rowStep)))
		switch (key) {
		case Qt.Key_Left: return index % albumGrid.columns === 0 ? index : index - 1
		case Qt.Key_Right: return index % albumGrid.columns === albumGrid.rowCountOf(row) - 1 ? index : index + 1
		case Qt.Key_Up: return toRow(-1)
		case Qt.Key_Down: return toRow(1)
		case Qt.Key_PageUp: return toRow(-albumGrid.pageRows)
		case Qt.Key_PageDown: return toRow(albumGrid.pageRows)
		case Qt.Key_Home: return 0
		case Qt.Key_End: return last
		}
		return undefined
	}
	// The album's case at rest, in the view's coordinates (its cell's place when the cell is not made).
	function focusedCaseRect(index) {
		const cell = albumGrid.cellOf(albums.album(index).key)
		if (cell !== null)
			return cell.mapToItem(grid, cell.caseX, cell.caseY, cell.caseWidth, cell.caseHeight)
		const row = Math.floor(index / albumGrid.columns)
		return Qt.rect(albumGrid.rowShiftOf(row) + index % albumGrid.columns * albumGrid.cellWidth,
			albumGrid.rowTopOf(row) - albumGrid.scrollValue, albumGrid.cellWidth, albumGrid.cellHeight)
	}
	// The grid glides to the nearest whole row that shows the album's row whole.
	function revealIndex(index) {
		const row = Math.floor(index / albumGrid.columns)
		const pitch = Math.max(1, albumGrid.cellHeight)
		const base = rowGlide.running ? albumGrid.rowGlideTarget : albumGrid.scrollValue
		let target = base
		if (base > row * pitch)
			target = row * pitch
		else if (base < albumGrid.rowTopOf(row + 1) - albumGrid.height)
			target = Math.ceil((albumGrid.rowTopOf(row + 1) - albumGrid.height) / pitch) * pitch
		target = Math.max(0, Math.min(albumGrid.scrollMaximum, target))
		if (target !== base)
			albumGrid.glideToRow(target)
	}
	function handleKey(event) {
		if (!albumGrid.hoverAllowed || albums.count === 0)
			return
		const shown = albums.rowOf(albumGrid.focusKey)
		if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
			event.accepted = true
			if (shown >= 0)
				albumGrid.albumClicked(shown)
			return
		}
		const index = shown >= 0 ? shown : albumGrid.firstSeenIndex()
		const target = albumGrid.keyTarget(event.key, index)
		if (target === undefined)
			return
		event.accepted = true
		if (target === index && KeyboardFocus.isArrow(event)) {
			KeyboardFocus.toward(grid, event, albumGrid.focusedCaseRect(index))
			return
		}
		KeyboardFocus.byKeys = true
		albumGrid.focusKey = albums.album(target).key
		albumGrid.keyHover = true
		albumGrid.setHover(albumGrid.focusKey)
		albumGrid.revealIndex(target)
	}
	Timer {
		id: placesExpiry
		interval: albumGrid.reflowMs
		onTriggered: albumGrid.placesBefore = ({})
	}

	Rectangle {
		width: albumGrid.viewWidth
		height: albumGrid.height
		color: Theme.panel
	}
	// AlbumGrid.update_edge_fades: halftone at the view's top and bottom edges while the albums scroll that way,
	// painted under the cases (background_only). It is a quarter of the view below the inset, at most edgeFadeMax;
	// the top one stays whole over the inset (solid_height), then fades. The main window's base is the panel colour
	// (paint_background: has_dark_base, darker(PANEL_SHADE)).
	readonly property int edgeFadeMax: 24
	readonly property int edgeFadeShare: 4
	readonly property int edgeFadeHeight: Math.max(0, Math.min(albumGrid.edgeFadeMax,
		Math.floor((Math.round(albumGrid.height) - Math.round(albumGrid.topInset)) / albumGrid.edgeFadeShare)))
	EdgeFade {
		objectName: "topEdgeFade"
		width: albumGrid.viewWidth
		height: Math.round(albumGrid.topInset) + albumGrid.edgeFadeHeight
		solidHeight: Math.round(albumGrid.topInset)
		atBottom: false
		shown: albumGrid.edgeFadeHeight > 0 && albumGrid.scrollValue > 0
		color: Theme.panel
	}
	EdgeFade {
		objectName: "bottomEdgeFade"
		y: Math.round(albumGrid.height) - albumGrid.edgeFadeHeight
		width: albumGrid.viewWidth
		height: albumGrid.edgeFadeHeight
		atBottom: true
		shown: albumGrid.edgeFadeHeight > 0 && albumGrid.scrollValue < albumGrid.scrollMaximum
		color: Theme.panel
	}

	// The grid area clips the cases, not the view, so a case moving to a new column during a reflow can start outside
	// the view's new bounds.
	Item {
		width: albumGrid.viewWidth
		height: albumGrid.height
		clip: true

	GridView {
		id: grid
		// Centred: the columns start half the spare width in. The view runs on to the panel's right edge rather than
		// stopping at the last column, because a width of exactly columns * cellWidth can come out a rounding error
		// short (1.9999999999999998 cells at 955 wide), and GridView would then lay out one column fewer.
		x: (albumGrid.viewWidth - albumGrid.columns * albumGrid.cellWidth) / 2
		y: 0
		width: albumGrid.viewWidth - x
		height: albumGrid.height
		model: albums
		cellWidth: albumGrid.cellWidth
		cellHeight: albumGrid.cellHeight
		topMargin: albumGrid.topInset
		bottomMargin: albumGrid.bottomRoom
		// Cases a little outside the view are made ahead (the grid tests' setting), so covers load before they show.
		cacheBuffer: 1500
		boundsBehavior: Flickable.StopAtBounds
		// A focus stop while the albums show (and while it holds the focus: Qt refuses to drop the stop then).
		activeFocusOnTab: (albumGrid.hoverAllowed && albums.count > 0) || grid.activeFocus
		keyNavigationEnabled: false
		Keys.onPressed: (event) => {
			KeyboardFocus.handleTab(grid, event)
			if (!event.accepted)
				albumGrid.handleKey(event)
		}

		delegate: Item {
			id: cell
			required property int index
			required property string key
			required property string trayColor
			required property string artworkUrl
			width: grid.cellWidth
			height: grid.cellHeight

			readonly property real caseWidth: albumGrid.caseWidth
			readonly property real caseHeight: albumGrid.caseHeight
			// The last row, when short, is moved right by half the columns it lacks, so it is centred too.
			readonly property int rowFirst: cell.index - cell.index % albumGrid.columns
			readonly property int rowCount: Math.min(albumGrid.columns, albums.count - cell.rowFirst)
			readonly property real rowShift: (albumGrid.columns - cell.rowCount) * grid.cellWidth / 2
			readonly property real caseX: cell.rowShift + (cell.width - cell.caseWidth) / 2
			readonly property real caseY: (cell.height - cell.caseHeight) / 2
			readonly property bool onScreen: cell.y + cell.height > grid.contentY && cell.y < grid.contentY + grid.height
			property var albumCase: null
			// The press on the cell, and whether it became a drag (the custom order).
			property point pressWindowPoint: Qt.point(0, 0)
			property bool dragged: false
			// A new address for the cell's album (a handwritten sleeve restyled) goes to its case, unless the case is
			// away (it then takes its own, CaseStage).
			onArtworkUrlChanged: if (cell.albumCase !== null && !albumGrid.stage.isAway(cell.key))
				cell.albumCase.artworkUrl = cell.artworkUrl

			// The hover (AlbumGrid.lifts and tilts): how far the case is lifted (0 to 1) and turned (degrees). The
			// hovered case is drawn over the others, and a settling one over the resting ones.
			property real lift: 0
			property real tilt: 0
			readonly property bool hoverMoved: cell.lift !== 0 || cell.tilt !== 0
			z: albumGrid.hoverKey === cell.key ? 2 : cell.hoverMoved ? 1 : 0
			function animateLift(target) {
				liftAnimation.stop()
				liftAnimation.from = cell.lift
				liftAnimation.to = target
				liftAnimation.start()
			}
			function animateTilt(target) {
				tiltAnimation.stop()
				tiltAnimation.from = cell.tilt
				tiltAnimation.to = target
				tiltAnimation.start()
			}
			function settleNow() {
				liftAnimation.stop()
				tiltAnimation.stop()
				cell.lift = 0
				cell.tilt = 0
			}
			function scaleTilt(ratio) {
				const turning = tiltAnimation.running
				const target = tiltAnimation.to * ratio
				tiltAnimation.stop()
				cell.tilt = cell.tilt * ratio
				if (turning)
					cell.animateTilt(target)
			}
			NumberAnimation { id: liftAnimation; target: cell; property: "lift"; duration: albumGrid.liftMs; easing.type: Easing.OutCubic }
			NumberAnimation { id: tiltAnimation; target: cell; property: "tilt"; duration: albumGrid.tiltMs; easing.type: Easing.InOutCubic }
			// compute_case_geometry, in the content's coordinates (the content's top at 0), where it does not change
			// as the albums scroll: the case grown and raised by the lift, kept inside the content with its turn,
			// depth and shadow. Resting cases go through it too, as Python's do.
			readonly property rect caseRect: {
				const viewLeft = (albumGrid.x, albumGrid.mapToItem(null, 0, 0).x)
				return factory.hoverCase(Qt.rect(grid.x + cell.x + cell.rowShift, cell.y - albumGrid.scrollTop,
					grid.cellWidth, grid.cellHeight), Qt.size(cell.caseWidth, cell.caseHeight), cell.lift,
					Theme.hoverGrowth, Theme.hoverLift, cell.tilt, viewLeft, albumGrid.viewWidth, 0,
					albumGrid.scrollMaximum + albumGrid.height)
			}
			// Where the case is in the cell.
			readonly property real shownCaseX: cell.caseRect.x - grid.x - cell.x
			readonly property real shownCaseY: cell.caseRect.y - (cell.y - albumGrid.scrollTop)

			// AlbumGrid.center_items and advance_reflow: when the grid lays out again with the same albums (the
			// window resized), a case near the view moves from where it was to its new place, in whole pixels. The
			// cell is at its new place at once; what it holds is shifted back by the offset, which runs out.
			readonly property real targetX: grid.x + cell.x + cell.caseX
			readonly property real targetY: cell.y + cell.caseY
			property real lastTargetX: NaN
			property real lastTargetY: NaN
			property int laidOutCount: albums.count
			property real offsetX: 0
			property real offsetY: 0
			// A new cell (all of them after the sort changes, as the model is made again) is placed by the view only
			// after it is made, so its place is worked out from its index, as the view lays cells out (left to right,
			// a row of columns at a time). Its case glides from where its album's case was before (placesBefore; the
			// user's choice: Python's apply_album_sort adds the albums again, in their places at once), never from
			// where the cell was made (the first cell's place, which stacked every case there).
			readonly property real laidOutX: grid.x + (cell.index % albumGrid.columns) * grid.cellWidth + cell.caseX
			readonly property real laidOutY: Math.floor(cell.index / albumGrid.columns) * grid.cellHeight + cell.caseY
			onTargetXChanged: cell.retarget()
			onTargetYChanged: cell.retarget()
			Component.onCompleted: {
				cell.lastTargetX = cell.laidOutX
				cell.lastTargetY = cell.laidOutY
				const before = albumGrid.placesBefore[cell.key]
				if (before !== undefined) {
					delete albumGrid.placesBefore[cell.key]
					if (albumGrid.nearView(before.y) || albumGrid.nearView(cell.laidOutY)) {
						cell.offsetX = before.x - cell.laidOutX
						cell.offsetY = before.y - cell.laidOutY
						if (cell.offsetX !== 0 || cell.offsetY !== 0)
							reflow.start()
					}
				}
				albumGrid.cells[cell.key] = cell
				// The focused album's cell made after the focus came to it (scrolled to, or the folder made again).
				if (albumGrid.hoverKey === cell.key) {
					cell.animateLift(1)
					cell.animateTilt(Theme.hoverRotation * albumGrid.randomTurn())
				}
				if (!albumGrid.stage.isAway(cell.key))
					cell.adoptCase(albumGrid.stage.gridCase({key: cell.key, trayColor: cell.trayColor, artworkUrl: cell.artworkUrl}))
			}
			function retarget() {
				if (isNaN(cell.lastTargetX))
					return
				const sameAlbums = cell.laidOutCount === albums.count
				cell.laidOutCount = albums.count
				// A dropped album's case is shown where it was let go.
				const dropped = albumGrid.dropPlaces[cell.key]
				if (dropped !== undefined)
					delete albumGrid.dropPlaces[cell.key]
				const shownX = dropped !== undefined ? dropped.x : cell.lastTargetX + cell.offsetX
				const shownY = dropped !== undefined ? dropped.y : cell.lastTargetY + cell.offsetY
				cell.lastTargetX = cell.targetX
				cell.lastTargetY = cell.targetY
				// Only cases within a view's height of the view move (the rest would only cost frames).
				const viewTop = grid.contentY - grid.height
				const viewBottom = grid.contentY + 2 * grid.height
				const near = (y) => y + cell.caseHeight > viewTop && y < viewBottom
				reflow.stop()
				if (!sameAlbums || !(near(shownY) || near(cell.targetY))) {
					cell.offsetX = 0
					cell.offsetY = 0
					return
				}
				cell.offsetX = shownX - cell.targetX
				cell.offsetY = shownY - cell.targetY
				if (cell.offsetX !== 0 || cell.offsetY !== 0)
					reflow.start()
			}
			ParallelAnimation {
				id: reflow
				NumberAnimation { target: cell; property: "offsetX"; to: 0; duration: albumGrid.reflowMs; easing.type: Easing.OutCubic }
				NumberAnimation { target: cell; property: "offsetY"; to: 0; duration: albumGrid.reflowMs; easing.type: Easing.OutCubic }
			}

			// Where the case's top left is in the window, followed while the grid scrolls; flights home land at the
			// cell's own place.
			function windowX() { return grid.mapToItem(null, 0, 0).x + cell.x - grid.contentX + cell.caseX }
			function windowY() { return grid.mapToItem(null, 0, 0).y + cell.y - grid.contentY + cell.caseY }
			function caseWindowRect() { return Qt.rect(cell.windowX(), cell.windowY(), cell.caseWidth, cell.caseHeight) }

			function adoptCase(albumCase) {
				albumCase.parent = shifted
				albumCase.x = Qt.binding(() => cell.shownCaseX)
				albumCase.y = Qt.binding(() => cell.shownCaseY)
				albumCase.width = Qt.binding(() => cell.caseRect.width)
				albumCase.height = Qt.binding(() => cell.caseRect.height)
				albumCase.angle = Qt.binding(() => cell.tilt)
				albumCase.opacity = 1
				// The case leans as at its cell's place even while a reflow carries it there: following it would rebuild
				// every moving case's shapes each frame (about 1.5 ms a case), which made frames late.
				albumCase.windowX = Qt.binding(() => { grid.contentX; grid.x; cell.x; albumGrid.x
					return cell.windowX() + cell.shownCaseX - cell.caseX })
				albumCase.windowY = Qt.binding(() => { grid.contentY; cell.y; albumGrid.y
					return cell.windowY() + cell.shownCaseY - cell.caseY })
				cell.albumCase = albumCase
			}
			function releaseCase() {
				const albumCase = cell.albumCase
				cell.albumCase = null
				return albumCase
			}

			Component.onDestruction: {
				if (albumGrid.dragKey === cell.key)
					albumGrid.endDrag()
				if (albumGrid.cells[cell.key] === cell)
					delete albumGrid.cells[cell.key]
				if (cell.albumCase !== null)
					albumGrid.stage.parkCase(cell.albumCase)
			}

			// A case is drawn only while the case itself reaches into the view, so a row scrolled out above it casts
			// no shadow into the view (user's request: Python draws every item whose cell overlaps the viewport, and
			// its rows rest with the row above still overlapping the top inset, its shadows showing there). While a
			// reflow carries the case, the place it is shown at counts too.
			readonly property bool shownOnScreen: {
				const caseInView = (top) => top + cell.caseHeight > grid.contentY && top < grid.contentY + grid.height
				return caseInView(cell.y + cell.caseY) || caseInView(cell.y + Math.round(cell.offsetY) + cell.caseY)
			}
			Item {
				id: shifted
				visible: cell.shownOnScreen
				x: Math.round(cell.offsetX)
				y: Math.round(cell.offsetY)
				width: cell.width
				height: cell.height

				// case_shell.paint_case_base, where the case was picked up.
				Shape {
					id: footprint
					visible: cell.albumCase === null
					readonly property real scale: cell.caseWidth / albumGrid.caseUnits
					readonly property real inset: albumGrid.caseEdgeInset * scale
					x: cell.caseX + inset
					y: cell.caseY + inset
					preferredRendererType: Shape.CurveRenderer
					ShapePath {
						strokeWidth: -1
						strokeColor: "transparent"
						fillColor: albumGrid.caseColors.footprint
						PathRectangle {
							width: cell.caseWidth - 2 * footprint.inset
							height: cell.caseHeight - 2 * footprint.inset
							radius: albumGrid.caseRadius * footprint.scale
						}
					}
				}

				MouseArea {
					id: press
					x: cell.rowShift
					width: cell.width
					height: cell.height
					// In the custom order the press keeps the pointer (the view does not take it to scroll), so the
					// case can be dragged.
					preventStealing: albumGrid.customOrder
					onPressed: (mouse) => {
						cell.dragged = false
						cell.pressWindowPoint = press.mapToItem(null, mouse.x, mouse.y)
					}
					onPositionChanged: (mouse) => {
						const point = press.mapToItem(null, mouse.x, mouse.y)
						if (cell.dragged) {
							albumGrid.moveDrag(point)
						} else if (albumGrid.customOrder && cell.albumCase !== null && albumGrid.dragKey === ""
								&& Math.hypot(point.x - cell.pressWindowPoint.x, point.y - cell.pressWindowPoint.y)
									>= Qt.styleHints.startDragDistance) {
							cell.dragged = true
							albumGrid.startDrag(cell, point)
						}
					}
					onReleased: (mouse) => {
						if (cell.dragged)
							albumGrid.drop(press.mapToItem(null, mouse.x, mouse.y))
					}
					onCanceled: if (cell.dragged) albumGrid.endDrag()
					onClicked: (mouse) => {
						// A drag is no click, nor the lift of a long press, which asked for the menu, nor of a swipe.
						if (cell.dragged || TouchPress.held || TouchPress.swipeEnded(press.mapToItem(null, mouse.x, mouse.y)))
							return
						albumGrid.focusKey = cell.key
						KeyboardFocus.press(grid)
						albumGrid.albumClicked(cell.index)
					}
				}
			}
		}
	}
	}
	// The albums take the wheel (and no sideways scroll): over the view, under nothing that clicks.
	Item {
		width: albumGrid.viewWidth
		height: albumGrid.height
		// mouseMoveEvent and leaveEvent: the pointer over the view picks the hovered album.
		HoverHandler {
			id: hoverTracker
			// A finger swiping over the albums is no hover (the user's report).
			acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad | PointerDevice.Stylus
			// Qt hands a finger's moves on as the core pointer's, which this takes as a mouse (logged on the phone):
			// those are left out by where the finger is (TouchPress.fromFinger), and lift nothing.
			onPointChanged: {
				if (!hoverTracker.hovered)
					return
				if (TouchPress.fromFinger(hoverTracker.point.scenePosition))
					albumGrid.pointerLeft()
				else
					albumGrid.pointerMoved(hoverTracker.point.position)
			}
			onHoveredChanged: if (!hoverTracker.hovered) albumGrid.pointerLeft()
		}
		WheelHandler {
			acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
			onWheel: (event) => albumGrid.wheel(event.angleDelta.y, event.pixelDelta.y, wheelLog.enabled ? {
				angle: [event.angleDelta.x, event.angleDelta.y], pixel: [event.pixelDelta.x, event.pixelDelta.y],
				phase: event.phase, inverted: event.inverted, device: String(event.device?.name ?? ""),
				deviceType: event.device?.type ?? -1} : null)
		}
		// Android: two fingers pinch the albums' size (TouchGestures' on_pinch, PlayerWindow.pinch_albums); the
		// scroll stops while they do. The holder scales the size the pinch began at by the factor.
		PinchHandler {
			id: albumPinch
			enabled: Qt.platform.os === "android"
			target: null
			acceptedDevices: PointerDevice.TouchScreen
			onActiveChanged: {
				if (albumPinch.active) {
					grid.cancelFlick()
					albumGrid.pinchStarted()
				} else {
					albumGrid.pinchFinished()
				}
			}
			onActiveScaleChanged: if (albumPinch.active) albumGrid.pinchScaled(albumPinch.activeScale)
		}
	}
	MenuPress {
		onRequested: (windowPoint) => {
			const point = grid.mapFromItem(null, windowPoint.x, windowPoint.y)
			const row = grid.indexAt(point.x + grid.contentX, point.y + grid.contentY)
			albumGrid.menuRequested(windowPoint, row >= 0 && !albumGrid.stage.isAway(albums.album(row).key) ? row : -1)
		}
	}
}
