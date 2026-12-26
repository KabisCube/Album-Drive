import QtQuick
import QtQuick.Shapes

// The booklet's track list (open_case.TrackTable with TrackNumberDelegate and TrackTitleDelegate): the tracks'
// numbers and titles on the paper, no row backgrounds. The selected track has a ring around its number; the playing
// one (while it plays) shows a play triangle in place of its number. A click selects a track, a double click plays
// it. It scrolls a whole row at a time (ScrollPerItem), with its scroll bar (live_scrollbars) when the tracks do not
// all fit at rest, and halftone fades at the edges it can scroll towards (scroll_shadows).
Item {
	id: table
	required property var album
	// The booklet's insides (OpenAlbumLayout.booklet): the walls, the rows' metrics and the scroll bar's margins.
	required property var inside
	// The tracks do not all fit at rest: the scroll bar shows while there is anything to scroll (ScrollBarAsNeeded).
	required property bool overflow
	required property var paperColors
	// The table's left edge in the window, for the lean of the scroll bar's knob.
	required property real windowX
	signal trackChosen(int index)
	// The open album's search (its right-click menu, user's design): only the tracks whose title holds this text show,
	// each still known by its place in the album.
	property string filter: ""

	readonly property var tracks: table.album ? table.album.tracks : []
	readonly property var shownTracks: {
		const shown = []
		for (let index = 0; index < table.tracks.length; ++index) {
			if (folderSearch.textMatches(table.tracks[index].title, table.filter))
				shown.push({track: table.tracks[index], index: index})
		}
		return shown
	}
	readonly property int rowCount: table.shownTracks.length
	// The track (its place in the album) shown at a point in the window, or -1.
	function trackAt(windowPoint) {
		const point = rows.mapFromItem(null, windowPoint.x, windowPoint.y)
		if (point.x < 0 || point.x >= rows.width || !viewport.contains(viewport.mapFromItem(null, windowPoint.x, windowPoint.y)))
			return -1
		const row = Math.floor((point.y - table.firstRowExtra) / table.section)
		return row >= 0 && row < table.rowCount ? table.shownTracks[row].index : -1
	}
	readonly property int section: table.inside.section
	readonly property int firstRowExtra: table.inside.firstRowExtra
	readonly property int lineGap: table.inside.lineGap
	readonly property color textColor: table.paperColors.text

	// Scrolling, in rows (QTableView.updateGeometries with ScrollPerItem): as many rows as fit counting up from the
	// last one are the page, and the rest is the range.
	readonly property real viewportHeight: table.height
	readonly property int pageStep: {
		let rows = 0
		let filled = 0
		for (let row = table.rowCount - 1; row >= 0; --row) {
			filled += table.rowHeight(row)
			if (filled > table.viewportHeight)
				break
			++rows
		}
		return rows
	}
	readonly property int maximum: Math.max(0, table.rowCount - table.pageStep)
	property int topRow: 0
	onMaximumChanged: table.scrollTo(table.topRow)
	onAlbumChanged: table.scrollTo(0)
	function rowHeight(row) { return row === 0 ? table.section + table.firstRowExtra : table.section }
	function rowTop(row) { return row === 0 ? 0 : table.firstRowExtra + row * table.section }
	function scrollTo(row) {
		table.topRow = Math.max(0, Math.min(table.maximum, row))
		if (table.touchScrolls)
			flick.contentY = Math.min(table.rowTop(table.topRow), table.pixelMaximum)
	}

	// On Android a finger scrolls the list by the pixel and flings it, without overshoot (touch_input.TouchGestures
	// with its QScroller, and ScrollPerPixel); the top row is then the one at the list's top edge.
	readonly property bool touchScrolls: Qt.platform.os === "android"
	readonly property real contentHeight: table.rowCount > 0 ? table.firstRowExtra + table.rowCount * table.section : 0
	readonly property real pixelMaximum: Math.max(0, table.contentHeight - table.viewportHeight)
	onPixelMaximumChanged: if (table.touchScrolls && flick.contentY > table.pixelMaximum)
		flick.contentY = table.pixelMaximum
	function rowAtPixel(pixel) {
		const firstRowBottom = table.rowHeight(0)
		return pixel < firstRowBottom ? 0 : Math.floor((pixel - table.firstRowExtra) / table.section)
	}

	// Android has no scroll bars on its lists (ScrollShadowInstaller: ScrollBarAlwaysOff).
	readonly property bool barShown: !table.touchScrolls && table.overflow && table.maximum > 0
	readonly property int barWidth: table.inside.scrollBarWidth
	readonly property int leftWall: table.inside.leftWall
	readonly property int rightWall: table.inside.rightWall

	// The selected track: the playing one when this album plays (populate_album_tracks and play_album), else none
	// until one is clicked.
	property int selectedRow: -1
	readonly property bool albumPlaying: table.album !== null && playback.album.key === table.album.key
	function selectPlaying() {
		if (table.albumPlaying && playback.trackIndex >= 0)
			table.selectedRow = playback.trackIndex
	}
	Component.onCompleted: table.selectPlaying()
	Connections {
		target: playback
		function onTrackChanged() { table.selectPlaying() }
		function onAlbumChanged() { table.selectPlaying() }
	}
	// update_track_markers: the play triangle shows only while the album plays.
	readonly property int playingRow: table.albumPlaying && playback.playing ? playback.trackIndex : -1

	// Keys (the user's addition, 2026-12-19: Python's event filter swallows them in its track list). Tab gives the list
	// the focus; while it came by key (KeyboardFocus.shows) the current track's title is underlined. The current track
	// is the selected one, or the top row while none shown is. Up and Down select the track above or below, Home and
	// End the first and last, Page Up and Page Down a page's worth; the list scrolls a whole row at a time to keep it in
	// sight. Return and Enter play it, as a double click does. A click gives the list the focus without showing it.
	// Left and Right, Up on the first row and Down on the last go on to the next control that way
	// (KeyboardFocus.toward, the user's design).
	activeFocusOnTab: table.rowCount > 0 || table.activeFocus
	function shownRowOf(trackIndex) { return table.shownTracks.findIndex(shown => shown.index === trackIndex) }
	readonly property int currentRow: {
		const selected = table.shownRowOf(table.selectedRow)
		return selected >= 0 ? selected : table.rowCount > 0 ? table.topRow : -1
	}
	readonly property int focusTrack: KeyboardFocus.shows(table) && table.currentRow >= 0
		? table.shownTracks[table.currentRow].index : -1
	// The row a key moves the selection to, or undefined for a key the list has no use for.
	function keyTarget(key) {
		const last = table.rowCount - 1
		const step = Math.max(1, table.pageStep)
		switch (key) {
		case Qt.Key_Up: return Math.max(0, table.currentRow - 1)
		case Qt.Key_Down: return Math.min(last, table.currentRow + 1)
		case Qt.Key_PageUp: return Math.max(0, table.currentRow - step)
		case Qt.Key_PageDown: return Math.min(last, table.currentRow + step)
		case Qt.Key_Home: return 0
		case Qt.Key_End: return last
		}
		return undefined
	}
	// The current row, in the table's coordinates.
	function currentRowRect() {
		const row = Math.max(0, table.currentRow)
		return rows.mapToItem(table, 0, table.firstRowExtra + row * table.section, rows.width, table.section)
	}
	// ScrollPerItem: a row above the top one becomes the top; one below the last whole one becomes the last whole one.
	function revealRow(row) {
		if (row < table.topRow) {
			table.scrollTo(row)
			return
		}
		let top = row
		let filled = table.rowHeight(row)
		while (top > 0 && filled + table.rowHeight(top - 1) <= table.viewportHeight)
			filled += table.rowHeight(--top)
		if (top > table.topRow)
			table.scrollTo(top)
	}
	Keys.onPressed: (event) => {
		KeyboardFocus.handleTab(table, event)
		if (event.accepted || table.rowCount === 0)
			return
		if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
			event.accepted = true
			const track = table.shownTracks[table.currentRow].index
			table.selectedRow = track
			table.trackChosen(track)
			return
		}
		const target = table.keyTarget(event.key)
		if (target === undefined || (target === table.currentRow && KeyboardFocus.isArrow(event))) {
			KeyboardFocus.toward(table, event, table.currentRowRect())
			return
		}
		event.accepted = true
		KeyboardFocus.byKeys = true
		table.selectedRow = table.shownTracks[target].index
		table.revealRow(target)
	}

	Item {
		id: viewport
		x: table.leftWall
		width: Math.max(0, table.width - table.leftWall - table.rightWall - (table.barShown ? table.barWidth : 0))
		height: table.height
		clip: true

		// ScrollEdgeShadows: one fade at each edge the list can still scroll towards, behind the rows. The top one
		// starts above the viewport by the first row's extra room, as the Python app places it.
		EdgeFade {
			readonly property int fadeHeight: Math.min(24, Math.floor((viewport.height + table.firstRowExtra) / 4))
			y: -table.firstRowExtra
			width: viewport.width
			height: fadeHeight
			atBottom: false
			shown: table.touchScrolls ? flick.contentY > 0 : table.topRow > 0
			color: table.paperColors.paper
		}
		EdgeFade {
			readonly property int fadeHeight: Math.min(24, Math.floor((viewport.height + table.firstRowExtra) / 4))
			y: viewport.height - fadeHeight
			width: viewport.width
			height: fadeHeight
			atBottom: true
			shown: table.touchScrolls ? flick.contentY < table.pixelMaximum : table.topRow < table.maximum
			color: table.paperColors.paper
		}

		Flickable {
			id: flick
			width: viewport.width
			height: viewport.height
			contentWidth: width
			contentHeight: table.contentHeight
			interactive: table.touchScrolls && table.pixelMaximum > 0
			boundsBehavior: Flickable.StopAtBounds
			flickableDirection: Flickable.VerticalFlick
			onContentYChanged: if (table.touchScrolls)
				table.topRow = Math.min(table.maximum, table.rowAtPixel(flick.contentY))
			// Elsewhere the list scrolls a whole row at a time.
			Binding on contentY {
				when: !table.touchScrolls
				value: table.rowTop(table.topRow)
			}

			Item {
				id: rows
				width: viewport.width
				Repeater {
					model: table.shownTracks
					delegate: TrackRow {
						required property var modelData
						// The row's place in the list; trackIndex, the track's in the album.
						required property int index
						readonly property int trackIndex: modelData.index
						// first_row_content: the first row's extra room is above its content, so every row's content is a
						// section tall.
						y: table.firstRowExtra + index * table.section
						width: rows.width
						height: table.section
						number: String(modelData.track.number || trackIndex + 1)
						title: modelData.track.title
						numberWidth: table.inside.numberWidth
						lineGap: table.lineGap
						fontSize: table.inside.trackFontSize
						color: table.textColor
						selected: table.selectedRow === trackIndex
						playing: table.playingRow === trackIndex
						keyFocus: table.focusTrack === trackIndex
						matched: table.filter !== ""
						// A track plays on a double click, on Android on a tap (cellClicked if is_android).
						onClicked: {
							// Not the lift of a long press, which asked for the menu.
							if (TouchPress.held)
								return
							KeyboardFocus.press(table)
							table.selectedRow = trackIndex
							if (Qt.platform.os === "android")
								table.trackChosen(trackIndex)
						}
						onDoubleClicked: if (Qt.platform.os !== "android") table.trackChosen(trackIndex)
					}
				}
			}
		}

		// The mouse wheel scrolls three rows a notch (QApplication.wheelScrollLines), as Qt's scroll bar does.
		WheelSteps {
			enabled: table.maximum > 0
			value: table.topRow
			maximum: table.maximum
			pageStep: table.pageStep
			onScrollRequested: (value) => table.scrollTo(value)
		}
	}

	TrackScrollBar {
		visible: table.barShown
		x: viewport.x + viewport.width
		width: table.barWidth
		height: table.height
		windowX: table.windowX + x
		value: table.topRow
		maximum: table.maximum
		pageStep: table.pageStep
		grooveTop: table.inside.grooveTop
		grooveBottom: table.inside.grooveBottom
		grooveSide: table.inside.scrollBarSide
		surface: table.paperColors.paper
		accent: table.paperColors.accent
		railAccent: table.paperColors.backgroundAccent
		onMoved: (value) => table.scrollTo(value)
	}
}
