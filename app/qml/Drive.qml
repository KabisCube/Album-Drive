import QtQuick
import QtQuick.Window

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
		: driveRoute === "dialogs" ? drive.dialogSteps : driveRoute === "search" ? drive.searchSteps
		: driveRoute === "editor" ? drive.editorSteps
		: driveRoute === "editorsave" || driveRoute === "editorsavemp3" ? drive.editorSaveSteps
		: driveRoute === "settingstabs" ? drive.settingsTabSteps
		: driveRoute === "settingssnap" ? drive.settingsSnapSteps
		: driveRoute === "scrollsnap" ? drive.scrollSnapSteps
		: driveRoute === "nowplayinggap" ? drive.nowPlayingGapSteps
		: driveRoute === "stylesettings" ? drive.styleSettingSteps
		: driveRoute === "buttonsizes" ? drive.buttonSizeSteps
		: driveRoute === "settingslayout" ? drive.settingsLayoutSteps
		: driveRoute === "tabtiming" ? drive.tabTimingSteps
		: driveRoute === "nothingplaying" ? drive.nothingPlayingSteps
		: driveRoute === "resizing" ? drive.resizingSteps
		: driveRoute === "settingsinwindow" ? drive.settingsInWindowSteps
		: driveRoute === "tabrestore" ? drive.tabRestoreSteps
		: driveRoute === "nowplayingfootprint" ? drive.nowPlayingFootprintSteps
		: driveRoute === "keyboardfocus" ? drive.keyboardFocusSteps
		: driveRoute === "themesettings" ? drive.themeSettingSteps
		: driveRoute === "fontchoice" ? drive.fontChoiceSteps
		: driveRoute === "settingsescape" ? drive.settingsEscapeSteps
		: driveRoute === "colorpicker" ? drive.colorPickerSteps
		: driveRoute === "restorerows" ? drive.restoreRowSteps
		: driveRoute === "albummenu" ? drive.albumMenuSteps
		: driveRoute === "sortjump" ? drive.sortJumpSteps
		: driveRoute === "wheellog" ? drive.wheelLogSteps
		: driveRoute === "edgefades" ? drive.edgeFadeSteps
		: drive.caseSteps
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
			well: listOf(shapes.well), floor: listOf(shapes.floor), searchLeft: shapes.searchLeft, stripRight: shapes.stripRight,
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
		// The size control and the sort dropdown are in the album grid's menu now (user's design).
		console.log("album header " + JSON.stringify({size: size, rect: rectOf(header),
			titleHeight: drive.window.framedTitleHeight,
			count: {shown: header.countShown, width: header.countWidth, text: header.countText},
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
		// The sort order in the album grid's menu (user's design: a row opening its options at the side), a sort
		// chosen there, a smaller album size, and the header in a narrow window. Settings are put back afterwards.
		[0, () => drive.window.showAlbumMenu(Qt.point(drive.window.albumGridItem.x + drive.menuPointInset,
			drive.window.albumGridItem.y + drive.menuPointInset), -1)],
		[0, () => drive.window.contextMenuItem.openSortMenu(false)],
		[drive.stepMs, () => drive.shot("23b-sort-open")],
		[0, () => drive.findNamed(drive.window.contextMenuItem, "sortBox-alphabetical").toggled(true)],
		[drive.stepMs, () => drive.shot("23c-sort-chosen")],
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
	// The right-click menus' searches (route "search"): the folder menu on a folder's row, typed into, closed with
	// the filter kept, then cleared; the same for an album in the grid, a track of the open album, the playing case
	// (and its Navigate to album) and the settings window. Each menu's panel and items are logged.
	readonly property string searchQuery: "ga"
	readonly property string albumQuery: "copper"
	readonly property string trackQuery: "a"
	function logMenu(name, menu) {
		const panel = menu.panelItem
		const corner = panel.mapToItem(null, 0, 0)
		console.log("menu " + JSON.stringify({name: name, open: menu.visible, panel: [corner.x, corner.y, panel.width,
			panel.height], face: [panel.face.x, panel.face.y, panel.face.width, panel.face.height],
			items: menu.items.map(item => item.text), text: menu.searchText, folders: folderSearch.query,
			albumFilter: albums.filter, albumCount: albums.count, trackFilter: drive.window.albumViewItem.trackFilter}))
	}
	function menuShot(name) {
		drive.logMenu(name, drive.window.contextMenuItem)
		drive.logTree(name)
		drive.shot(name)
	}
	function rowPoint(text) {
		const row = drive.window.folderTreeItem.rowRects().find(each => each.text === text)
		const view = drive.window.folderTreeItem.view
		const corner = view.mapToItem(null, 0, 0)
		return Qt.point(corner.x + row.rect[0] + row.rect[2] / 2, corner.y + row.rect[1] + row.rect[3] / 2)
	}
	readonly property var searchSteps: [
		[drive.settleMs, () => drive.menuShot("80-start")],
		[drive.grabMs, () => drive.window.showFolderMenu(drive.rowPoint(drive.comparedFolder),
			folders.rootPath + "/" + drive.comparedFolder)],
		[drive.stepMs, () => drive.menuShot("81-folder-menu")],
		[drive.grabMs, () => { drive.window.contextMenuItem.searchText = drive.searchQuery }],
		[drive.stepMs, () => drive.menuShot("82-folder-typed")],
		[drive.grabMs, () => drive.window.contextMenuItem.close()],
		[drive.stepMs, () => drive.menuShot("83-folder-kept")],
		[drive.grabMs, () => drive.window.showFolderMenu(Qt.point(150, 300), "")],
		[drive.grabMs, () => { drive.window.contextMenuItem.searchText = "" }],
		[drive.stepMs, () => drive.menuShot("84-folder-cleared")],
		[drive.grabMs, () => drive.window.contextMenuItem.close()],
		[drive.grabMs, () => albums.scan(folders.rootPath + "/" + drive.comparedFolder)],
		[drive.settleMs, () => drive.window.showAlbumMenu(Qt.point(700, 300), 0)],
		[drive.stepMs, () => drive.menuShot("85-album-menu")],
		[drive.grabMs, () => { drive.window.contextMenuItem.searchText = drive.albumQuery }],
		[drive.stepMs, () => drive.menuShot("86-album-typed")],
		[drive.grabMs, () => drive.window.contextMenuItem.close()],
		[drive.grabMs, () => drive.window.openAlbum(albums.album(0))],
		[drive.settleMs, () => drive.window.showOpenAlbumMenu(Qt.point(900, 400), 0)],
		[drive.stepMs, () => drive.menuShot("87-track-menu")],
		[drive.grabMs, () => { drive.window.contextMenuItem.searchText = drive.trackQuery }],
		[drive.stepMs, () => drive.menuShot("88-track-typed")],
		[drive.grabMs, () => drive.window.contextMenuItem.close()],
		[drive.grabMs, () => drive.window.closeAlbum()],
		[drive.stepMs, () => { albums.filter = ""; playback.playAlbum(albums.album(0), 0) }],
		[drive.settleMs, () => drive.window.showPlayingMenu(Qt.point(100, 600))],
		[drive.stepMs, () => drive.menuShot("89-playing-menu")],
		[drive.grabMs, () => drive.window.contextMenuItem.trigger(0)],
		[drive.settleMs, () => drive.menuShot("90-navigated")],
		[drive.grabMs, () => drive.window.editSettings()],
		[drive.stepMs, () => drive.window.settingsWindow.menu.openAt(Qt.point(400, 300),
			{text: drive.window.settingsWindow.settingsFilter,
				apply: (text) => { drive.window.settingsWindow.settingsFilter = text }}, [])],
		[drive.grabMs, () => { drive.window.settingsWindow.menu.searchText = "zz" }],
		[drive.stepMs, () => {
			drive.logMenu("91-settings-menu", drive.window.settingsWindow.menu)
			drive.dialogShot(drive.window.settingsWindow, "91-settings-menu")
		}],
		[drive.grabMs, () => { drive.window.settingsWindow.menu.searchText = "root" }],
		[drive.stepMs, () => drive.dialogShot(drive.window.settingsWindow, "92-settings-root")],
		[drive.grabMs, () => Qt.quit()]
	]
	// Every settings tab, as reference-app/dump_settings_tabs.py pictures the Python app's: the window (tab<n>) and
	// the whole page, also below the fold (tab<n>-page), with the window's named parts logged.
	readonly property int settingsTabCount: 7
	// The settings pages' scroll snapping (route "settingssnap"): every tab's bands, stops and range, then on the Style
	// tab wheel clicks down and up, a high-resolution wheel's quarter pieces and touchpad pixels (each logged once
	// settled), to check against reference-app/dump_settings_snap.py.
	readonly property int snapSettleMs: 600
	readonly property int snapStyleTab: 1
	readonly property var settingsSnapSteps: {
		const settings = () => drive.window.settingsWindow
		const snap = () => settings().pageSnapItem
		const report = (name) => console.log("snap scroll " + JSON.stringify({name: name, value: snap().value}))
		const steps = [[drive.settleMs, () => drive.window.editSettings()]]
		for (let index = 0; index < drive.settingsTabCount; ++index) {
			steps.push([drive.grabMs, () => settings().openTab(index)])
			steps.push([drive.stepMs, () => console.log("snap tab " + JSON.stringify({tab: index,
				maximum: snap().maximum, bands: snap().bands, stops: snap().stops()}))])
		}
		const notch = 120
		const quarterNotch = notch / 4
		const touchpadPixels = 7
		steps.push([drive.grabMs, () => settings().openTab(drive.snapStyleTab)])
		for (let click = 0; click < 4; ++click)
			steps.push([drive.snapSettleMs, () => { report("before down " + click); snap().wheel(-notch, 0, Qt.NoModifier) }])
		steps.push([drive.snapSettleMs, () => { report("after downs"); snap().wheel(notch, 0, Qt.NoModifier) }])
		steps.push([drive.snapSettleMs, () => {
			report("after up")
			for (let piece = 0; piece < 4; ++piece)
				snap().wheel(-quarterNotch, 0, Qt.NoModifier)
		}])
		steps.push([drive.snapSettleMs, () => {
			report("after four quarter pieces")
			for (let piece = 0; piece < 3; ++piece)
				snap().wheel(-notch / 8, -touchpadPixels, Qt.NoModifier)
		}])
		steps.push([drive.snapSettleMs, () => report("after touchpad")])
		steps.push([drive.grabMs, () => Qt.quit()])
		return steps
	}
	// The file browser's and the album grid's wheel and row snapping (route "scrollsnap", run with --music on the
	// whole sandbox library and folder_font_scale 150 so the open tree overflows): at 1100 x 600 (Python's least height) with every folder
	// open, the numbers, then the same wheel events as reference-app/dump_scroll_snap.py, each logged once settled.
	readonly property var scrollSnapSize: [1100, 600]
	readonly property var scrollSnapSteps: {
		const tree = () => drive.window.folderTreeItem
		const grid = () => drive.window.albumGridItem
		const notch = 120
		const touchpadAngle = notch / 8
		const touchpadPixels = 9
		const steps = [[drive.settleMs, () => {
			drive.resize(drive.scrollSnapSize[0], drive.scrollSnapSize[1])
			drive.window.openFolder(folders.rootPath)
		}], [drive.settleMs, () => drive.expandTopFolders()],
			[drive.settleMs, () => console.log("scroll numbers " + JSON.stringify({
				tree: {maximum: tree().scrollMaximum, singleStep: tree().wheelSingleStep, rowHeight: tree().rowHeight,
					viewport: tree().view.height},
				grid: {maximum: grid().scrollMaximum, rowPitch: grid().cellHeight, snaps: grid().rowSnaps(),
					viewport: grid().height, count: albums.count}}))]]
		const sequence = (label, value, wheel) => {
			const report = (name) => console.log("wheel " + label + " " + name + " " + value())
			for (let click = 0; click < 3; ++click)
				steps.push([drive.snapSettleMs, () => { report("before down " + click); wheel(-notch, 0) }])
			steps.push([drive.snapSettleMs, () => { report("after downs"); wheel(notch, 0) }])
			steps.push([drive.snapSettleMs, () => {
				report("after up")
				for (let piece = 0; piece < 4; ++piece)
					wheel(-notch / 4, 0)
			}])
			steps.push([drive.snapSettleMs, () => {
				report("after quarters")
				for (let piece = 0; piece < 5; ++piece)
					wheel(-touchpadAngle, -touchpadPixels)
			}])
			steps.push([drive.snapSettleMs, () => report("after touchpad")])
		}
		sequence("tree", () => Math.round(tree().scrollValue),
			(angle, pixels) => tree().snap.wheel(angle, pixels, Qt.NoModifier))
		sequence("grid", () => grid().scrollValue, (angle, pixels) => grid().wheel(angle, pixels))
		// The file browser never moves sideways: a hard sideways fling leaves it where it is.
		const sidewaysFling = -4000
		steps.push([drive.stepMs, () => tree().view.flick(sidewaysFling, 0)])
		steps.push([drive.snapSettleMs, () => console.log("tree sideways " + JSON.stringify({contentX: tree().view.contentX,
			contentWidth: tree().view.contentWidth, width: tree().view.width}))])
		steps.push([drive.grabMs, () => Qt.quit()])
		return steps
	}
	// The gap between the file browser's list and the now playing case (route "nowplayinggap"): the list's bottom,
	// the heading's middle and the case's face top, in the window, and a picture.
	readonly property var nowPlayingGapSteps: [
		[drive.settleMs, () => playback.playAlbum(drive.albumInFolder(drive.comparedAlbum), 0)],
		[drive.settleMs, () => {
			const tree = drive.window.folderTreeItem
			const panel = drive.window.nowPlayingItem
			console.log("now playing gap " + JSON.stringify({
				wellBottom: tree.y + tree.shapes.well.y + tree.shapes.well.height,
				listBottom: tree.y + tree.shapes.listBottom, treeBottom: tree.y + tree.height,
				panelTop: panel.y, headingMiddle: panel.y + panel.headingItem.middleY,
				headingHeight: panel.headingHeight,
				faceTop: panel.y + panel.headingItem.gapBottom, capHeight: panel.headingMetrics.capHeight}))
			drive.shot("now-playing-gap")
		}],
		[drive.grabMs, () => Qt.quit()]]
	// Now playing's footprint: an album playing, then opened (its case leaves now playing), mid-flight and settled,
	// then closed again.
	readonly property var nowPlayingFootprintSteps: [
		[drive.settleMs, () => albums.scan(folders.rootPath + "/" + drive.comparedFolder)],
		[drive.settleMs, () => playback.playAlbum(drive.albumInFolder(drive.comparedAlbum), 0)],
		[drive.stepMs, () => drive.shot("footprint-0-resting")],
		[drive.grabMs, () => drive.window.openNowPlayingAlbum()],
		[drive.grabMs, () => drive.shot("footprint-1-flying")],
		[drive.stepMs, () => drive.shot("footprint-2-open")],
		[drive.grabMs, () => drive.window.closeAlbum()],
		[drive.stepMs, () => drive.shot("footprint-3-back")],
		[drive.grabMs, () => Qt.quit()]]
	// A tab's Restore defaults: a General and a Style setting changed, the Style tab restored (only its setting goes
	// back), then Cancel ("tab restore {...}").
	// The scroll diagnostic (route "wheellog", run with ALBUM_DRIVE_WHEEL_LOG set): touchpad-like events over the
	// grid (a begin, updates of a few pixels, an end), then wheel clicks; the log file gets a line for each. Then a
	// short swipe back up, just over a row's worth: it moves a row though the first swipe left a remainder the other
	// way (the user's change; Python's leftover would swallow it).
	readonly property var touchpadPieces: [12, 18, 25, 30, 22, 15, 9]
	readonly property var reversedPieces: [30, 30, 25]
	readonly property int wheelNotch: -120
	readonly property var wheelLogSteps: {
		const point = () => Qt.point(drive.window.albumGridItem.x + drive.menuPointInset,
			drive.window.albumGridItem.y + drive.menuPointInset)
		const steps = [[drive.settleMs, () => KeyPresses.scroll(drive.window, point(), 0, 0, Qt.ScrollBegin)]]
		for (const piece of drive.touchpadPieces)
			steps.push([drive.grabMs / 4, () => KeyPresses.scroll(drive.window, point(), -piece, -piece, Qt.ScrollUpdate)])
		steps.push([drive.grabMs / 4, () => KeyPresses.scroll(drive.window, point(), 0, 0, Qt.ScrollEnd)])
		for (let click = 0; click < 2; ++click)
			steps.push([drive.stepMs, () => KeyPresses.scroll(drive.window, point(), 0, drive.wheelNotch, Qt.NoScrollPhase)])
		for (const piece of drive.reversedPieces)
			steps.push([drive.grabMs / 4, () => KeyPresses.scroll(drive.window, point(), piece, piece, Qt.ScrollUpdate)])
		steps.push([drive.grabMs / 4, () => KeyPresses.scroll(drive.window, point(), 0, 0, Qt.ScrollEnd)])
		steps.push([drive.stepMs, () => Qt.quit()])
		return steps
	}

	// The album grid's edge fades (route "edgefades", like reference-app/dump_grid_scroll.py): at the top (only the
	// bottom fade), one row down (both), at the end (only the top); each logs the grid's window rect and the fades.
	function logEdgeFades(name) {
		const grid = drive.window.albumGridItem
		const corner = grid.mapToItem(null, 0, 0)
		const fade = (objectName) => {
			const item = drive.findNamed(grid, objectName)
			return {y: item.y, height: item.height, shown: item.shown, opacity: item.opacity}
		}
		console.log("edge fades " + JSON.stringify({name: name, grid: [corner.x, corner.y, grid.viewWidth, grid.height],
			width: grid.width, rightMargin: grid.viewRightMargin, strip: drive.window.browserStrip, stripRight: drive.window.folderTreeItem ? drive.window.folderTreeItem.shapes.stripRight : null,
			value: grid.scrollValue, maximum: grid.scrollMaximum, top: fade("topEdgeFade"), bottom: fade("bottomEdgeFade")}))
		drive.shot("edge-" + name)
	}
	// ScrollEdgeFade fades in when first shown (400 ms): the bottom fade's opacity every sample from the start, with
	// the scroll range (it shows once the albums can scroll).
	readonly property int edgeFadeSampleMs: 50
	readonly property int edgeFadeSamples: 30
	readonly property var edgeFadeSteps: {
		const steps = []
		for (let sample = 0; sample < drive.edgeFadeSamples; ++sample)
			steps.push([drive.edgeFadeSampleMs, () => console.log("edge fade early " + JSON.stringify({
				bottom: Math.round(drive.findNamed(drive.window.albumGridItem, "bottomEdgeFade").opacity * 1000) / 1000,
				maximum: drive.window.albumGridItem.scrollMaximum}))])
		return steps.concat(drive.edgeFadeSettledSteps)
	}
	readonly property var edgeFadeSettledSteps: [
		[drive.settleMs, () => drive.logEdgeFades("top")],
		[0, () => drive.window.albumGridItem.scrollTo(drive.window.albumGridItem.cellHeight)],
		[drive.settleMs, () => drive.logEdgeFades("row")],
		[0, () => drive.window.albumGridItem.scrollTo(drive.window.albumGridItem.scrollMaximum)],
		[drive.settleMs, () => drive.logEdgeFades("end")],
		[drive.stepMs, () => Qt.quit()]]

	// A sort change (route "sortjump"): the cases glide from their old places to their new ones (user's choice),
	// never from one shared place: a little after the change and again later ("sort jump {...}": the cells still
	// moving, their largest offset, and how many cases share a shown place with another). Then a window resize,
	// which reflows too.
	readonly property int sortJumpEarlyMs: 60
	function logSortJump(name) {
		const grid = drive.window.albumGridItem
		let moving = 0
		let largest = 0
		const shown = {}
		for (const key in grid.cells) {
			const cell = grid.cells[key]
			const offset = Math.max(Math.abs(cell.offsetX), Math.abs(cell.offsetY))
			if (offset > 0)
				++moving
			largest = Math.max(largest, offset)
			const place = Math.round(cell.targetX + cell.offsetX) + "," + Math.round(cell.targetY + cell.offsetY)
			shown[place] = (shown[place] ?? 0) + 1
		}
		const stacked = Object.values(shown).filter(count => count > 1).reduce((sum, count) => sum + count, 0)
		const movers = Object.keys(grid.cells).filter(key => grid.cells[key].offsetX !== 0 || grid.cells[key].offsetY !== 0)
			.map(key => [key.split("/").pop(), Math.round(grid.cells[key].offsetX * 100) / 100,
				Math.round(grid.cells[key].offsetY * 100) / 100])
		console.log("sort movers " + name + " " + JSON.stringify(movers))
		console.log("sort jump " + JSON.stringify({name: name, sort: appSettings.albumSort, cells: Object.keys(grid.cells).length,
			moving: moving, largestOffset: largest, stacked: stacked}))
	}
	property var placesBeforeSort: ({})
	function recordPlaces() {
		const grid = drive.window.albumGridItem
		const places = {}
		for (const key in grid.cells)
			places[key] = [grid.cells[key].targetX, grid.cells[key].targetY]
		drive.placesBeforeSort = places
	}
	function logPlaceChanges(name) {
		const grid = drive.window.albumGridItem
		const changed = Object.keys(grid.cells).filter(key => drive.placesBeforeSort[key] !== undefined
			&& (drive.placesBeforeSort[key][0] !== grid.cells[key].targetX
				|| drive.placesBeforeSort[key][1] !== grid.cells[key].targetY))
		console.log("sort places " + JSON.stringify({name: name, changed: changed.length,
			unknown: Object.keys(grid.cells).filter(key => drive.placesBeforeSort[key] === undefined).length}))
	}
	readonly property var sortJumpSteps: [[drive.settleMs, () => { drive.logSortJump("start"); drive.recordPlaces() }],
		[0, () => appSettings.albumSort = "alphabetical"],
		[drive.sortJumpEarlyMs, () => { drive.logSortJump("alphabetical early"); drive.shot("sort-early") }],
		[drive.sortJumpEarlyMs, () => { drive.logSortJump("alphabetical mid"); drive.shot("sort-mid") }],
		[drive.stepMs, () => { drive.logSortJump("alphabetical later"); drive.logPlaceChanges("alphabetical") }],
		[0, () => appSettings.albumSort = "oldest"],
		[drive.sortJumpEarlyMs, () => drive.logSortJump("oldest early")],
		[drive.stepMs, () => drive.resize(drive.narrowSettingsSize[0] + drive.narrowSettingsSize[0] / 2,
			drive.narrowSettingsSize[1])],
		[drive.sortJumpEarlyMs, () => drive.logSortJump("resized early")],
		[drive.stepMs, () => drive.logSortJump("resized later")],
		[drive.grabMs, () => Qt.quit()]]

	function logAlbumMenu(name) {
		const menu = drive.window.contextMenuItem
		const rectOf = (item) => drive.windowRect(item)
		const sortPanel = drive.findNamed(menu, "sortPanel")
		console.log("album menu " + JSON.stringify({name: name, open: menu.visible, panel: rectOf(menu.panelItem),
			sortRow: rectOf(drive.findNamed(menu, "sortRow")), sortOpen: menu.sortMenuOpen,
			sortPanel: sortPanel.visible ? rectOf(sortPanel) : null,
			options: ["alphabetical", "oldest", "newest", "custom"].map(mode => {
				const box = drive.findNamed(menu, "sortBox-" + mode)
				return box === null || !sortPanel.visible ? null : {mode: mode, rect: rectOf(box), checked: box.checked}
			}),
			zoom: rectOf(drive.findNamed(menu, "menuZoom")), items: menu.items.map(item => item.text),
			albumSort: appSettings.albumSort, albumScale: appSettings.albumScale,
			gridScale: drive.window.albumGridItem.albumScale, focus: drive.describeFocus(drive.window.activeFocusItem)}))
	}
	// The window point a little inside an item of the menu: its left part (or right part), at its middle.
	function menuPoint(name, fromRight) {
		const item = drive.findNamed(drive.window.contextMenuItem, name)
		return item.mapToItem(null, fromRight ? item.width - drive.menuPointInset : drive.menuPointInset, item.height / 2)
	}
	// The album grid's menu (route "albummenu"): on an album, the pointer onto the sort order's row (its options open
	// at the side), across to Newest and a click on it (it sorts and the menu closes); again, the pointer to the
	// sort row and then down to the zoom (the options shut); Space on the Alphabetical box; Page Up on the slider;
	// Tab, Escape; the menu opened near the window's right edge (the options open on the left). Then the grid
	// scrolled a row and a few pixels on: the row above casts no shadow into the view.
	readonly property int menuShadowScroll: 6
	readonly property var albumMenuSteps: {
		const grid = () => drive.window.albumGridItem
		const menu = () => drive.window.contextMenuItem
		const openNearTop = (row) => drive.window.showAlbumMenu(Qt.point(grid().x + drive.menuPointInset,
			grid().y + drive.menuPointInset), row)
		return [[drive.settleMs, () => openNearTop(0)],
			[drive.stepMs, () => { drive.logAlbumMenu("on album"); drive.shot("menu-album") }],
			[0, () => KeyPresses.move(drive.window, drive.menuPoint("sortRow", false))],
			[drive.stepMs, () => { drive.logAlbumMenu("pointer on sort row"); drive.shot("menu-sort-open") }],
			[0, () => KeyPresses.move(drive.window, drive.menuPoint("sortRow", true))],
			[0, () => KeyPresses.move(drive.window, drive.menuPoint("sortOption-newest", true))],
			[drive.stepMs, () => { drive.logAlbumMenu("pointer on newest"); drive.shot("menu-sort-hover-newest") }],
			[0, () => KeyPresses.click(drive.window, drive.menuPoint("sortOption-newest", true))],
			[drive.stepMs, () => drive.logAlbumMenu("newest clicked")],
			[0, () => openNearTop(0)],
			[0, () => KeyPresses.move(drive.window, drive.menuPoint("sortRow", false))],
			[drive.stepMs, () => drive.logAlbumMenu("pointer on sort row again")],
			[0, () => KeyPresses.move(drive.window, drive.menuPoint("menuZoom", false))],
			[drive.stepMs, () => drive.logAlbumMenu("pointer on zoom")],
			[0, () => menu().openSortMenu(false)],
			[drive.grabMs, () => { KeyboardFocus.byKeys = true
				drive.findNamed(menu(), "sortBox-alphabetical").forceActiveFocus(Qt.TabFocusReason)
				drive.pressKey(Qt.Key_Space) }],
			[drive.stepMs, () => drive.logAlbumMenu("alphabetical by space")],
			[0, () => openNearTop(0)],
			[drive.grabMs, () => { drive.findNamed(menu(), "menuZoom").forceActiveFocus(Qt.TabFocusReason)
				drive.pressKey(Qt.Key_PageUp) }],
			[drive.stepMs, () => { drive.logAlbumMenu("zoom page up"); drive.shot("menu-zoomed") }],
			[drive.grabMs, () => drive.pressKey(Qt.Key_Tab)],
			[drive.grabMs, () => drive.logAlbumMenu("tab from zoom")],
			[drive.grabMs, () => drive.pressKey(Qt.Key_Escape)],
			[drive.stepMs, () => drive.logAlbumMenu("escaped")],
			[0, () => drive.window.showAlbumMenu(Qt.point(drive.window.width - drive.menuPointInset,
				grid().y + drive.menuPointInset), -1)],
			[0, () => menu().openSortMenu(false)],
			[drive.stepMs, () => { drive.logAlbumMenu("near right edge"); drive.shot("menu-sort-left") }],
			[0, () => menu().close()],
			[0, () => drive.window.showAlbumMenu(Qt.point(grid().x + drive.menuPointInset, grid().y + grid().height
				- drive.menuPointInset), -1)],
			[0, () => menu().openSortMenu(false)],
			[drive.stepMs, () => { drive.logAlbumMenu("on empty, low"); drive.shot("menu-empty") }],
			[0, () => menu().close()],
			[0, () => grid().scrollTo(grid().cellHeight + drive.menuShadowScroll)],
			[drive.stepMs, () => drive.shot("grid-row-scrolled")],
			[0, () => grid().scrollTo(grid().cellHeight - drive.menuShadowScroll)],
			[drive.stepMs, () => drive.shot("grid-row-almost-scrolled")],
			[drive.grabMs, () => Qt.quit()]]
	}
	// Each tab's last section (Defaults, with its Restore defaults row), the page scrolled to its end; then the Style
	// tab at a narrow size.
	readonly property var narrowSettingsSize: [600, 700]
	readonly property var restoreRowSteps: {
		const settingsPage = () => drive.findNamed(drive.window.settingsWindow, "page")
		const steps = [[drive.settleMs, () => drive.window.editSettings()]]
		for (let tab = 0; tab < drive.settingsTabCount; ++tab)
			steps.push([drive.stepMs, () => drive.window.settingsWindow.openTab(tab)],
				[drive.stepMs, () => settingsPage().scrollTo(Infinity)],
				[drive.stepMs, () => drive.shot("restore-tab-" + tab)])
		steps.push([0, () => drive.resize(drive.narrowSettingsSize[0], drive.narrowSettingsSize[1])],
			[drive.stepMs, () => drive.window.settingsWindow.openTab(1)],
			[drive.stepMs, () => settingsPage().scrollTo(Infinity)],
			[drive.stepMs, () => drive.shot("restore-narrow")],
			[drive.grabMs, () => Qt.quit()])
		return steps
	}
	readonly property var tabRestoreSteps: {
		const find = (key) => drive.window.settingsWindow.settingRows.find(row => row.key === key)
		const report = (name) => console.log("tab restore " + JSON.stringify({name: name,
			case_speed: appSettings.value("case_speed", "unset"),
			continuous_playback: appSettings.value("continuous_playback", "unset")}))
		return [[drive.settleMs, () => drive.window.editSettings()],
			[drive.stepMs, () => {
				const settings = drive.window.settingsWindow
				settings.setSliderPosition(find("case_speed"), 150)
				settings.setValue(find("continuous_playback"), false)
				report("changed")
			}],
			[drive.stepMs, () => {
				const styleTab = 1
				drive.window.settingsWindow.runAction("restoreTab", {tab: styleTab})
				report("style restored")
			}],
			[drive.stepMs, () => { drive.window.settingsWindow.reject(); report("cancelled") }],
			[drive.grabMs, () => Qt.quit()]]
	}
	// The settings over the main window (an album playing behind them), at a few sizes, then OK and the main
	// window again.
	readonly property var settingsInWindowSizes: [[1280, 800], [900, 700], [600, 700]]
	readonly property var settingsInWindowSteps: {
		const steps = [[drive.settleMs, () => albums.scan(folders.rootPath + "/" + drive.comparedFolder)],
			[drive.settleMs, () => playback.playAlbum(drive.albumInFolder(drive.comparedAlbum), 0)],
			[drive.stepMs, () => drive.window.editSettings()]]
		for (const size of drive.settingsInWindowSizes) {
			steps.push([drive.stepMs, () => drive.resize(size[0], size[1])])
			steps.push([drive.stepMs, () => drive.shot("settings-in-window-" + size[0] + "x" + size[1])])
		}
		steps.push([drive.stepMs, () => drive.resize(1280, 800)])
		steps.push([drive.stepMs, () => drive.window.settingsWindow.accept()])
		steps.push([drive.stepMs, () => drive.shot("settings-closed")])
		// Closing the window with the settings open and a change made: the change is dropped.
		steps.push([drive.stepMs, () => drive.window.editSettings()])
		steps.push([drive.stepMs, () => {
			const settings = drive.window.settingsWindow
			settings.setValue(settings.settingRows.find(row => row.key === "continuous_playback"), false)
			console.log("closing check " + JSON.stringify({before: appSettings.value("continuous_playback", "unset")}))
			drive.window.close()
			console.log("closing check " + JSON.stringify({after: appSettings.value("continuous_playback", "unset")}))
		}])
		steps.push([drive.grabMs, () => Qt.quit()])
		return steps
	}
	// The Theme rows: the brightness with the dynamic theme on, turning it off, a fixed brightness, a saved theme,
	// saving the album's colours and choosing them, then Cancel ("theme {...}" lines, the window's five colours and
	// what the rows show). The fade is set to 0 first so each change shows at once.
	function logTheme(name) {
		const settings = drive.window.settingsWindow
		const rowOf = (key) => settings.settingRows.find(row => row.key === key)
		const colors = [Theme.background, Theme.text, Theme.highlight, Theme.accent, Theme.backgroundAccent]
			.map(color => String(color))
		console.log("theme " + JSON.stringify({name: name, colors: colors, dynamic: settings.value(rowOf("artwork_theme_enabled")),
			mode: settings.value(rowOf("artwork_theme_mode")), brightnessShown: settings.comboValue(rowOf("artwork_theme_mode")),
			brightnessOptions: settings.comboOptions("brightness").map(option => option.value),
			savedShown: settings.comboValue(rowOf("selected_color_theme")), saveText: settings.actionText({action: "saveTheme"}),
			themes: Theme.savedThemes.map(theme => theme.name),
			swatches: Object.values(Theme.colorKeys).map(key => String(settings.swatchColor(rowOf(key))))}))
	}
	readonly property var themeSettingSteps: {
		const choose = (key, value) => {
			const settings = drive.window.settingsWindow
			settings.setValue(settings.settingRows.find(row => row.key === key), value)
		}
		return [[drive.settleMs, () => albums.scan(folders.rootPath + "/" + drive.comparedFolder)],
			[drive.settleMs, () => playback.playAlbum(drive.albumInFolder(drive.comparedAlbum), 0)],
			[drive.settleMs, () => drive.window.editSettings()],
			[drive.stepMs, () => { choose("theme_fade_seconds", 0); choose("artwork_theme_enabled", true) }],
			[drive.stepMs, () => drive.logTheme("dynamic-any")],
			[drive.stepMs, () => choose("artwork_theme_mode", "light")],
			[drive.stepMs, () => drive.logTheme("dynamic-light")],
			[drive.stepMs, () => choose("artwork_theme_mode", "dark")],
			[drive.stepMs, () => drive.logTheme("dynamic-dark")],
			[drive.stepMs, () => choose("artwork_theme_enabled", false)],
			[drive.stepMs, () => drive.logTheme("fixed")],
			[drive.stepMs, () => choose("artwork_theme_mode", "dark")],
			[drive.stepMs, () => drive.logTheme("fixed-dark")],
			[drive.stepMs, () => drive.shot("theme-fixed-dark")],
			[drive.stepMs, () => choose("selected_color_theme", "album-drive-default-light")],
			[drive.stepMs, () => drive.logTheme("saved-default-light")],
			[drive.stepMs, () => choose("artwork_theme_enabled", true)],
			[drive.stepMs, () => drive.logTheme("dynamic-again")],
			[drive.stepMs, () => drive.window.settingsWindow.runAction("saveTheme", {})],
			[drive.stepMs, () => drive.logTheme("saved-album")],
			[drive.stepMs, () => choose("selected_color_theme", Theme.savedThemes[2].id)],
			[drive.stepMs, () => drive.logTheme("chose-album-theme")],
			[drive.stepMs, () => drive.shot("theme-album-saved")],
			[drive.stepMs, () => drive.window.settingsWindow.reject()],
			[drive.stepMs, () => console.log("theme after cancel " + JSON.stringify({
				colors: [Theme.background, Theme.text, Theme.highlight, Theme.accent, Theme.backgroundAccent].map(String),
				themes: Theme.savedThemes.map(theme => theme.name),
				keys: ["artwork_theme_enabled", "artwork_theme_mode", "selected_color_theme", "theme_fade_seconds",
					"theme_background_color"].map(key => appSettings.value(key, "unset"))}))],
			[drive.grabMs, () => Qt.quit()]]
	}

	// Escape in the settings (real key presses): wide, it keeps a change and closes them; compact, from a page it goes
	// back to the tabs first ("escape {...}" lines).
	function logEscape(name) {
		const settings = drive.window.settingsWindow
		console.log("escape " + JSON.stringify({name: name, open: settings !== null && settings.visible,
			pageShown: settings !== null ? settings.pageShown : null, compact: settings !== null ? settings.compact : null,
			case_speed: appSettings.value("case_speed", "unset")}))
	}
	// The colour picker (route "colorpicker"), as reference-app/dump_color_picker.py pictures the Python app's: opened
	// on the accent swatch, the hue set to 200, a bad hex text, then the sizes 510 x 590, 420 x 500 and 700 x 760
	// ("dialog parts {...}" and "picker {...}" lines, and pictures). Then what a chosen colour does to the settings:
	// a default theme's colour starts a "(modified)" copy, a second change edits that copy, the marker's colour is
	// only kept, and Cancel drops the copy ("picked {...}" lines).
	readonly property var pickerSizes: [[510, 590], [420, 500], [700, 760]]
	readonly property int pickedHue: 200
	readonly property string badHex: "#12"
	// Tabs pressed in the picker (once round its seven controls and a little), and the field's point pressed (a
	// quarter in from its top left).
	readonly property int pickerTabs: 9
	readonly property real fieldShare: 0.25
	readonly property var pickedColors: ["#3366cc", "#22aa44", "#884422"]
	function logPicker(name) {
		const picker = drive.window.settingsWindow.colorPicker
		const values = {}
		for (const key of ["hue", "red", "green", "blue"])
			values[key] = drive.findNamed(picker.contentItem, "value-" + key).text
		console.log("picker " + JSON.stringify({name: name, color: picker.hexName(picker.chosen), hue: picker.hue,
			values: values, hex: drive.findNamed(picker.contentItem, "hex").text, accept: picker.hexValid,
			scroll: [picker.scroll, picker.scrollMaximum]}))
	}
	function logPicked(name) {
		const settings = drive.window.settingsWindow
		const rowOf = (key) => settings.settingRows.find(row => row.key === key)
		console.log("picked " + JSON.stringify({name: name, themes: Theme.savedThemes.map(theme => [theme.name,
			theme.colors.theme_accent_color, theme.colors.theme_text_color]),
			chosen: settings.value(rowOf("selected_color_theme")), shown: settings.comboValue(rowOf("selected_color_theme")),
			dynamic: settings.value(rowOf("artwork_theme_enabled")),
			swatches: ["theme_accent_color", "theme_text_color", "marker_text_color"].map(key =>
				String(settings.swatchColor(rowOf(key)))),
			windowAccent: String(Theme.highlight)}))
	}
	function pickWith(key, color) {
		const settings = drive.window.settingsWindow
		settings.chooseColor(settings.settingRows.find(row => row.key === key))
		const picker = settings.colorPicker
		drive.findNamed(picker.contentItem, "hex").text = color
		picker.editHex(color)
		picker.use()
	}
	readonly property var colorPickerSteps: {
		const picker = () => drive.window.settingsWindow.colorPicker
		const settingsAccent = () => { const settings = drive.window.settingsWindow
			return String(settings.swatchValue(settings.settingRows.find(row => row.key === "theme_accent_color"))) }
		// First the Style tab with the dynamic theme on: the saved themes' dropdown is disabled (darker).
		const styleRow = (key) => drive.window.settingsWindow.settingRows.find(row => row.key === key)
		const steps = [[drive.settleMs, () => drive.window.editSettings()],
			[drive.stepMs, () => { drive.window.settingsWindow.currentTab = 1
				drive.window.settingsWindow.setValue(styleRow("artwork_theme_enabled"), true) }],
			[drive.stepMs, () => drive.shot("disabled-dropdown")],
			[drive.grabMs, () => drive.window.settingsWindow.setValue(styleRow("artwork_theme_enabled"), false)],
			[drive.stepMs, () => { const settings = drive.window.settingsWindow
				settings.chooseColor(settings.settingRows.find(row => row.key === "theme_accent_color")) }],
			[drive.stepMs, () => { drive.dialogShot(picker(), "picker"); drive.logPicker("picker") }],
			[drive.grabMs, () => picker().changeChannel("hue", drive.pickedHue)],
			[drive.stepMs, () => { drive.dialogShot(picker(), "picker-hue"); drive.logPicker("picker-hue") }],
			[drive.grabMs, () => { drive.findNamed(picker().contentItem, "hex").text = drive.badHex
				picker().editHex(drive.badHex) }],
			[drive.stepMs, () => { drive.dialogShot(picker(), "picker-badhex"); drive.logPicker("picker-badhex") }]]
		for (const size of drive.pickerSizes) {
			const name = "picker-" + size[0] + "x" + size[1]
			steps.push([drive.grabMs, () => { picker().width = size[0]; picker().height = size[1] }])
			steps.push([drive.stepMs, () => { drive.dialogShot(picker(), name); drive.logPicker(name) }])
		}
		// The keys in the picker's own window: Tab round its controls (with the settings' trap open behind it), Right
		// on the hue slider, then a press in the field and Escape.
		const pickerKey = (key, modifiers) => KeyPresses.press(picker(), key, modifiers ?? 0)
		const logPickerFocus = (name) => console.log("picker focus " + JSON.stringify({name: name,
			focus: drive.describeFocus(picker().activeFocusItem),
			named: picker().activeFocusItem?.objectName ?? "", byKeys: KeyboardFocus.byKeys}))
		steps.push([drive.grabMs, () => picker().requestActivate()])
		for (let press = 0; press < drive.pickerTabs; ++press)
			steps.push([drive.grabMs, () => pickerKey(Qt.Key_Tab)], [drive.grabMs, () => logPickerFocus("tab")])
		steps.push([drive.grabMs, () => pickerKey(Qt.Key_Backtab, Qt.ShiftModifier)],
			[drive.grabMs, () => logPickerFocus("backtab")])
		// Nine Tabs and a Backtab from no control: eight on round seven, the hue slider; then Right twice.
		steps.push([drive.grabMs, () => logPickerFocus("at hue")],
			[drive.grabMs, () => pickerKey(Qt.Key_Right)], [drive.grabMs, () => pickerKey(Qt.Key_Right)],
			[drive.grabMs, () => drive.logPicker("hue right twice")],
			[drive.grabMs, () => { const field = drive.findNamed(picker().contentItem, "field")
				field.choose(field.area.x + field.area.width * drive.fieldShare,
					field.area.y + field.area.height * drive.fieldShare) }],
			[drive.grabMs, () => drive.logPicker("field quarter")],
			[drive.grabMs, () => pickerKey(Qt.Key_Escape)],
			[drive.stepMs, () => console.log("picker after escape " + JSON.stringify({
				open: drive.window.settingsWindow.colorPicker !== null,
				accent: settingsAccent()}))])
		steps.push([drive.stepMs, () => drive.logPicked("before")],
			[0, () => drive.pickWith("theme_accent_color", drive.pickedColors[0])],
			[drive.stepMs, () => drive.logPicked("modified-default")],
			[0, () => drive.pickWith("theme_text_color", drive.pickedColors[1])],
			[drive.stepMs, () => drive.logPicked("edited-copy")],
			[0, () => drive.pickWith("marker_text_color", drive.pickedColors[2])],
			[drive.stepMs, () => drive.logPicked("marker")],
			[drive.stepMs, () => drive.shot("picked-settings")],
			[0, () => drive.window.settingsWindow.reject()],
			[drive.stepMs, () => console.log("picked after cancel " + JSON.stringify({
				themes: Theme.savedThemes.map(theme => theme.name), accent: String(Theme.highlight),
				keys: ["selected_color_theme", "theme_accent_color", "theme_text_color", "marker_text_color",
					"saved_color_themes"].map(key => appSettings.value(key, "unset"))}))],
			[drive.grabMs, () => Qt.quit()])
		return steps
	}
	readonly property var settingsEscapeSteps: {
		const change = () => {
			const settings = drive.window.settingsWindow
			settings.setValue(settings.settingRows.find(row => row.key === "case_speed"), 150)
		}
		return [[drive.settleMs, () => drive.window.editSettings()],
			[drive.stepMs, () => { change(); drive.logEscape("changed") }],
			[drive.stepMs, () => { drive.pressKey(Qt.Key_Escape); drive.logEscape("escape-wide") }],
			[drive.stepMs, () => drive.resize(480, 800)],
			[drive.stepMs, () => drive.window.editSettings()],
			[drive.stepMs, () => { drive.window.settingsWindow.pageShown = true; drive.logEscape("compact-page") }],
			[drive.stepMs, () => { drive.pressKey(Qt.Key_Escape); drive.logEscape("escape-page") }],
			[drive.stepMs, () => drive.shot("escape-compact-list")],
			[drive.stepMs, () => { drive.pressKey(Qt.Key_Escape); drive.logEscape("escape-list") }],
			[drive.stepMs, () => { drive.pressKey(Qt.Key_Escape); drive.logEscape("escape-main") }],
			[drive.grabMs, () => Qt.quit()]]
	}

	// The Font setting: the Style tab with a bundled handwriting font, a system font, and back to the default
	// ("font {...}" lines and pictures).
	readonly property var fontChoiceSteps: {
		const choose = (value) => {
			const settings = drive.window.settingsWindow
			settings.setValue(settings.settingRows.find(row => row.key === "ui_font"), value)
		}
		const report = (name) => {
			const options = drive.window.settingsWindow.comboOptions("fonts")
			console.log("font " + JSON.stringify({name: name, family: Theme.fontFamily, options: options.length,
				first: options.slice(0, 5).map(option => option.value)}))
			drive.shot("font-" + name)
		}
		return [[drive.settleMs, () => albums.scan(folders.rootPath + "/" + drive.comparedFolder)],
			[drive.settleMs, () => drive.window.editSettings()],
			[drive.stepMs, () => { drive.window.settingsWindow.currentTab = 1 }],
			[drive.stepMs, () => report("default")],
			[drive.stepMs, () => choose("handwriting/AlbumMarker01-Regular.ttf")],
			[drive.stepMs, () => report("marker")],
			[drive.stepMs, () => choose("system:DejaVu Sans")],
			[drive.stepMs, () => report("system")],
			[drive.stepMs, () => choose("system:No Such Font")],
			[drive.stepMs, () => report("missing")],
			[drive.stepMs, () => choose("AlbumRound-Bold.ttf")],
			[drive.stepMs, () => report("back")],
			[drive.grabMs, () => Qt.quit()]]
	}

	// Keyboard focus by real key presses (KeyPresses): Tab round the main window, the keys of the dropdown and the
	// slider, a press taking the underline away, then Tab and Backtab in the settings, which keep it inside the page
	// ("focus {...}" lines and pictures).
	function describeFocus(item) {
		if (item === null)
			return "none"
		const name = String(item).split("(")[0].split("_QML")[0]
		const label = item.text !== undefined && item.text !== "" ? item.text
			: item.iconName !== undefined && item.iconName !== "" ? item.iconName
			: item.currentText !== undefined ? item.currentText : ""
		return name + (item.objectName ? "#" + item.objectName : "") + (label !== "" ? " '" + label + "'" : "")
	}
	function logFocus(name) {
		const w = drive.window
		const focused = w.activeFocusItem
		const settings = w.settingsWindow
		console.log("focus " + JSON.stringify({name: name, item: drive.describeFocus(focused), byKeys: KeyboardFocus.byKeys,
			insideSettings: settings !== null && focused !== null ? KeyboardFocus.inside(settings, focused) : null,
			sort: appSettings.albumSort, volume: Math.round(Math.sqrt(playback.volume) * 100)}))
	}
	function pressKey(key, modifiers) {
		KeyPresses.press(drive.window, key, modifiers ?? 0)
	}
	readonly property int focusTabsInMain: 12
	// Where the album grid's menu is opened from, this far into the grid.
	readonly property int menuPointInset: 40
	readonly property int focusTabsInSettings: 40
	readonly property var keyboardFocusSteps: {
		const steps = [[drive.settleMs, () => albums.scan(folders.rootPath + "/" + drive.comparedFolder)],
			[drive.settleMs, () => playback.playAlbum(drive.albumInFolder(drive.comparedAlbum), 0)],
			[drive.stepMs, () => drive.logFocus("start")]]
		// The folder tree's keys, from the first Tab (which reaches the tree first).
		steps.push([drive.stepMs, () => drive.pressKey(Qt.Key_Tab)])
		const treeKeys = [["down", Qt.Key_Down], ["down", Qt.Key_Down], ["right", Qt.Key_Right], ["right", Qt.Key_Right],
			["down", Qt.Key_Down], ["left", Qt.Key_Left], ["left", Qt.Key_Left], ["end", Qt.Key_End], ["home", Qt.Key_Home]]
		for (const [name, key] of treeKeys)
			steps.push([drive.stepMs, () => {
				drive.pressKey(key)
				console.log("tree key " + JSON.stringify({key: name, folder: albums.folder.split("/Music")[1] ?? albums.folder,
					focus: drive.describeFocus(drive.window.activeFocusItem)}))
			}])
		steps.push([drive.stepMs, () => drive.shot("focus-tree-keys")])
		steps.push([drive.stepMs, () => drive.window.activeFocusItem.focus = false])
		for (let index = 0; index < drive.focusTabsInMain; ++index)
			steps.push([drive.stepMs, () => {
				drive.pressKey(Qt.Key_Tab)
				drive.logFocus("tab-" + index)
				drive.shot("focus-tab-" + index)
			}])
		steps.push([drive.stepMs, () => {
			drive.pressKey(Qt.Key_Backtab, Qt.ShiftModifier)
			drive.logFocus("backtab")
		}])
		// The sort order in the album grid's menu (user's design: a row that opens its options at the side). From
		// the row, Right opens them with the chosen one's box focused; Space on Oldest chooses it and closes the
		// menu. Again: Return opens them, Down, Return chooses Newest. Again: Right, then Left goes back to the row
		// with the options shut; then Escape closes the menu.
		const menu = () => drive.window.contextMenuItem
		const openMenu = () => drive.window.showAlbumMenu(Qt.point(drive.window.albumGridItem.x + drive.menuPointInset,
			drive.window.albumGridItem.y + drive.menuPointInset), -1)
		const focusSortRow = () => {
			KeyboardFocus.byKeys = true
			drive.findNamed(menu(), "sortRow").forceActiveFocus(Qt.TabFocusReason)
		}
		const logSortMenu = (name) => {
			drive.logFocus(name)
			console.log("sort menu " + JSON.stringify({name: name, open: menu().visible, options: menu().sortMenuOpen,
				sort: appSettings.albumSort}))
		}
		steps.push([drive.stepMs, () => {
			openMenu()
			focusSortRow()
			drive.pressKey(Qt.Key_Right)
			logSortMenu("sort-right")
			drive.shot("focus-sort-open")
		}])
		steps.push([drive.stepMs, () => {
			KeyboardFocus.byKeys = true
			drive.findNamed(menu(), "sortBox-oldest").forceActiveFocus(Qt.TabFocusReason)
			drive.pressKey(Qt.Key_Space)
			logSortMenu("sort-oldest")
		}])
		steps.push([drive.stepMs, () => {
			openMenu()
			focusSortRow()
			drive.pressKey(Qt.Key_Return)
			drive.pressKey(Qt.Key_Down)
			logSortMenu("sort-down")
			drive.pressKey(Qt.Key_Return)
			logSortMenu("sort-newest")
		}])
		steps.push([drive.stepMs, () => {
			openMenu()
			focusSortRow()
			drive.pressKey(Qt.Key_Right)
			drive.pressKey(Qt.Key_Left)
			logSortMenu("sort-left")
		}])
		steps.push([drive.grabMs, () => {
			drive.pressKey(Qt.Key_Escape)
			drive.logFocus("after-escape")
			console.log("menu after escape " + JSON.stringify({open: drive.window.contextMenuItem.visible,
				sort: appSettings.albumSort}))
			drive.shot("focus-after-menu")
		}])
		// A press with the pointer takes the underline away.
		steps.push([drive.stepMs, () => {
			KeyboardFocus.press(drive.window.activeFocusItem)
			drive.logFocus("pointer-press")
			drive.shot("focus-pointer-press")
		}])
		steps.push([drive.stepMs, () => drive.window.editSettings()])
		steps.push([drive.stepMs, () => drive.logFocus("settings-open")])
		for (let index = 0; index < drive.focusTabsInSettings; ++index)
			steps.push([drive.stepMs / 2, () => {
				drive.pressKey(Qt.Key_Tab)
				drive.logFocus("settings-tab-" + index)
				if (index < 16)
					drive.shot("focus-settings-tab-" + index)
			}])
		for (let index = 0; index < 3; ++index)
			steps.push([drive.stepMs / 2, () => {
				drive.pressKey(Qt.Key_Backtab, Qt.ShiftModifier)
				drive.logFocus("settings-backtab-" + index)
			}])
		steps.push([drive.stepMs, () => drive.window.settingsWindow.reject()])
		steps.push([drive.stepMs, () => drive.logFocus("settings-closed")])
		steps.push([drive.stepMs, () => {
			drive.pressKey(Qt.Key_Tab)
			drive.logFocus("tab-after-settings")
		}])
		steps.push([drive.grabMs, () => Qt.quit()])
		return steps
	}

	// The sidebar's width and now playing's height, as their handles set them ("resizing {...}"): the sidebar wider,
	// now playing dragged smaller, let go (it stays, or glides shut when its case is small), flicked open; then the
	// same in the compact layout.
	function logResizing(name) {
		const w = drive.window
		const playing = w.nowPlayingItem
		console.log("resizing " + JSON.stringify({name: name, size: [w.width, w.height], compact: w.compact,
			sidebar: w.sidebarPane.width, nowPlaying: playing.height, cover: playing.coverHeight,
			caseHeight: playing.cover.caseRect.height, limits: w.nowPlayingLimits()}))
		drive.shot("resizing-" + name)
	}
	readonly property var resizingSteps: [
		[drive.settleMs, () => albums.scan(folders.rootPath + "/" + drive.comparedFolder)],
		[drive.settleMs, () => playback.playAlbum(drive.albumInFolder(drive.comparedAlbum), 0)],
		[drive.stepMs, () => drive.logResizing("start")],
		[drive.grabMs, () => { drive.window.chosenSidebarWidth = 400 }],
		[drive.stepMs, () => drive.logResizing("sidebar-400")],
		[drive.grabMs, () => drive.window.dragNowPlaying(120)],
		[drive.grabMs, () => drive.window.settleNowPlaying(0)],
		[drive.stepMs, () => drive.logResizing("dragged-down-120")],
		[drive.grabMs, () => drive.window.dragNowPlaying(160)],
		[drive.grabMs, () => drive.window.settleNowPlaying(0)],
		[drive.stepMs, () => drive.logResizing("small-let-go")],
		[drive.grabMs, () => drive.window.settleNowPlaying(-1200)],
		[drive.stepMs, () => drive.logResizing("flicked-open")],
		[drive.grabMs, () => { drive.window.chosenSidebarWidth = drive.window.defaultSidebarWidth }],
		[drive.grabMs, () => drive.resize(480, 800)],
		[drive.stepMs, () => drive.window.showCompactBrowser()],
		[drive.stepMs, () => drive.logResizing("compact-start")],
		[drive.grabMs, () => drive.window.dragNowPlaying(80)],
		[drive.grabMs, () => drive.window.settleNowPlaying(0)],
		[drive.stepMs, () => drive.logResizing("compact-dragged-80")],
		[drive.grabMs, () => drive.window.settleNowPlaying(1200)],
		[drive.stepMs, () => drive.logResizing("compact-flicked-shut")],
		[drive.grabMs, () => Qt.quit()]]
	// The main window with nothing playing, at a few sizes: the folder list's well and the albums' area should end
	// on the same line ("nothing playing {...}").
	readonly property var nothingPlayingSizes: [[1280, 800], [1000, 700], [800, 900]]
	readonly property var nothingPlayingSteps: {
		const steps = [[drive.settleMs, () => {}]]
		for (const size of drive.nothingPlayingSizes) {
			steps.push([drive.stepMs, () => drive.resize(size[0], size[1])])
			steps.push([drive.stepMs, () => {
				const tree = drive.window.folderTreeItem
				const grid = drive.window.albumGridItem
				console.log("nothing playing " + JSON.stringify({size: size,
					treeWellBottom: tree.y + tree.shapes.well.y + tree.shapes.well.height,
					gridBottom: grid.y + grid.height, grid: [grid.x, grid.width],
					header: [drive.window.albumHeaderItem?.x, drive.window.albumHeaderItem?.width]}))
				drive.shot("nothing-playing-" + size[0] + "x" + size[1])
			}])
		}
		steps.push([drive.grabMs, () => Qt.quit()])
		return steps
	}
	// How long the settings window takes to change tab: the openTab call itself and until the next frame is shown,
	// over every tab twice, logged as "tab timing {...}".
	readonly property int tabTimingRounds: 2
	readonly property var tabTimingSteps: {
		const steps = [[drive.settleMs, () => drive.window.editSettings()]]
		for (let round = 0; round < drive.tabTimingRounds; ++round)
			for (let index = 0; index < drive.settingsTabCount; ++index)
				steps.push([drive.stepMs, () => {
					const settings = drive.window.settingsWindow
					const started = Date.now()
					settings.openTab(index)
					const called = Date.now()
					const report = () => {
						settings.frameSwapped.disconnect(report)
						console.log("tab timing " + JSON.stringify({round: round, tab: index, callMs: called - started,
							frameMs: Date.now() - started}))
					}
					settings.frameSwapped.connect(report)
				}])
		// Then the window resized a step at a time, on the Style tab and with the search filtering.
		const resizeWidths = [1100, 1000, 900, 800, 1040]
		const resizeRun = (name) => {
			for (const width of resizeWidths)
				steps.push([drive.stepMs, () => {
					const settings = drive.window.settingsWindow
					const started = Date.now()
					drive.window.width = width
					const report = () => {
						settings.frameSwapped.disconnect(report)
						console.log("resize timing " + JSON.stringify({run: name, width: width, frameMs: Date.now() - started}))
					}
					settings.frameSwapped.connect(report)
				}])
		}
		steps.push([drive.stepMs, () => drive.window.settingsWindow.openTab(1)])
		resizeRun("style")
		// Typing in the search: one letter at a time.
		const typed = "thick"
		for (let length = 1; length <= typed.length; ++length)
			steps.push([drive.stepMs, () => {
				const settings = drive.window.settingsWindow
				const started = Date.now()
				settings.settingsFilter = typed.slice(0, length)
				const report = () => {
					settings.frameSwapped.disconnect(report)
					console.log("filter timing " + JSON.stringify({text: typed.slice(0, length), frameMs: Date.now() - started}))
				}
				settings.frameSwapped.connect(report)
			}])
		steps.push([drive.stepMs, () => { drive.window.settingsWindow.settingsFilter = "" }])
		steps.push([drive.grabMs, () => Qt.quit()])
		return steps
	}
	readonly property var settingsTabSteps: {
		const steps = [[drive.settleMs, () => drive.window.editSettings()]]
		for (let index = 0; index < drive.settingsTabCount; ++index) {
			steps.push([drive.grabMs, () => drive.window.settingsWindow.openTab(index)])
			steps.push([drive.stepMs, () => {
				const settings = drive.window.settingsWindow
				console.log("settings text sizes", JSON.stringify({shared: settings.buttonTextSize,
					fitted: settings.fittedTextSize, tabs: settings.tabsFittedSize}))
				drive.dialogShot(settings, "tab" + index)
				settings.pageFormItem.grabToImage(result => {
					result.saveToFile(drive.folder + "/tab" + index + "-page.png")
					console.log("shot", "tab" + index + "-page")
				})
			}])
		}
		// Values: a slider, a check box and a combo changed, then Cancel (they go back), then changed and OK (kept).
		const find = (key) => drive.window.settingsWindow.settingRows.find(row => row.key === key)
		const change = () => {
			const settings = drive.window.settingsWindow
			settings.setSliderPosition(find("case_speed"), 150)
			settings.setValue(find("continuous_playback"), false)
			settings.setValue(find("artwork_theme_mode"), "dark")
		}
		const report = (name) => console.log("settings values " + JSON.stringify({name: name,
			case_speed: appSettings.value("case_speed", "unset"),
			continuous_playback: appSettings.value("continuous_playback", "unset"),
			artwork_theme_mode: appSettings.value("artwork_theme_mode", "unset")}))
		steps.push([drive.stepMs, () => report("before")])
		steps.push([drive.stepMs, () => { change(); report("changed") }])
		steps.push([drive.stepMs, () => drive.window.settingsWindow.reject()])
		steps.push([drive.stepMs, () => { report("after cancel"); drive.window.editSettings() }])
		steps.push([drive.stepMs, () => { change(); drive.window.settingsWindow.accept() }])
		steps.push([drive.stepMs, () => report("after ok")])
		steps.push([drive.grabMs, () => Qt.quit()])
		return steps
	}
	// The style settings applied live (route "stylesettings", only with a copy of the config: it saves them): the
	// main window with an album open at the defaults, then with each group changed, then back at the defaults. It
	// opens the library's root, so run it with --music on the compared folder, as the Python probe's browser root.
	readonly property var styleChanges: [
		{name: "flat-round", values: {ui_thickness: 0, corner_roundness: 100}},
		{name: "square", values: {corner_roundness: 0}},
		{name: "thick", values: {ui_thickness: 300}},
		{name: "text-large", values: {main_font_size: 20, button_font_scale: 125, folder_font_scale: 125,
			track_list_font_scale: 125, logo_font_scale: 125}},
		{name: "spacing", values: {folder_vertical_spacing: 20, track_list_vertical_spacing: 10,
			album_horizontal_spacing: 40, album_vertical_spacing: 40}}]
	readonly property var styleKeys: ["ui_thickness", "corner_roundness", "main_font_size", "button_font_scale",
		"folder_font_scale", "track_list_font_scale", "logo_font_scale", "folder_vertical_spacing",
		"track_list_vertical_spacing", "album_horizontal_spacing", "album_vertical_spacing"]
	readonly property var styleSettingSteps: {
		const clear = () => { for (const key of drive.styleKeys) appSettings.remove(key) }
		const steps = [[drive.settleMs, () => {
			clear()
			drive.window.openFolder(folders.rootPath)
		}], [drive.settleMs, () => drive.window.openAlbum(drive.albumInFolder(drive.comparedAlbum.split("/").pop()))],
			[drive.settleMs, () => drive.shot("style-default")]]
		for (const change of drive.styleChanges) {
			steps.push([drive.grabMs, () => {
				clear()
				for (const key in change.values)
					appSettings.setValue(key, change.values[key])
			}])
			steps.push([drive.settleMs, () => drive.shot("style-" + change.name)])
		}
		steps.push([drive.grabMs, () => clear()])
		steps.push([drive.settleMs, () => drive.shot("style-default-again")])
		steps.push([drive.grabMs, () => Qt.quit()])
		return steps
	}
	// The button size setting applied live (route "buttonsizes", only with a copy of the config: it saves it), at
	// the sizes dump_button_size.py shows: the main window's controls in the window ("button size main {...}") and
	// a picture, then the settings window's General and Style tabs (their parts and pictures), closed again.
	readonly property var comparedButtonSizes: [20, 44, 72]
	readonly property var comparedSettingsTabs: [0, 1]
	function windowRect(item) {
		const corner = item.mapToItem(null, 0, 0)
		return [Math.round(corner.x), Math.round(corner.y), item.width, item.height]
	}
	readonly property var buttonSizeSteps: {
		const steps = [[drive.settleMs, () => drive.window.openFolder(folders.rootPath)]]
		for (const size of drive.comparedButtonSizes) {
			steps.push([drive.grabMs, () => appSettings.setValue("button_size", size)])
			steps.push([drive.settleMs, () => {
				const main = drive.window
				const transport = main.transportItem
				const header = main.albumHeaderItem
				console.log("button size main " + JSON.stringify({size: size,
					play: drive.windowRect(transport.playItem), previous: drive.windowRect(transport.previousItem),
					next: drive.windowRect(transport.nextItem), seek: drive.windowRect(transport.timelineItem),
					album_header: drive.windowRect(header),
					settings_button: drive.windowRect(main.settingsButtonItem),
					title_bar_height: main.framedTitleHeight, grid: drive.windowRect(main.albumGridItem),
					seek_groove: transport.grooveHeight}))
				drive.shot("main-" + size)
			}])
			steps.push([drive.grabMs, () => drive.window.editSettings()])
			for (const tab of drive.comparedSettingsTabs) {
				steps.push([drive.grabMs, () => drive.window.settingsWindow.openTab(tab)])
				steps.push([drive.stepMs, () => drive.dialogShot(drive.window.settingsWindow,
					"settings-" + size + "-tab" + tab)])
			}
			steps.push([drive.grabMs, () => drive.window.settingsWindow.reject()])
		}
		steps.push([drive.grabMs, () => Qt.quit()])
		return steps
	}
	// The settings window's layouts (route "settingslayout", only with a copy of the config: it saves), as
	// dump_settings_layout.py shows them: each case's button size, window size and settings, then tabs 0 and 1 and the
	// tab list scrolled to its end, logged ("settings layout {...}") and pictured.
	readonly property var settingsLayoutCases: [
		{name: "wide72", values: {button_size: 72}, size: [1040, 680]},
		{name: "narrow44sp", values: {button_size: 44, settings_vertical_spacing: 10}, size: [900, 680]},
		{name: "w44-900", values: {button_size: 44}, size: [900, 680]},
		{name: "w72-1200", values: {button_size: 72}, size: [1200, 680]},
		{name: "compact44", values: {button_size: 44}, size: [560, 680]},
		{name: "w20-600", values: {button_size: 20}, size: [600, 680]},
		{name: "compact72", values: {button_size: 72}, size: [700, 680]}]
	readonly property var settingsLayoutKeys: ["button_size", "settings_vertical_spacing"]
	function logSettingsLayout(caseName, shot) {
		const settings = drive.window.settingsWindow
		const form = settings.pageFormItem
		const rows = form.layout.items.map(item => {
			if (item.type !== "row" || item.row.kind === "text")
				return {type: item.type, top: item.top, height: item.height}
			const row = item.row
			const fieldTop = item.top + form.fieldTop(row)
			const fieldHeight = form.fieldRowHeight(row)
			// As Python reports them: a button, or a combo without a reset button, is its own widget (at most
			// CONTROL_MAX_WIDTH); the rest are the field's row. Wide, the label's box is centred on the control.
			const ownWidget = row.kind === "button" || row.kind === "note" || (row.kind === "combo" && !row.resettable)
			const controlHeight = form.fieldHeight(row)
			const controlTop = fieldTop + Math.floor((fieldHeight - controlHeight) / 2)
			const labelTop = form.narrow ? item.top : form.labelBoxTop(row, item.top)
			return {type: row.kind, label: form.labelText(row), top: item.top, height: item.height,
				labelRect: [form.labelLeft, labelTop, form.labelWidth,
					form.narrow ? form.labelHeight(row) : form.labelBoxHeight],
				fieldRect: [form.fieldLeft, ownWidget ? controlTop : fieldTop,
					ownWidget ? Math.min(form.controlMaxWidth, form.fieldColumn) : form.fieldColumn,
					ownWidget ? controlHeight : fieldHeight]}
		})
		const tabs = []
		for (let index = 0; index < settings.tabs.length; ++index) {
			const button = drive.findNamed(settings.contentItem, "tab-" + settings.tabs[index].title)
			tabs.push([settings.tabs[index].title, drive.windowRect(button)])
		}
		const shownRect = (name) => {
			const item = drive.findNamed(settings.contentItem, name)
			return item !== null && item.visible ? drive.windowRect(item) : null
		}
		console.log("settings layout " + JSON.stringify({case: caseName, shot: shot, dialog: [settings.width,
			settings.height], narrow: settings.narrow, compact: settings.compact, listAlone: settings.listAlone,
			back: shownRect("back"), actions: [["Cancel", shownRect("cancel")], ["OK", shownRect("ok")]],
			pageStripBar: shownRect("pageScrollBar"), restoreText: settings.restoreText, wideNeed: settings.wideLayoutWidth,
			labelColumn: settings.labelColumnWidth, tabsOverflow: settings.tabsOverflow,
			tabView: drive.windowRect(drive.findNamed(settings.contentItem, "tabView")),
			tabBar: [0, settings.tabScrollMaximum, settings.tabViewHeight, settings.scrollStep, settings.tabScroll],
			tabStripBar: settings.tabsOverflow ? drive.windowRect(drive.findNamed(settings.contentItem, "tabScrollBar"))
				: null, tabButtons: tabs, area: [settings.page.x, settings.page.y, settings.page.width,
			settings.page.height], pageHeight: form.implicitHeight, margins: [form.sideMargin, form.margin],
			rows: rows}))
		drive.dialogShot(settings, "layout-" + caseName + "-" + shot)
	}
	function findNamed(item, name) {
		if (item.objectName === name)
			return item
		for (const child of item.children) {
			const found = drive.findNamed(child, name)
			if (found !== null)
				return found
		}
		return null
	}
	readonly property var settingsLayoutSteps: {
		const steps = []
		for (const layoutCase of drive.settingsLayoutCases) {
			steps.push([drive.grabMs, () => {
				for (const key of drive.settingsLayoutKeys)
					appSettings.remove(key)
				for (const key in layoutCase.values)
					appSettings.setValue(key, layoutCase.values[key])
				drive.window.editSettings()
			}])
			steps.push([drive.stepMs, () => {
				// The settings fill the main window now.
				drive.resize(layoutCase.size[0], layoutCase.size[1])
			}])
			steps.push([drive.grabMs, () => drive.logSettingsLayout(layoutCase.name, "list")])
			for (const tab of [0, 1]) {
				steps.push([drive.grabMs, () => drive.window.settingsWindow.openTab(tab)])
				steps.push([drive.stepMs, () => drive.logSettingsLayout(layoutCase.name, "tab" + tab)])
			}
			steps.push([drive.grabMs, () => {
				const settings = drive.window.settingsWindow
				settings.scrollTabsTo(settings.tabScrollMaximum)
			}])
			steps.push([drive.stepMs, () => drive.logSettingsLayout(layoutCase.name, "tabs-end")])
			steps.push([drive.grabMs, () => drive.window.settingsWindow.reject()])
		}
		steps.push([drive.grabMs, () => {
			for (const key of drive.settingsLayoutKeys)
				appSettings.remove(key)
			Qt.quit()
		}])
		return steps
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

	// The metadata editor (route "editor"), as reference-app/dump_editor.py pictures the Python app's: Copper Gardens'
	// editor on each tab, the tag dialog for its first tag, then its first track's editor on Fields and All tags; each
	// window's named parts logged and pictured. Nothing is saved.
	// Route "editorsavemp3" saves the root folder's MP3 album instead, whose files carry ID3 tags and covers.
	readonly property bool savesMp3: driveRoute === "editorsavemp3"
	readonly property string editedAlbumTitle: drive.savesMp3 ? "Happy Birthday" : "Copper Gardens"
	// The MP3 route replaces the covers with this picture instead of removing them (the scanner prefers embedded
	// covers, so the album's case must change): a JPG or PNG put beside the scratch copy's music folder.
	readonly property string testCoverPath: folders.rootPath + "/../test-cover.png"
	readonly property string editedFolder: drive.savesMp3 ? folders.rootPath : folders.rootPath + "/" + drive.comparedFolder
	readonly property int editorLoadMs: 1500
	function editedAlbum() {
		for (let row = 0; row < albums.count; ++row)
			if (albums.album(row).title === drive.editedAlbumTitle)
				return albums.album(row)
		return null
	}
	function editorShot(name) {
		const editor = drive.window.metadataEditor
		console.log("editor " + JSON.stringify({name: name, status: editor.session.status, loaded: editor.session.loaded,
			canSave: editor.session.canSave, tags: editor.session.tagRows, fields: editor.session.fieldRows.map(
				row => [row.id, row.value, row.mixed])}))
		drive.dialogShot(editor, name)
	}
	readonly property var editorSteps: [
		[drive.settleMs, () => drive.window.openFolder(folders.rootPath + "/" + drive.comparedFolder)],
		[drive.settleMs, () => drive.window.openMetadataEditor(drive.editedAlbum(), -1)],
		[drive.editorLoadMs, () => drive.editorShot("editor-fields")],
		[drive.grabMs, () => drive.window.metadataEditor.tabs.currentIndex = 1],
		[drive.stepMs, () => drive.editorShot("editor-artwork")],
		[drive.grabMs, () => drive.window.metadataEditor.tabs.currentIndex = 2],
		[drive.stepMs, () => drive.editorShot("editor-tags")],
		[drive.grabMs, () => drive.window.metadataEditor.editTag(drive.window.metadataEditor.session.tagRows[0].key)],
		[drive.stepMs, () => drive.dialogShot(drive.window.metadataEditor.tagDialog, "tag-dialog")],
		[drive.grabMs, () => drive.window.metadataEditor.tagDialog.reject()],
		[drive.grabMs, () => drive.window.metadataEditor.close()],
		[drive.stepMs, () => drive.window.openMetadataEditor(drive.editedAlbum(), 0)],
		[drive.editorLoadMs, () => drive.editorShot("track-fields")],
		[drive.grabMs, () => drive.window.metadataEditor.tabs.currentIndex = 2],
		[drive.stepMs, () => drive.editorShot("track-tags")],
		[drive.grabMs, () => drive.window.metadataEditor.close()],
		[drive.stepMs, () => Qt.quit()],
	]
	// Saving (route "editorsave", only on a copy of the music: run with --music on a scratch copy): the first track's
	// title changed and a custom tag added, then the whole album's genre and its cover removed; after each save the
	// albums read again are logged, and the files are read back by the editor.
	readonly property string savedTitle: "Late Train (edited)"
	readonly property string savedGenre: "Drive Test Genre"
	readonly property string customTag: "DRIVETEST"
	function logRefresh(name) {
		const album = drive.editedAlbum()
		console.log("refreshed " + JSON.stringify({name: name, album: album === null ? null : {title: album.title,
			artwork: album.artworkUrl, tracks: album.tracks.map(track => track.title)},
			playing: playback.album.title, playingTrack: playback.trackTitle}))
	}
	readonly property var editorSaveSteps: [
		[drive.settleMs, () => drive.window.openFolder(drive.editedFolder)],
		[drive.settleMs, () => playback.playAlbum(drive.editedAlbum(), 0)],
		[drive.stepMs, () => drive.shot("save-grid-before")],
		[drive.grabMs, () => drive.window.openMetadataEditor(drive.editedAlbum(), 0)],
		[drive.editorLoadMs, () => {
			const session = drive.window.metadataEditor.session
			session.setField("title", drive.savedTitle)
			session.applyTag("", drive.customTag, JSON.stringify(["one", "", "three"]))
			drive.editorShot("save-1-before")
			session.save()
		}],
		[drive.editorLoadMs, () => drive.logRefresh("after-track-save")],
		[drive.stepMs, () => drive.window.openMetadataEditor(drive.editedAlbum(), 0)],
		[drive.editorLoadMs, () => drive.editorShot("save-2-reopened")],
		[drive.grabMs, () => drive.window.metadataEditor.close()],
		[drive.stepMs, () => drive.window.openMetadataEditor(drive.editedAlbum(), -1)],
		[drive.editorLoadMs, () => {
			const session = drive.window.metadataEditor.session
			session.setField("genre", drive.savedGenre)
			if (drive.savesMp3)
				session.chooseArtwork(drive.testCoverPath)
			else
				session.removeArtwork()
			drive.editorShot("save-3-album-before")
			session.save()
		}],
		[drive.editorLoadMs, () => drive.logRefresh("after-album-save")],
		[drive.stepMs, () => drive.shot("save-grid-after")],
		[drive.stepMs, () => drive.window.openMetadataEditor(drive.editedAlbum(), -1)],
		[drive.editorLoadMs, () => drive.editorShot("save-4-album-reopened")],
		[drive.grabMs, () => drive.window.metadataEditor.close()],
		[drive.stepMs, () => Qt.quit()],
	]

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
