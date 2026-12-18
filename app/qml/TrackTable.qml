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
	onMaximumChanged: table.topRow = Math.min(table.topRow, table.maximum)
	onAlbumChanged: table.topRow = 0
	function rowHeight(row) { return row === 0 ? table.section + table.firstRowExtra : table.section }
	function rowTop(row) { return row === 0 ? 0 : table.firstRowExtra + row * table.section }
	function scrollTo(row) { table.topRow = Math.max(0, Math.min(table.maximum, row)) }

	readonly property bool barShown: table.overflow && table.maximum > 0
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
			shown: table.topRow > 0
			color: table.paperColors.paper
		}
		EdgeFade {
			readonly property int fadeHeight: Math.min(24, Math.floor((viewport.height + table.firstRowExtra) / 4))
			y: viewport.height - fadeHeight
			width: viewport.width
			height: fadeHeight
			atBottom: true
			shown: table.topRow < table.maximum
			color: table.paperColors.paper
		}

		Item {
			id: rows
			y: -table.rowTop(table.topRow)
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
					onClicked: table.selectedRow = trackIndex
					onDoubleClicked: table.trackChosen(trackIndex)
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
