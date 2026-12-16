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
	// After midFlightMs, a picture near the end of a flight (Theme.caseFlightMs is 440).
	readonly property int lateFlightMs: 190
	// themes.NUMERIC_DEFAULTS corner_roundness, and its slider's top.
	readonly property real defaultRoundness: 32
	readonly property real fullRoundness: 100
	// A picture just after a flight starts.
	readonly property int earlyFlightMs: 60
	// With two columns at 1280 x 800, the first album on the third row, which the transport bar half covers.
	readonly property int bottomRowAlbum: 4
	// A folder whose first track's title is wider than the now-playing case, a picture inside MarqueeTitle's first
	// 1.2 s pause, and one this much later, when it has slid a while.
	readonly property string longTitleFolder: "Blood Cultures - Happy Birthday"
	readonly property int marqueePausedMs: 600
	readonly property int marqueeSlidingMs: 2000
	// A picture is taken on the next frame, so the step after one waits at least this long.
	readonly property int grabMs: 100
	property bool grabbing: false
	// Seeks land this far before a track's end, so the end comes soon after.
	readonly property int beforeEndMs: 500

	property int step: 0
	property var steps: driveRoute === "layout" ? drive.layoutSteps : driveRoute === "frames" ? drive.frameSteps
		: driveRoute === "albumsizes" ? drive.albumSizeSteps : driveRoute === "foldertree" ? drive.folderTreeSteps
		: driveRoute === "dialogs" ? drive.dialogSteps : drive.caseSteps
	// The window sizes dump_main_window.py ends up with (it asks for 1280 x 500, which the minimum height makes
	// 1280 x 600; setting the size from here skips that minimum), with the album it opens (Copper Gardens): the open
	// album's page and layout at each, logged as JSON lines ("album layout {...}") and pictured, to compare with
	// main-python-app-everything.jsonl.
	readonly property var pythonSizes: [[1280, 800], [1600, 1000], [1000, 800], [800, 900], [600, 700], [530, 800],
		[1280, 600]]
	readonly property string comparedFolder: "Mira Holt"
	readonly property string comparedAlbum: "Mira Holt/Copper Gardens"
	function logAlbumLayout(size) {
		const view = drive.window.albumViewItem
		const inWindow = (rect) => [rect.x + view.x, rect.y + view.y, rect.width, rect.height]
		const placement = view.placement
		console.log("album layout " + JSON.stringify({size: size, page: [view.pageRect.x, view.pageRect.y,
			view.pageRect.width, view.pageRect.height], presentation: [placement.x, placement.y, placement.width,
			placement.height], sideRoom: placement.sideRoom, portrait: view.portraitMix,
			front: inWindow(view.placed("front", true)), caseRect: inWindow(view.caseRect),
			booklet: inWindow(view.bookletRect)}))
		drive.logHeader(size)
		drive.logWidgets(size)
		drive.logTree(size)
	}
	// The file browser's parts, beside the Python dump's sidebar.tree: the well, the search button and the side
	// bar in the browser's coordinates; the viewport in the window's; the rows in the viewport's.
	function logTree(size) {
		const tree = drive.window.folderTreeItem
		const shapes = tree.shapes
		const listOf = (rect) => [rect.x, rect.y, rect.width, rect.height]
		const corner = tree.mapToItem(null, 0, 0)
		const viewport = shapes.viewport
		console.log("folder tree " + JSON.stringify({size: size, rect: [corner.x, corner.y, tree.width, tree.height],
			viewport: [corner.x + viewport.x, corner.y + viewport.y, viewport.width, viewport.height],
			well: listOf(shapes.well), floor: listOf(shapes.floor), search: listOf(shapes.searchRect),
			sideBar: listOf(shapes.sideBarRect), sideBarMask: shapes.sideBarMaskWidth, rows: tree.rowRects()}))
	}
	// The window's parts in window coordinates, beside the Python dump's widgets.
	function logWidgets(size) {
		const w = drive.window
		const rectOf = (item) => {
			const corner = item.mapToItem(null, 0, 0)
			return [corner.x, corner.y, item.width, item.height]
		}
		const t = w.transportItem
		const inTransport = (rect) => [rect.x + t.x, rect.y + t.y, rect.width, rect.height]
		console.log("window parts " + JSON.stringify({size: size, compact: w.compact, page: w.compactPage,
			titleHeight: w.framedTitleHeight, sidebarPane: [w.sidebarPane.x, w.sidebarPane.y, w.sidebarPane.width,
			w.sidebarPane.height], libraryPane: [w.libraryPane.x, w.libraryPane.y, w.libraryPane.width,
			w.libraryPane.height], brand: rectOf(w.logoItem), tree: rectOf(w.folderTreeItem),
			nowPlaying: rectOf(w.nowPlayingItem), settings: rectOf(w.settingsButtonItem),
			settingsShown: w.settingsButtonItem.visible, transport: rectOf(t), play: inTransport(t.places.play),
			previous: inTransport(t.places.previous), seek: inTransport(t.places.seek), next: inTransport(t.places.next),
			volume: inTransport(t.places.volume), volumeShown: t.places.volumeShown, back: t.backShown
			? inTransport(t.places.back) : null, album: t.places.albumShown ? inTransport(t.places.album) : null}))
	}
	// The album header's controls in window coordinates, beside the Python dump's sidebar.header.
	function logHeader(size) {
		const header = drive.window.albumHeaderItem
		const rectOf = (item) => {
			const corner = item.mapToItem(null, 0, 0)
			return [corner.x, corner.y, item.width, item.height]
		}
		const grid = drive.window.albumGridItem
		console.log("album header " + JSON.stringify({size: size, rect: rectOf(header), wrapped: header.wrapped,
			titleHeight: drive.window.framedTitleHeight, smallest: header.smallestWidth, fitting: header.rowWidth,
			count: {shown: header.countShown, width: header.countWidth, text: header.countText},
			icon: rectOf(header.scaleIcon), slider: rectOf(header.sizeSlider), combo: rectOf(header.sortDropdown),
			face: header.sortDropdown.face, textSize: header.sortDropdown.textSize,
			grid: {viewport: [grid.x, grid.y, grid.viewWidth, grid.height], cell: [grid.cellWidth, grid.cellHeight],
				icon: [grid.caseWidth, grid.caseHeight], columns: grid.columns,
				firstX: (grid.viewWidth - grid.columns * grid.cellWidth) / 2}}))
	}
	property var albumSizeSteps: {
		// The Python app restores its browser to the album's folder, so its grid shows that folder's albums.
		// It also restores its last track, the album's first ("track" in the dump's settings), so that album plays.
		const steps = [[drive.settleMs, () => albums.scan(folders.rootPath + "/" + drive.comparedFolder)],
			[drive.settleMs, () => {
				const album = drive.albumInFolder(drive.comparedAlbum)
				playback.playAlbum(album, 0)
				drive.window.openAlbum(album)
			}]]
		for (const size of drive.pythonSizes) {
			steps.push([drive.stepMs, () => drive.resize(size[0], size[1])])
			steps.push([drive.stepMs, () => {
				drive.logAlbumLayout(size)
				drive.shot("50-album-" + size[0] + "x" + size[1])
			}])
		}
		// The compact folders' page (the light dump, main-python-app-light2.jsonl, shows it at 530 x 800).
		steps.push([drive.stepMs, () => drive.resize(drive.compactSize[0], drive.compactSize[1])])
		steps.push([drive.stepMs, () => {
			drive.window.closeAlbum()
			drive.window.showCompactBrowser()
		}])
		steps.push([drive.stepMs, () => {
			drive.logWidgets(drive.compactSize)
			drive.shot("51-compact-browser")
		}])
		steps.push([drive.stepMs, () => Qt.quit()])
		return steps
	}
	readonly property var compactSize: [530, 800]
	// The file browser with a folder chosen inside an opened one, as dump_main_window.py's DUMP_SELECT probe shows
	// it (the music folder as the library, Paper Lanterns/Copper Gardens chosen, Mira Holt's Copper Gardens
	// playing), on the desktop and on the compact folders' page.
	readonly property string treeChosenFolder: "Paper Lanterns/Copper Gardens"
	readonly property var treeSizes: [[1920, 1080], [1280, 800], [1000, 800], [800, 900], [600, 700]]
	property var folderTreeSteps: {
		const steps = [[drive.settleMs, () => playback.playAlbum(drive.albumInFolder(drive.comparedAlbum), 0)],
			[drive.settleMs, () => {
				const path = folders.rootPath + "/" + drive.treeChosenFolder
				albums.scan(path)
				drive.window.folderTreeItem.revealFolder(path)
			}]]
		for (const size of drive.treeSizes) {
			steps.push([drive.stepMs, () => drive.resize(size[0], size[1])])
			steps.push([drive.stepMs, () => {
				drive.logWidgets(size)
				drive.logTree(size)
				drive.shot("60-tree-" + size[0] + "x" + size[1])
			}])
		}
		steps.push([drive.stepMs, () => drive.resize(drive.compactSize[0], drive.compactSize[1])])
		steps.push([drive.stepMs, () => drive.window.showCompactBrowser()])
		steps.push([drive.stepMs, () => {
			drive.logWidgets(drive.compactSize)
			drive.logTree(drive.compactSize)
			drive.shot("61-tree-compact")
		}])
		// Every album in the grid, so the albums' bar shows; then an album open, for the track list's bar.
		steps.push([drive.stepMs, () => {
			drive.resize(drive.treeSizes[1][0], drive.treeSizes[1][1])
			albums.scan(folders.rootPath)
		}])
		steps.push([drive.settleMs, () => drive.shot("62-tree-all-albums")])
		steps.push([drive.stepMs, () => drive.window.openAlbum(drive.albumInFolder(drive.comparedAlbum))])
		steps.push([drive.settleMs, () => drive.shot("63-album-open")])
		steps.push([drive.stepMs, () => Qt.quit()])
		return steps
	}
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
	// Window resizes with an album open (landscape, portrait and back) and with the grid alone, each with a picture
	// partway through the moves they start; with --frames, the slow frames each resize causes.
	readonly property int midMoveMs: 175
	readonly property int midReflowMs: 60
	// With --frames, also logs how long the window's own work for the new size took (the bindings it sets off).
	function resize(width, height) {
		const started = Date.now()
		drive.window.width = width
		drive.window.height = height
		if (driveFrames)
			console.log("resize work", Date.now() - started, "ms")
	}
	property var layoutSteps: [
		[drive.settleMs, () => drive.window.openAlbum(albums.album(0))],
		[drive.stepMs, () => drive.shot("40-open-wide")],
		[drive.grabMs, () => drive.resize(800, 900)],
		[drive.midMoveMs, () => drive.shot("41-to-portrait-mid")],
		[drive.stepMs, () => drive.shot("42-portrait")],
		[drive.grabMs, () => drive.resize(700, 1000)],
		[drive.stepMs, () => drive.shot("43-tall")],
		[drive.grabMs, () => drive.resize(600, 700)],
		[drive.stepMs, () => drive.shot("44-narrow")],
		[drive.grabMs, () => drive.resize(1000, 800)],
		[drive.stepMs, () => drive.shot("45-landscape")],
		[drive.grabMs, () => drive.resize(1280, 800)],
		[drive.midMoveMs, () => drive.shot("46-to-wide-mid")],
		[drive.stepMs, () => drive.window.closeAlbum()],
		[drive.midMoveMs, () => drive.shot("47-close-mid")],
		[drive.stepMs, () => drive.resize(1000, 800)],
		[drive.midReflowMs, () => drive.shot("48-grid-reflow-mid")],
		[drive.stepMs, () => drive.resize(1280, 800)],
		[drive.midReflowMs, () => drive.shot("49-grid-reflow-back-mid")],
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
		[drive.lateFlightMs, () => drive.shot("17b-swap-open-late")],
		[drive.stepMs, () => drive.shot("17-swap-open")],
		// Another album playing while one is open: the cases going between now playing and the grid pass behind
		// the open album.
		[0, () => playback.playAlbum(albums.album(2), 0)],
		[drive.midFlightMs, () => drive.shot("18a-behind-open-mid")],
		[drive.stepMs, () => drive.shot("18-behind-open")],
		// An album on the bottom row, half under the transport bar, closed: its case flies home under the bar.
		[0, () => drive.window.openAlbum(albums.album(drive.bottomRowAlbum))],
		[drive.earlyFlightMs, () => drive.shot("19o-open-from-under-transport-early")],
		[drive.stepMs, () => drive.window.closeAlbum()],
		[drive.midFlightMs, () => drive.shot("19a-close-under-transport-mid")],
		[drive.lateFlightMs, () => drive.shot("19b-close-under-transport-late")],
		[drive.stepMs, () => drive.shot("19-closed-under-transport")],
		[0, () => drive.window.closeAlbum()],
		// The window's corners at the default Corner roundness, then fully round, then back.
		[drive.stepMs, () => drive.shot("20-corners-default")],
		[0, () => controls.cornerRoundness = drive.fullRoundness],
		[drive.stepMs, () => drive.shot("21-corners-round")],
		[0, () => controls.cornerRoundness = drive.defaultRoundness],
		// A title too long for the now-playing case: still in its first pause, then sliding.
		[0, () => drive.playFolder(drive.longTitleFolder)],
		[drive.marqueePausedMs, () => drive.shot("22a-long-title-waiting")],
		[drive.marqueeSlidingMs, () => drive.shot("22b-long-title-sliding")],
		// The album header: the sort list dropping out (mid-drop, then settled), a row hovered, a sort chosen, a
		// smaller album size, and the header wrapped in a narrow window. Settings are put back afterwards.
		[0, () => drive.window.sortPopupItem.show()],
		[drive.popupDroppingMs, () => drive.shot("23a-sort-dropping")],
		[drive.stepMs, () => drive.shot("23b-sort-open")],
		[0, () => drive.window.sortPopupItem.hoveredRow = 0],
		[drive.stepMs, () => drive.shot("23c-sort-hovered")],
		[0, () => {
			drive.window.sortPopupItem.hide()
			appSettings.albumSort = "alphabetical"
		}],
		[drive.stepMs, () => drive.shot("23d-sorted-alphabetical")],
		[0, () => appSettings.albumSort = drive.defaultSort],
		[0, () => appSettings.albumScale = drive.smallAlbumScale],
		[drive.stepMs, () => drive.shot("23e-small-albums")],
		[0, () => appSettings.albumScale = drive.defaultAlbumScale],
		[0, () => drive.resize(drive.wrappingSize[0], drive.wrappingSize[1])],
		[drive.stepMs, () => drive.shot("23f-header-wrapped")],
		[0, () => drive.resize(drive.defaultSize[0], drive.defaultSize[1])],
		// The compact layout: turning compact (mid-slide, then settled on the folders' page), a folder chosen (its
		// albums' page sliding in, then in place), an album opened there, Back closing it, Back to the folders, and
		// wide again.
		[drive.stepMs, () => drive.resize(drive.compactSize[0], drive.compactSize[1])],
		[drive.midSlideMs, () => drive.shot("24a-compact-switching")],
		[drive.stepMs, () => drive.shot("24b-compact-folders")],
		[0, () => drive.window.folderTreeItem.folderChosen(folders.rootPath + "/" + drive.comparedFolder)],
		[drive.midSlideMs, () => drive.shot("24c-to-albums-mid")],
		[drive.stepMs, () => drive.shot("24d-compact-albums")],
		[0, () => drive.window.openAlbum(albums.album(0))],
		[drive.stepMs, () => drive.shot("24e-compact-album-open")],
		[0, () => drive.window.navigateBack()],
		[drive.stepMs, () => drive.shot("24f-compact-album-closed")],
		[0, () => drive.window.navigateBack()],
		[drive.midSlideMs, () => drive.shot("24g-to-folders-mid")],
		[drive.stepMs, () => drive.shot("24h-compact-folders-again")],
		[0, () => drive.resize(drive.defaultSize[0], drive.defaultSize[1])],
		[drive.stepMs, () => drive.shot("24i-wide-again")],
		[drive.stepMs, () => Qt.quit()],
	]
	// The settings window and its folder picker, as reference-app/dump_dialogs.py pictures the Python app's: each
	// window's named parts logged ("dialog parts {...}", in the window's coordinates) and pictured. Then a library
	// chosen in the picker (it shows at once), and Cancel (the library goes back).
	readonly property string pickerLeafFolder: "Copper Gardens"
	readonly property string driveTopFolder: "/"
	readonly property string chosenLibrary: "Paper Lanterns"
	function dialogShot(dialog, name) {
		drive.logParts(dialog, name)
		dialog.contentItem.grabToImage(result => {
			result.saveToFile(drive.folder + "/" + name + ".png")
			console.log("shot", name)
		})
	}
	// Every item with an object name under the window's content, with its rect in the window.
	function logParts(dialog, name) {
		const parts = []
		const visit = (item) => {
			if (item.objectName !== "" && item.visible) {
				const corner = item.mapToItem(null, 0, 0)
				parts.push({name: item.objectName, rect: [corner.x, corner.y, item.width, item.height],
					enabled: item.enabled})
			}
			for (const child of item.children)
				visit(child)
		}
		visit(dialog.contentItem)
		console.log("dialog parts " + JSON.stringify({dialog: name, size: [dialog.width, dialog.height], parts: parts}))
	}
	readonly property var dialogSteps: [
		[drive.settleMs, () => {
			console.log("library at start", folders.rootPath, albums.folder, albums.count)
			drive.shot("69-main-start")
		}],
		[drive.grabMs, () => drive.window.editSettings()],
		[drive.stepMs, () => drive.dialogShot(drive.window.settingsWindow, "70-settings")],
		[drive.grabMs, () => {
			drive.window.settingsWindow.chooseLibrary()
			drive.window.settingsWindow.picker.openDirectory(folderListing.musicFolder)
		}],
		[drive.stepMs, () => drive.dialogShot(drive.window.settingsWindow.picker, "71-picker")],
		[drive.grabMs, () => drive.window.settingsWindow.picker.openDirectory(folderListing.musicFolder + "/"
			+ drive.comparedFolder + "/" + drive.pickerLeafFolder)],
		[drive.stepMs, () => drive.dialogShot(drive.window.settingsWindow.picker, "72-picker-leaf")],
		[drive.grabMs, () => drive.window.settingsWindow.picker.openDirectory(drive.driveTopFolder)],
		[drive.stepMs, () => drive.dialogShot(drive.window.settingsWindow.picker, "73-picker-top")],
		[drive.grabMs, () => {
			const picker = drive.window.settingsWindow.picker
			picker.openDirectory(folderListing.musicFolder + "/" + drive.chosenLibrary)
			picker.choose()
		}],
		[drive.settleMs, () => drive.dialogShot(drive.window.settingsWindow, "74-settings-chosen")],
		[drive.grabMs, () => {
			console.log("library after choosing", folders.rootPath, albums.folder, appSettings.libraryRoot,
				appSettings.lastFolder, albums.count)
			drive.shot("75-main-chosen")
		}],
		[drive.grabMs, () => drive.window.settingsWindow.reject()],
		[drive.settleMs, () => {
			console.log("library after cancel", folders.rootPath, albums.folder, appSettings.libraryRoot,
				appSettings.lastFolder, albums.count)
			drive.shot("76-main-cancelled")
		}],
		[drive.stepMs, () => Qt.quit()],
	]
	// Halfway through the layouts' and pages' 350 ms slide.
	readonly property int midSlideMs: 175
	// The header steps: a moment into the sort list's drop, the settings' defaults put back, a smaller album size,
	// and a window narrow enough for the header to wrap (as dump_main_window.py's 600 x 700).
	readonly property int popupDroppingMs: 60
	readonly property string defaultSort: "newest"
	readonly property int defaultAlbumScale: 102
	readonly property int smallAlbumScale: 60
	readonly property var wrappingSize: [600, 700]
	readonly property var defaultSize: [1280, 800]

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
