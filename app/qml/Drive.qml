import QtQuick

// Development check (album-drive --drive <folder>): takes the window through the case's routes, the same steps as
// the Python app's reference pictures, and saves a picture of each step: <folder>/<step>.png. Then quits.
Item {
	id: drive
	required property var window
	required property string folder
	// Steps wait this long for the scan and for flights to finish; mid-flight pictures are taken this far in.
	readonly property int settleMs: 4000
	readonly property int stepMs: 1500
	readonly property int midFlightMs: 200
	// A picture is taken on the next frame, so the step after one waits at least this long.
	readonly property int grabMs: 100
	property bool grabbing: false
	// Seeks land this far before a track's end, so the end comes soon after.
	readonly property int beforeEndMs: 500

	property int step: 0
	property var steps: driveRoute === "layout" ? drive.layoutSteps : driveRoute === "frames" ? drive.frameSteps
		: drive.caseSteps
	// Every frame through the start of opening and of closing (run with QSG_FIXED_ANIMATION_STEP=1, so animations
	// step one frame per frame however slow the pictures are), to see what changes from one frame to the next.
	readonly property int burstFrames: 16
	property string burstPrefix: ""
	property int burstFrame: 0
	FrameAnimation {
		running: drive.burstPrefix !== ""
		onTriggered: {
			drive.keepShot(drive.burstPrefix + "-" + String(drive.burstFrame).padStart(2, "0"))
			drive.burstFrame += 1
			if (drive.burstFrame >= drive.burstFrames)
				drive.burstPrefix = ""
		}
	}
	function burst(prefix, action) {
		drive.burstFrame = 0
		drive.burstPrefix = prefix
		action()
	}
	// Grabs kept in memory, saved once the burst is over: saving takes longer than a frame.
	property var kept: []
	function keepShot(name) {
		drive.window.contentItem.grabToImage(result => drive.kept.push([name, result]))
	}
	function saveKept() {
		for (const [name, result] of drive.kept)
			result.saveToFile(drive.folder + "/" + name + ".png")
		drive.kept = []
	}
	property var frameSteps: [
		[drive.settleMs, () => drive.burst("30-open", () => drive.window.openAlbum(albums.album(0)))],
		[drive.settleMs, () => drive.saveKept()],
		[drive.stepMs, () => drive.burst("31-close", () => drive.window.closeAlbum())],
		[drive.settleMs, () => drive.saveKept()],
		[drive.stepMs, () => Qt.quit()],
	]
	property var caseSteps: [
		[drive.settleMs, () => drive.shot("1-grid")],
		[0, () => drive.window.openAlbum(albums.album(0))],
		[drive.midFlightMs, () => drive.shot("2a-opening-mid")],
		[drive.stepMs, () => drive.shot("2-album")],
		[0, () => playback.playAlbum(drive.window.albumViewItem.album, 0)],
		[drive.stepMs, () => drive.shot("3-playing-open")],
		[0, () => drive.window.closeAlbum()],
		[drive.midFlightMs, () => drive.shot("4a-to-now-playing-mid")],
		[drive.stepMs, () => drive.shot("4-closed")],
		[drive.stepMs, () => albums.scan(drive.childFolder(1))],
		[drive.settleMs, () => drive.shot("5-other-folder")],
		[0, () => playback.playAlbum(albums.album(0), 0)],
		[drive.midFlightMs, () => drive.shot("6a-swap-mid")],
		[drive.stepMs, () => drive.shot("6-swapped")],
		// Not in the Python pictures: what follows an album's last track (PlayerWindow.next_track, finish_playback).
		[0, () => drive.playLastTrack()],
		[drive.stepMs, () => drive.seekNearEnd()],
		[drive.settleMs, () => drive.shotWithState("7-next-album")],
		[0, () => drive.window.openAlbum(playback.album)],
		[drive.stepMs, () => drive.playLastTrack()],
		[drive.stepMs, () => drive.seekNearEnd()],
		[drive.settleMs, () => drive.shotWithState("8-next-album-followed")],
		[0, () => drive.playLastTrack()],
		[drive.stepMs, () => drive.seekNearEnd()],
		[drive.settleMs, () => drive.shotWithState("9-finished")],
		// The fallbacks for a case going home whose cell is scrolled away: the album folder's name, and when that is
		// scrolled away too, the file browser's top or bottom edge (PlayerWindow.folder_name_target).
		[0, () => albums.scan(folders.rootPath)],
		[drive.settleMs, () => drive.playFolder("Blood Cultures - Happy Birthday")],
		[drive.stepMs, () => drive.window.albumGridItem.view.positionViewAtEnd()],
		[drive.stepMs, () => drive.playRowWithTarget(albums.count - 1)],
		[drive.midFlightMs, () => drive.shot("10a-to-folder-name-mid")],
		[drive.stepMs, () => drive.shot("10-to-folder-name")],
		[0, () => drive.expandTopFolders()],
		[drive.stepMs, () => drive.window.folderTreeItem.view.positionViewAtRow(drive.window.folderTreeItem.view.rows - 1, TableView.AlignBottom)],
		[drive.stepMs, () => drive.window.albumGridItem.view.positionViewAtBeginning()],
		[drive.stepMs, () => drive.playRowWithTarget(0)],
		[drive.midFlightMs, () => drive.shot("11a-to-edge-mid")],
		[drive.stepMs, () => drive.shot("11-to-edge")],
		// A real album with a large cover (3000 x 3000): opening, closing, playing, and both again.
		[0, () => drive.window.openAlbum(drive.albumInFolder("Blood Cultures - Happy Birthday"))],
		[drive.stepMs, () => drive.shot("12-large-cover-open")],
		[0, () => drive.window.closeAlbum()],
		[drive.stepMs, () => drive.shot("13-large-cover-closed")],
		[0, () => drive.playFolder("Blood Cultures - Happy Birthday")],
		[drive.settleMs, () => drive.shot("14-large-cover-playing")],
		[0, () => drive.window.openAlbum(playback.album)],
		[drive.stepMs, () => drive.shot("15-large-cover-open-again")],
		[0, () => drive.window.closeAlbum()],
		[drive.stepMs, () => drive.shot("16-large-cover-to-now-playing")],
		// Another album opened while one is open: the first one's booklet goes with its case while the new one's
		// comes out.
		[0, () => drive.window.openAlbum(albums.album(0))],
		[drive.stepMs, () => drive.window.openAlbum(albums.album(1))],
		[drive.midFlightMs, () => drive.shot("17a-swap-open-mid")],
		[drive.stepMs, () => drive.shot("17-swap-open")],
		[0, () => drive.window.closeAlbum()],
		[drive.stepMs, () => Qt.quit()],
	]

	// The music folder's n-th sub-folder in name order (the Python steps open "Mira Holt", the second one shown).
	function childFolder(n) {
		const model = folders.model
		const root = folders.rootIndex
		const names = []
		for (let row = 0; row < model.rowCount(root); ++row)
			names.push(folders.pathOf(model.index(row, 0, root)))
		names.sort()
		return names[Math.min(n, names.length - 1)]
	}

	function playLastTrack() {
		playback.playAlbum(playback.album, playback.album.tracks.length - 1)
	}
	function seekNearEnd() {
		playback.seek(playback.durationMs - drive.beforeEndMs)
	}
	// Opens every top-level folder as a click would, last first so the rows still to open keep their numbers.
	function expandTopFolders() {
		const tree = drive.window.folderTreeItem.view
		for (let row = tree.rows - 1; row >= 0; --row)
			tree.expand(row)
	}
	function albumInFolder(name) {
		return albums.album(albums.rowOf(folders.rootPath + "/" + name))
	}
	function playFolder(name) {
		playback.playAlbum(drive.albumInFolder(name), 0)
	}
	// Plays the album in that row, first logging where the playing album's case will go and the file browser's
	// place in the window, to check the fallback against.
	function playRowWithTarget(row) {
		const tree = drive.window.folderTreeItem
		const treeTop = tree.mapToItem(null, 0, 0).y
		const target = drive.window.casesStage.folderTarget(playback.album.key, Theme.caseAspect)
		console.log("fallback for", playback.album.title, "target:", JSON.stringify(target),
			"tree top:", treeTop, "tree bottom:", treeTop + tree.height,
			"cell on screen:", drive.window.albumGridItem.cellOf(playback.album.key)?.onScreen)
		playback.playAlbum(albums.album(row), 0)
	}

	function shotWithState(name) {
		const open = drive.window.albumViewItem.album
		console.log("state", name, "playing:", playback.album.title, "track:", playback.trackIndex,
			"open:", open !== null ? open.title : "none")
		drive.shot(name)
	}

	function shot(name) {
		if (driveFrames) {
			console.log("step", drive.step, name)
			return
		}
		drive.grabbing = true
		drive.window.contentItem.grabToImage(result => {
			result.saveToFile(drive.folder + "/" + name + ".png")
			console.log("shot", name)
		})
	}

	// Frames slower than this are logged with the step they fell in, to find stalls.
	readonly property real slowFrameSeconds: 0.025
	readonly property int millisecondsPerSecond: 1000
	FrameAnimation {
		running: driveFrames
		onTriggered: {
			if (frameTime > drive.slowFrameSeconds)
				console.log("slow frame", Math.round(frameTime * drive.millisecondsPerSecond), "ms after step", drive.step - 1)
		}
	}

	Timer {
		id: timer
		repeat: false
		onTriggered: {
			drive.grabbing = false
			drive.steps[drive.step][1]()
			drive.step += 1
			if (drive.step < drive.steps.length) {
				timer.interval = drive.grabbing ? Math.max(drive.grabMs, drive.steps[drive.step][0]) : drive.steps[drive.step][0]
				timer.start()
			}
		}
	}
	Component.onCompleted: {
		timer.interval = drive.steps[0][0]
		timer.start()
	}
}
