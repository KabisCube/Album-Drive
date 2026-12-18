import QtQuick
import QtQuick.Shapes

// The albums of the folder being browsed, as cases in a grid. A cell holds its album's case unless the case is away
// (open, in now playing or flying); then the cell shows the faint footprint the case left (case_shell.paint_case_base).
Item {
	id: albumGrid
	required property CaseStage stage
	required property var caseColors
	signal albumClicked(int row)
	// A right-click menu asked for on the grid, over an album (its row) whose case is in its cell, or -1
	// (show_album_metadata_menu: itemAt, and not away_at).
	signal menuRequested(point windowPoint, int row)
	// PlayerWindow.reveal_album_in_grid: the album scrolled to the middle of the grid; false when it isn't shown.
	function revealAlbum(key) {
		const row = albums.rowOf(key)
		if (row < 0)
			return false
		grid.positionViewAtIndex(row, GridView.Center)
		return true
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
	onScrollValueChanged: rowSettle.restart()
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
			if (target !== albumGrid.scrollValue)
				albumGrid.glideToRow(target)
		}
	}
	WheelClicks { id: rowClicks }
	// AlbumGrid.wheelEvent: a wheel click, or PIXEL_ROW_STEP of touchpad, moves a row from the nearest row.
	function wheel(angleDelta, pixelDelta) {
		let steps = 0
		if (pixelDelta !== 0) {
			albumGrid.pixelRemainder += pixelDelta
			steps = Math.trunc(albumGrid.pixelRemainder / albumGrid.pixelRowStep)
			albumGrid.pixelRemainder -= steps * albumGrid.pixelRowStep
		} else if (angleDelta !== 0) {
			steps = rowClicks.add(angleDelta)
		}
		if (steps === 0)
			return
		const base = albumGrid.nearestRowSnap(rowGlide.running ? albumGrid.rowGlideTarget : albumGrid.scrollValue)
		albumGrid.glideToRow(albumGrid.nearestRowSnap(Math.max(0, Math.min(albumGrid.scrollMaximum,
			base - steps * Math.max(1, albumGrid.cellHeight)))))
	}

	// The cell showing an album, or null; cells register themselves as they are made and dropped.
	property var cells: ({})
	function cellOf(key) {
		const cell = albumGrid.cells[key]
		return cell === undefined ? null : cell
	}

	Rectangle {
		width: albumGrid.viewWidth
		height: albumGrid.height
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
			onTargetXChanged: cell.retarget()
			onTargetYChanged: cell.retarget()
			Component.onCompleted: {
				cell.lastTargetX = cell.targetX
				cell.lastTargetY = cell.targetY
				albumGrid.cells[cell.key] = cell
				if (!albumGrid.stage.isAway(cell.key))
					cell.adoptCase(albumGrid.stage.gridCase({key: cell.key, trayColor: cell.trayColor, artworkUrl: cell.artworkUrl}))
			}
			function retarget() {
				if (isNaN(cell.lastTargetX))
					return
				const sameAlbums = cell.laidOutCount === albums.count
				cell.laidOutCount = albums.count
				const shownX = cell.lastTargetX + cell.offsetX
				const shownY = cell.lastTargetY + cell.offsetY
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
				albumCase.x = Qt.binding(() => cell.caseX)
				albumCase.y = Qt.binding(() => cell.caseY)
				albumCase.width = Qt.binding(() => cell.caseWidth)
				albumCase.height = Qt.binding(() => cell.caseHeight)
				albumCase.angle = 0
				albumCase.opacity = 1
				// The case leans as at its cell's place even while a reflow carries it there: following it would rebuild
				// every moving case's shapes each frame (about 1.5 ms a case), which made frames late.
				albumCase.windowX = Qt.binding(() => { grid.contentX; grid.x; cell.x; albumGrid.x; return cell.windowX() })
				albumCase.windowY = Qt.binding(() => { grid.contentY; cell.y; albumGrid.y; return cell.windowY() })
				cell.albumCase = albumCase
			}
			function releaseCase() {
				const albumCase = cell.albumCase
				cell.albumCase = null
				return albumCase
			}

			Component.onDestruction: {
				if (albumGrid.cells[cell.key] === cell)
					delete albumGrid.cells[cell.key]
				if (cell.albumCase !== null)
					albumGrid.stage.parkCase(cell.albumCase)
			}

			Item {
				id: shifted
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
					x: cell.rowShift
					width: cell.width
					height: cell.height
					onClicked: albumGrid.albumClicked(cell.index)
				}
			}
		}
	}
	}
	// The albums take the wheel (and no sideways scroll): over the view, under nothing that clicks.
	Item {
		width: albumGrid.viewWidth
		height: albumGrid.height
		WheelHandler {
			acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
			onWheel: (event) => albumGrid.wheel(event.angleDelta.y, event.pixelDelta.y)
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
