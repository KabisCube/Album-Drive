import QtQuick

// The window: the file browser and now playing on the left, the album grid (with an open album over it) on the right,
// the transport bar along the bottom, and the case stage over everything, which every travelling case moves through.
Window {
	id: window
	width: 1280
	height: 800
	visible: true
	title: playback.trackTitle !== "" ? "Album Drive — " + playback.trackTitle : "Album Drive"
	color: Theme.background

	// Layout, measured from the Python app at 1280 x 800 (reference-app/shots/1-grid.png and 4-closed.png).
	readonly property real margin: 16
	readonly property real leftColumnWidth: 260
	readonly property real gridLeft: 293
	readonly property real headerHeight: 44
	// The transport's rect, from reference-app/dump_controls.py: (8, 727, 1256, 67) in a 1280 x 800 window.
	readonly property real transportLeft: 8
	readonly property real transportRightMargin: 16
	readonly property real transportHeight: 67
	readonly property real transportBottomMargin: 6
	// The panels end where the pictures show them, at 719: this far above the transport's rect.
	readonly property real panelGap: 8
	readonly property real treeLeft: 62
	// The Python app's album page (library_pages), which an open album is laid out in: at 1280 x 800 it is
	// (301, 48, 963, 673), so it starts this far right of and below the grid's corner, reaches the window's margin on
	// the right and ends this far above the transport's rect (reference-app/layout-python.jsonl).
	readonly property real albumPageLeftShift: 8
	readonly property real albumPageTopShift: 4
	readonly property real albumPageBottomGap: 6
	readonly property real nowPlayingHeight: 285

	// The colours and light every case shares; the light is worked out over the whole window.
	property var caseColors: window.casePalette()
	function casePalette() {
		factory.setView(window.width, window.height)
		// Cases keep their colours through a theme fade and change once it ends (PlayerWindow.freeze_case_theme).
		return factory.palette(themeColors.settledBackground)
	}
	Connections {
		target: themeColors
		function onSettledBackgroundChanged() { window.caseColors = window.casePalette() }
	}
	onWidthChanged: window.caseColors = window.casePalette()
	onHeightChanged: window.caseColors = window.casePalette()

	readonly property bool somethingPlaying: playback.album.key !== undefined
	property string playingKey: ""

	Component.onCompleted: {
		albums.scan(folders.rootPath)
		if (driveFolder !== "")
			driveComponent.createObject(window, {window: window, folder: driveFolder})
	}
	Component {
		id: driveComponent
		Drive {}
	}
	// For Drive.qml.
	property alias albumGridItem: albumGrid
	property alias albumViewItem: albumView
	property alias folderTreeItem: folderTree
	property alias casesStage: stage

	// The background as an item rather than the window's colour, so pictures of the window (Drive.qml) include it.
	Rectangle {
		anchors.fill: parent
		color: Theme.background
	}

	Text {
		x: window.treeLeft
		y: 0
		height: window.headerHeight
		verticalAlignment: Text.AlignVCenter
		text: "Album Drive"
		color: Theme.highlight
		font.family: Theme.fontFamily
		font.pixelSize: Theme.logoFontSize
	}

	FolderTree {
		id: folderTree
		x: window.treeLeft
		y: window.headerHeight + window.margin
		width: window.gridLeft - window.treeLeft - window.margin
		height: (window.somethingPlaying ? nowPlaying.y - window.margin : transport.y - window.panelGap) - y
		onFolderChosen: (path) => {
			window.closeAlbum()
			albums.scan(path)
		}
	}

	NowPlaying {
		id: nowPlaying
		visible: window.somethingPlaying
		x: window.margin
		width: window.gridLeft - 2 * window.margin
		y: transport.y - window.panelGap - height
		height: window.nowPlayingHeight
		onCaseClicked: window.openAlbum(playback.album)
	}

	Text {
		x: window.gridLeft + window.margin
		y: 0
		height: window.headerHeight
		verticalAlignment: Text.AlignVCenter
		text: albums.scanning ? "Reading albums…" : albums.count + (albums.count === 1 ? " album" : " albums")
		color: Theme.text
		font.family: Theme.fontFamily
		font.pixelSize: Theme.mainFontSize
	}

	AlbumGrid {
		id: albumGrid
		x: window.gridLeft
		y: window.headerHeight
		width: window.width - window.gridLeft - 2 * window.margin
		height: transport.y - window.panelGap - y
		stage: stage
		caseColors: window.caseColors
		// PlayerWindow.open_album: an album whose case is in now playing is opened from there, not from its empty cell.
		onAlbumClicked: (row) => {
			const album = albums.album(row)
			if (album.key !== window.playingKey || !stage.isAway(album.key))
				window.openAlbum(album)
		}
	}

	AlbumView {
		id: albumView
		anchors.fill: albumGrid
		pageRect: Qt.rect(albumGrid.x + window.albumPageLeftShift, albumGrid.y + window.albumPageTopShift,
			window.width - window.margin - (albumGrid.x + window.albumPageLeftShift),
			transport.y - window.albumPageBottomGap - (albumGrid.y + window.albumPageTopShift))
		stageItem: stage
		onCloseRequested: window.closeAlbum()
		onTrackChosen: (index) => playback.playAlbum(albumView.album, index)
	}

	TransportBar {
		id: transport
		x: window.transportLeft
		width: window.width - window.transportLeft - window.transportRightMargin
		windowX: x
		viewWidth: window.width
		height: window.transportHeight
		y: window.height - window.transportBottomMargin - height
		// PlayerWindow.set_controls: play and previous need a queue (the playing album's tracks).
		queued: (playback.album.tracks?.length ?? 0) > 0
		// Read again when the track, the playing album or the albums shown change.
		nextEnabled: {
			playback.trackIndex; window.playingKey; albums.count
			return playback.trackIndex + 1 < playback.album.tracks?.length || window.nextAlbum() !== null
		}
	}

	CaseStage {
		id: stage
		anchors.fill: parent
		caseColors: window.caseColors
		gridCell: (key) => albumGrid.cellOf(key)
		folderTarget: (key, aspect) => folderTree.folderNameRect(key, aspect)
	}

	// Opening an album: its case flies from wherever it is (its cell, now playing, or out of its folder name).
	function openAlbum(album) {
		if (album === undefined || album.key === undefined)
			return
		if (albumView.album !== null) {
			if (albumView.album.key === album.key)
				return
			window.closeAlbum()
		}
		const albumCase = stage.takeCase(album)
		if (albumCase === null)
			return
		albumView.album = album
		stage.sendTo(albumCase, albumView)
		albumView.startOpening(albumCase)
	}

	// Closing: the playing album's case goes to now playing, any other one home to the grid.
	function closeAlbum() {
		const album = albumView.album
		if (album === null)
			return
		albumView.album = null
		const albumCase = stage.takeCase(album)
		if (albumCase === null) {
			albumView.dropPaper()
			return
		}
		albumView.startClosing(albumCase)
		if (album.key === window.playingKey)
			stage.sendTo(albumCase, nowPlaying)
		else
			stage.sendHome(albumCase)
	}

	// A new album playing: the previous one's case leaves now playing for home, and the new one's comes in,
	// unless it is open (it goes to now playing when it is closed).
	Connections {
		target: playback
		function onAlbumChanged() {
			const previous = window.playingKey
			window.playingKey = playback.album.key !== undefined ? playback.album.key : ""
			themeColors.follow(window.playingKey)
			const openKey = albumView.album !== null ? albumView.album.key : ""
			if (previous !== "" && previous !== openKey && stage.isAway(previous))
				stage.sendHome(stage.takeCase({key: previous}))
			if (window.playingKey !== "" && window.playingKey !== openKey) {
				const albumCase = stage.takeCase(playback.album)
				if (albumCase !== null)
					stage.sendTo(albumCase, nowPlaying)
			}
		}

		// PlayerWindow.next_track and media_status_changed: past the last track the next album in the grid plays,
		// opened too if the finished one was open (someone following along). With none, Next does nothing, and an
		// album that played out ends playback (finish_playback), which also closes the open album.
		function onAlbumEnded(playedOut) {
			const finishedKey = window.playingKey
			const album = window.nextAlbum()
			if (album !== null) {
				if (albumView.album !== null && albumView.album.key === finishedKey)
					window.openAlbum(album)
				playback.playAlbum(album, 0)
			} else if (playedOut) {
				playback.finish()
				window.closeAlbum()
			}
		}
	}

	// PlayerWindow.next_album: the first album with tracks after the playing one in the grid's order, or null when
	// there is none or the playing album is not in the folder shown.
	function nextAlbum() {
		const playingRow = albums.rowOf(window.playingKey)
		if (playingRow < 0)
			return null
		for (let row = playingRow + 1; row < albums.count; ++row) {
			const album = albums.album(row)
			if (album.tracks.length > 0)
				return album
		}
		return null
	}
}
