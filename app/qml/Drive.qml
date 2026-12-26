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
		: driveRoute === "editortabs" ? drive.editorTabSteps
		: driveRoute === "actionarrows" ? drive.actionArrowSteps
		: driveRoute === "actionpop" ? drive.actionPopSteps
		: driveRoute === "placespop" ? drive.placesPopSteps
		: driveRoute === "buttontext" ? drive.buttonTextSteps
		: driveRoute === "customsort" ? drive.customSortSteps
		: driveRoute === "editorsave" || driveRoute === "editorsavemp3" ? drive.editorSaveSteps
		: driveRoute === "settingstabs" ? drive.settingsTabSteps
		: driveRoute === "settingssnap" ? drive.settingsSnapSteps
		: driveRoute === "scrollsnap" ? drive.scrollSnapSteps
		: driveRoute === "nowplayinggap" ? drive.nowPlayingGapSteps
		: driveRoute === "buttonpop" ? drive.buttonPopSteps
		: driveRoute === "stylesettings" ? drive.styleSettingSteps
		: driveRoute === "buttonsizes" ? drive.buttonSizeSteps
		: driveRoute === "buttoniconsizes" ? drive.buttonIconSizeSteps
		: driveRoute === "statusbar" ? drive.statusBarSteps
		: driveRoute === "libraryprobe" ? drive.libraryProbeSteps
		: driveRoute === "loadingsleeve" ? drive.loadingSleeveSteps
		: driveRoute === "settingslayout" ? drive.settingsLayoutSteps
		: driveRoute === "tabtiming" ? drive.tabTimingSteps
		: driveRoute === "nothingplaying" ? drive.nothingPlayingSteps
		: driveRoute === "resizing" ? drive.resizingSteps
		: driveRoute === "settingsinwindow" ? drive.settingsInWindowSteps
		: driveRoute === "tabrestore" ? drive.tabRestoreSteps
		: driveRoute === "nowplayingfootprint" ? drive.nowPlayingFootprintSteps
		: driveRoute === "shortcutslide" ? drive.shortcutSlideSteps
		: driveRoute === "liftsearch" ? drive.liftSearchSteps
		: driveRoute === "phonesizes" ? drive.phoneSizeSteps
		: driveRoute === "keyboardfocus" ? drive.keyboardFocusSteps
		: driveRoute === "themesettings" ? drive.themeSettingSteps
		: driveRoute === "fontchoice" ? drive.fontChoiceSteps
		: driveRoute === "settingsescape" ? drive.settingsEscapeSteps
		: driveRoute === "colorpicker" ? drive.colorPickerSteps
		: driveRoute === "restart" ? drive.restartSteps
		: driveRoute === "stats" ? drive.statsSteps
		: driveRoute === "recap" ? drive.recapSteps
		: driveRoute === "firstrun" ? drive.firstRunSteps
		: driveRoute === "updates" ? drive.updateSteps
		: driveRoute === "restorerows" ? drive.restoreRowSteps
		: driveRoute === "albummenu" ? drive.albumMenuSteps
		: driveRoute === "tallmenu" ? drive.tallMenuSteps
		: driveRoute === "sortjump" ? drive.sortJumpSteps
		: driveRoute === "wheellog" ? drive.wheelLogSteps
		: driveRoute === "edgefades" ? drive.edgeFadeSteps
		: driveRoute === "hover" ? drive.hoverSteps
		: driveRoute === "continuous" ? drive.continuousSteps
		: driveRoute === "sounds" ? drive.soundSteps
		: driveRoute === "settingsplace" ? drive.settingsPlaceSteps
		: driveRoute === "gridkeys" ? drive.gridKeySteps
		: driveRoute === "space" ? drive.spaceSteps
		: driveRoute === "arrows" ? drive.arrowSteps
		: driveRoute === "arrowshots" ? drive.arrowShotSteps
		: driveRoute === "arrowsidle" ? drive.arrowIdleSteps
		: driveRoute === "pagearrows" ? drive.pageArrowSteps
		: driveRoute === "settingsquick" ? drive.settingsQuickSteps
		: driveRoute === "outputs" ? drive.outputSteps
		: driveRoute === "sleeves" ? drive.sleeveSteps
		: driveRoute === "pickerfades" ? drive.pickerFadeSteps
		: driveRoute === "pickerdrives" ? drive.pickerDriveSteps
		: driveRoute === "scancount" ? drive.scanCountSteps
		: driveRoute === "session" ? drive.sessionSteps
		: driveRoute === "mpris" ? drive.mprisSteps
		: driveRoute === "tooltips" ? drive.toolTipSteps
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
			w.libraryPane.height], headerPanel: w.appFrame ? null : [w.headerPanelRect.x, w.headerPanelRect.y,
			w.headerPanelRect.width, w.headerPanelRect.height], gridBar: w.appFrame || !w.systemGridBarItem.visible ? null
			: rectOf(w.systemGridBarItem), brand: rectOf(w.logoItem), tree: rectOf(w.folderTreeItem),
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
	// The gap between the now playing title and the file browser's list under it (route "nowplayinggap"): the title's
	// letters' bottom, the heading's middle and the list's top, in the window, and a picture.
	readonly property var nowPlayingGapSteps: [
		[drive.settleMs, () => playback.playAlbum(drive.albumInFolder(drive.comparedAlbum), 0)],
		[drive.settleMs, () => {
			const tree = drive.window.folderTreeItem
			const panel = drive.window.nowPlayingItem
			console.log("now playing gap " + JSON.stringify({
				panelTop: panel.y, faceTop: panel.y + panel.caseFaceTop,
				titleTextBottom: panel.y + panel.titleY + panel.titleTextBottom,
				headingMiddle: panel.y + panel.headingItem.y + panel.headingItem.middleY, panelBottom: panel.y + panel.height,
				treeTop: tree.y, wellTop: tree.y + tree.shapes.well.y, capHeight: panel.headingMetrics.capHeight}))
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
	// The Android search lifted to the top (route "liftsearch", phone portrait with --touch-layout): each menu's
	// search typed into with the phone's keyboard top (492, logged on the Pixel 7), where the bar, the searched part
	// and the content's shift end up, and a picture of each.
	readonly property real phoneKeyboardTop: 492
	function logLiftedSearch(name) {
		const menu = drive.window.contextMenuItem
		const bar = menu.searchBarItem
		const corner = bar.mapToItem(null, bar.face.x, bar.face.y)
		console.log("lifted search " + JSON.stringify({name: name, lifted: menu.searchLifted,
			barFace: [Math.round(corner.x), Math.round(corner.y), Math.round(bar.face.width), Math.round(bar.face.height)],
			area: [menu.searchArea.x, menu.searchArea.y, menu.searchArea.width, menu.searchArea.height],
			shift: Math.round(menu.contentShift), roomBottom: Math.round(menu.roomBottom),
			gridTopInset: drive.window.albumGridItem.topInset}))
		drive.shot("lift-" + name)
	}
	function liftSearchIn(name, open) {
		return [
			[drive.stepMs, open],
			[drive.grabMs, () => drive.window.contextMenuItem.searchBarItem.field.insert(0, "e")],
			[drive.stepMs, () => drive.logLiftedSearch(name)],
			[drive.grabMs, () => drive.window.contextMenuItem.close()],
			[drive.stepMs, () => drive.window.contextMenuItem.searchText = ""],
		]
	}
	readonly property var liftSearchSteps: [
		[drive.settleMs, () => drive.resize(drive.phonePortrait.width, drive.phonePortrait.height)],
		[drive.settleMs, () => {
			drive.window.contextMenuItem.forcedKeyboardTop = drive.phoneKeyboardTop
			playback.playAlbum(albums.album(2), 0)
		}],
		[drive.stepMs, () => drive.window.showCompactBrowser()],
		...drive.liftSearchIn("folders", () => drive.window.showFolderMenu(Qt.point(200, 600), "")),
		...drive.liftSearchIn("playing", () => drive.window.showPlayingMenu(Qt.point(200, 200))),
		[drive.stepMs, () => drive.window.showCompactLibrary()],
		...drive.liftSearchIn("albums", () => drive.window.showAlbumMenu(Qt.point(200, 600), 0)),
		[drive.grabMs, () => drive.window.openAlbum(albums.album(0))],
		...drive.liftSearchIn("tracks", () => drive.window.showOpenAlbumMenu(Qt.point(200, 600), 0)),
		[drive.grabMs, () => Qt.quit()]]
	// The compact album shortcut from the folders page (route "shortcutslide", phone portrait): each frame of the page
	// slide, where the playing album's case is and where the panes, now playing and the file browser are, in the
	// window, and pictures along the way.
	property var slideFrames: []
	FrameAnimation {
		id: slideSampler
		running: false
		onTriggered: {
			const w = drive.window
			const albumCase = w.casesStage.awayCases[w.playingKey]
			const rectOf = (item) => {
				if (!item)
					return null
				const corner = item.mapToItem(null, 0, 0)
				return [Math.round(corner.x), Math.round(corner.y), Math.round(item.width), Math.round(item.height)]
			}
			drive.slideFrames.push({pageMix: Math.round(w.pageMix * 1000) / 1000,
				caseRect: albumCase ? rectOf(albumCase) : null, caseParent: albumCase ? String(albumCase.parent) : "",
				slot: rectOf(w.albumViewItem.slot), nowPlaying: rectOf(w.nowPlayingItem), tree: rectOf(w.folderTreeItem),
				grid: rectOf(w.albumGridItem), header: rectOf(w.albumHeaderItem)})
		}
	}
	readonly property var shortcutSlideSteps: [
		[drive.settleMs, () => drive.resize(drive.phonePortrait.width, drive.phonePortrait.height)],
		[drive.settleMs, () => playback.playAlbum(albums.album(2), 0)],
		[drive.settleMs, () => drive.window.showCompactBrowser()],
		[drive.settleMs, () => drive.shot("slide-0-folders")],
		[drive.stepMs, () => { slideSampler.running = true; drive.window.openNowPlayingAlbum() }],
		// Halfway through the page slide (Main.layoutSlideMs).
		[drive.window ? drive.window.layoutSlideMs / 2 : 0, () => drive.shot("slide-1-mid")],
		[drive.settleMs, () => {
			slideSampler.running = false
			for (const frame of drive.slideFrames)
				console.log("slide frame " + JSON.stringify(frame))
			drive.shot("slide-2-open")
		}],
		[drive.grabMs, () => Qt.quit()]]
	// A phone's window (the Pixel 7's app area, 411 x 813, and the same turned, 914 x 360): the albums, an open album,
	// the folders with an album playing, and the settings, to compare with the phone's own screenshots.
	readonly property size phonePortrait: Qt.size(411, 813)
	readonly property size phoneLandscape: Qt.size(914, 360)
	function phoneShots(size, name) {
		return [
			[drive.grabMs, () => drive.resize(size.width, size.height)],
			[drive.stepMs, () => drive.window.showCompactLibrary()],
			[drive.stepMs, () => drive.shot(name + "-1-albums")],
			[drive.grabMs, () => drive.window.openAlbum(albums.album(0))],
			[drive.stepMs, () => { drive.shot(name + "-2-open"); drive.logAlbumLayout([size.width, size.height]) }],
			[drive.grabMs, () => drive.window.closeAlbum()],
			[drive.stepMs, () => drive.window.showCompactBrowser()],
			[drive.stepMs, () => drive.shot(name + "-3-folders")],
			[drive.grabMs, () => drive.window.editSettings()],
			[drive.stepMs, () => drive.shot(name + "-4-settings")],
			// A tab opened: compact, its page with its tab's title and Back.
			[drive.grabMs, () => drive.window.settingsWindow.openTab(1)],
			[drive.stepMs, () => drive.shot(name + "-5-settings-tab")],
			[drive.grabMs, () => drive.window.settingsWindow.reject()],
		]
	}
	// Buttons that appear spring up from flat (thickness_growth, route "buttonpop"): the settings button hidden alone
	// and shown again pops, its growth sampled each frame; hidden and shown with the whole sidebar (a page) it doesn't.
	property var popSamples: []
	readonly property int popSampleFrames: 30
	FrameAnimation {
		id: popSampler
		running: false
		onTriggered: {
			drive.popSamples.push(Math.round(drive.window.settingsButtonItem.popGrowth * 1000) / 1000)
			if (drive.popSamples.length >= drive.popSampleFrames)
				popSampler.stop()
		}
	}
	function startPopSamples() {
		drive.popSamples = []
		popSampler.start()
	}
	readonly property var buttonPopSteps: [
		[drive.settleMs, () => { drive.window.settingsButtonItem.visible = false }],
		[drive.stepMs, () => { drive.window.settingsButtonItem.visible = true; drive.startPopSamples() }],
		[drive.grabMs, () => drive.shot("pop-1-springing")],
		[drive.settleMs, () => {
			console.log("button pop alone " + JSON.stringify(drive.popSamples))
			drive.window.settingsButtonItem.parent.visible = false
		}],
		[drive.stepMs, () => { drive.window.settingsButtonItem.parent.visible = true; drive.startPopSamples() }],
		[drive.settleMs, () => {
			console.log("button pop with page " + JSON.stringify(drive.popSamples))
			Qt.quit()
		}]]
	readonly property var phoneSizeSteps: [
		[0, () => drive.window.smallScreenForced = true],
		[drive.settleMs, () => playback.cueAlbum(albums.album(0), 0, 0)],
		...drive.phoneShots(drive.phonePortrait, "portrait"),
		...drive.phoneShots(drive.phoneLandscape, "landscape"),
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

	// The album grid's hover (route "hover", like reference-app/dump_hover.py, the random turn fixed at its
	// largest): the first two albums at rest, the first hovered, the second, then the largest settings (45°, 20 %,
	// 40 px) and each again ("hover {...}": each case's rect in the view, its angle and lift). Then a real pointer:
	// moved onto the first album, the albums scrolled under it (it settles), and moved off the albums.
	readonly property int hoverSettleMs: 600
	function logHover(name) {
		const grid = drive.window.albumGridItem
		const corner = grid.mapToItem(null, 0, 0)
		const cases = [0, 1].map(index => {
			const cell = grid.cellOf(albums.album(index).key)
			const rect = cell.caseRect
			const round = (value) => Math.round(value * 1000) / 1000
			return {index: index, rect: [round(rect.x), round(rect.y - grid.scrollValue), round(rect.width), round(rect.height)],
				angle: round(cell.tilt), lift: round(cell.lift), z: cell.z}
		})
		console.log("hover " + JSON.stringify({name: name, grid: [corner.x, corner.y, grid.viewWidth, grid.height],
			value: grid.scrollValue, maximum: grid.scrollMaximum, hoverKey: grid.hoverKey.split("/").pop(), cases: cases}))
		drive.shot("hover-" + name)
	}
	readonly property var hoverSteps: {
		const grid = () => drive.window.albumGridItem
		const hover = (index) => grid().setHover(index < 0 ? "" : albums.album(index).key)
		const casePoint = (index) => {
			const cell = grid().cellOf(albums.album(index).key)
			return cell.mapToItem(null, cell.caseX + cell.caseWidth / 2, cell.caseY + cell.caseHeight / 2)
		}
		return [[drive.settleMs, () => { grid().randomTurn = () => 1; drive.logHover("rest") }],
			[0, () => hover(0)], [drive.hoverSettleMs, () => drive.logHover("0")],
			[0, () => hover(1)], [drive.hoverSettleMs, () => drive.logHover("1")],
			[0, () => hover(-1)], [drive.hoverSettleMs, () => drive.logHover("settled")],
			[0, () => { appSettings.setValue("hover_rotation", 45); appSettings.setValue("hover_growth", 20)
				appSettings.setValue("hover_lift", 40) }],
			[drive.stepMs, () => hover(0)], [drive.hoverSettleMs, () => drive.logHover("big-0")],
			[0, () => hover(1)], [drive.hoverSettleMs, () => drive.logHover("big-1")],
			[0, () => { hover(-1); appSettings.setValue("hover_rotation", 2.0); appSettings.setValue("hover_growth", 1.9)
				appSettings.setValue("hover_lift", 2) }],
			[drive.hoverSettleMs, () => KeyPresses.move(drive.window, casePoint(0))],
			[drive.hoverSettleMs, () => drive.logHover("pointer-0")],
			[0, () => grid().scrollTo(grid().cellHeight)],
			[drive.hoverSettleMs, () => drive.logHover("scrolled-under-pointer")],
			[0, () => KeyPresses.move(drive.window, Qt.point(drive.window.width / 2, drive.window.height - 1))],
			[drive.hoverSettleMs, () => drive.logHover("pointer-off")],
			[drive.stepMs, () => Qt.quit()]]
	}

	// Continuous playback (route "continuous"): off, the first album's last track has Next disabled and playing it
	// out ends playback; on, Next is enabled there and playing it out plays the second album ("continuous {...}").
	function logContinuous(name) {
		console.log("continuous " + JSON.stringify({name: name, setting: Theme.continuousPlayback,
			album: playback.album.title ?? null, track: playback.trackIndex, playing: playback.playing,
			next: drive.window.transportItem.nextEnabled}))
	}
	readonly property var continuousSteps: [
		[drive.settleMs, () => appSettings.setValue("continuous_playback", false)],
		[0, () => playback.playAlbum(albums.album(0), 0)],
		[drive.stepMs, () => drive.playLastTrack()],
		[drive.stepMs, () => drive.logContinuous("off, last track")],
		[0, () => drive.seekNearEnd()],
		[drive.settleMs, () => drive.logContinuous("off, played out")],
		[0, () => appSettings.setValue("continuous_playback", true)],
		[0, () => playback.playAlbum(albums.album(0), 0)],
		[drive.stepMs, () => drive.playLastTrack()],
		[drive.stepMs, () => drive.logContinuous("on, last track")],
		[0, () => appSettings.setValue("continuous_playback", false)],
		[0, () => drive.logContinuous("switched off on the last track")],
		[0, () => appSettings.setValue("continuous_playback", true)],
		[0, () => drive.seekNearEnd()],
		[drive.settleMs, () => drive.logContinuous("on, played out")],
		[drive.stepMs, () => Qt.quit()]]

	// The interface's sounds (route "sounds"; silent in the checks, each logged as "sound {...}" with the step it
	// came in): a press on the play button and Space on it; an album opened, another over it, closed; Thickness at
	// 0 (no click) and 300 (the deepest click); the button volume at 50 %; the music muted (nothing); a press on a
	// check box (the album menu's sort option); an album played out with Continuous off (the closing sound).
	property string soundStep: ""
	readonly property var soundLog: Connections {
		target: interfaceSounds
		function onPlayed(sound, gain, ready) {
			console.log("sound " + JSON.stringify({step: drive.soundStep, sound: sound,
				gain: Math.round(gain * 100000) / 100000, ready: ready}))
		}
	}
	function soundAt(step, action) {
		return [drive.stepMs, () => { drive.soundStep = step; console.log("sound step " + step); action() }]
	}
	readonly property var soundSteps: {
		const press = (item) => KeyPresses.click(drive.window, item.mapToItem(null, item.width / 2, item.height / 2))
		const playButton = () => drive.findNamed(drive.window.transportItem, "playButton")
		return [[drive.settleMs, () => { playback.volume = 1; playback.playAlbum(albums.album(0), 0) }],
			drive.soundAt("press play", () => press(playButton())),
			drive.soundAt("space on play", () => { playButton().forceActiveFocus(Qt.TabFocusReason)
				drive.pressKey(Qt.Key_Space) }),
			drive.soundAt("open", () => drive.window.openAlbum(albums.album(1))),
			drive.soundAt("open another", () => drive.window.openAlbum(albums.album(2))),
			drive.soundAt("close", () => drive.window.closeAlbum()),
			[0, () => appSettings.setValue("ui_thickness", 0)],
			drive.soundAt("thickness 0", () => press(playButton())),
			[0, () => appSettings.setValue("ui_thickness", 300)],
			drive.soundAt("thickness 300", () => press(playButton())),
			[0, () => { appSettings.setValue("ui_thickness", 100); appSettings.setValue("button_sound_volume", 50) }],
			drive.soundAt("button volume 50", () => press(playButton())),
			drive.soundAt("music muted", () => { playback.volume = 0; press(playButton()); drive.window.openAlbum(albums.album(1)) }),
			drive.soundAt("music back", () => { playback.volume = 1; appSettings.setValue("button_sound_volume", 100)
				drive.window.closeAlbum(); drive.window.showAlbumMenu(Qt.point(drive.window.albumGridItem.x
					+ drive.menuPointInset, drive.window.albumGridItem.y + drive.menuPointInset), -1)
				drive.window.contextMenuItem.openSortMenu(false) }),
			drive.soundAt("press sort box", () => press(drive.findNamed(drive.window.contextMenuItem, "sortBox-oldest"))),
			[drive.stepMs, () => { appSettings.setValue("continuous_playback", false); drive.window.contextMenuItem.close()
				playback.playAlbum(albums.album(0), 0) }],
			[drive.stepMs, () => drive.playLastTrack()],
			drive.soundAt("played out", () => drive.seekNearEnd()),
			[drive.settleMs, () => { drive.soundStep = "end"; Qt.quit() }]]
	}

	// The settings open where they were left (route "settingsplace", user's request): a first run shows what it
	// opens at (the saved place from an earlier run, if any), then opens the Style tab, scrolls it down, scrolls the
	// tab list, OK; open again (the same tab and scrolls); Cancel keeps it too; then compact (narrow), the list
	// shown alone when it closed opens alone, a page shown when it closed opens on it ("settings place {...}").
	readonly property int placeScroll: 400
	readonly property int placeTabScroll: 30
	function logSettingsPlace(name) {
		const settings = drive.window.settingsWindow
		const page = settings === null ? null : drive.findNamed(settings, "page")
		console.log("settings place " + JSON.stringify({name: name, open: settings !== null && settings.visible,
			tab: settings?.tabs[settings.currentTab]?.title ?? null, pageScroll: page?.scroll ?? null,
			pageMaximum: page?.maximum ?? null, tabScroll: settings?.tabScroll ?? null,
			tabScrollMaximum: settings?.tabScrollMaximum ?? null, compact: settings?.compact ?? null,
			pageShown: settings?.pageShown ?? null, saved: String(appSettings.value("settings_place", ""))}))
	}
	readonly property var settingsPlaceSteps: {
		const settings = () => drive.window.settingsWindow
		const page = () => drive.findNamed(settings(), "page")
		const styleIndex = () => settings().tabs.findIndex(tab => tab.title === "Style")
		return [[drive.settleMs, () => drive.window.editSettings()],
			[drive.settleMs, () => drive.logSettingsPlace("opened")],
			[0, () => settings().openTab(styleIndex())],
			[drive.settleMs, () => { page().scrollTo(drive.placeScroll); settings().scrollTabsTo(drive.placeTabScroll) }],
			[drive.stepMs, () => drive.logSettingsPlace("style scrolled")],
			[0, () => settings().accept()],
			[drive.stepMs, () => drive.logSettingsPlace("after OK")],
			[0, () => drive.window.editSettings()],
			[drive.settleMs, () => { drive.logSettingsPlace("reopened"); drive.shot("settings-reopened") }],
			[0, () => settings().reject()],
			[drive.stepMs, () => drive.window.editSettings()],
			[drive.settleMs, () => drive.logSettingsPlace("reopened after cancel")],
			[0, () => settings().reject()],
			[0, () => drive.resize(drive.narrowSettingsSize[0], drive.narrowSettingsSize[1])],
			[drive.settleMs, () => drive.window.editSettings()],
			[drive.settleMs, () => drive.logSettingsPlace("compact opened")],
			[0, () => { settings().showList(); drive.resize(drive.narrowSettingsSize[0], drive.window.minimumHeight) }],
			[drive.settleMs, () => { settings().scrollTabsTo(drive.placeTabScroll); drive.logSettingsPlace("compact list scrolled") }],
			[drive.stepMs, () => settings().accept()],
			[drive.stepMs, () => drive.window.editSettings()],
			[drive.settleMs, () => drive.logSettingsPlace("compact reopened after list")],
			[0, () => settings().reject()],
			[0, () => drive.resize(drive.defaultSize[0], drive.defaultSize[1])],
			[drive.settleMs, () => drive.logSettingsPlace("closed")],
			[drive.stepMs, () => Qt.quit()]]
	}

	// The album grid's and the track list's keys (route "gridkeys", the user's addition; run alone, as keys need the
	// window active): the root folder's albums, the grid given the focus as Tab gives it, then arrows, Page Down, End,
	// Home, the pointer taking the hover back and a key taking it again, Return opening the focused album; in its track
	// list Down, End, Home and Return ("grid keys {...}" and pictures).
	readonly property int keyStepMs: 600
	function logGridKeys(name) {
		const grid = drive.window.albumGridItem
		const open = drive.window.albumViewItem.album
		const booklet = drive.window.albumViewItem.booklet
		const table = booklet !== null ? drive.findNamed(booklet, "trackTable") : null
		const focused = drive.window.activeFocusItem
		console.log("grid keys " + JSON.stringify({name: name, count: albums.count, columns: grid.columns,
			focusKey: grid.focusKey, focusIndex: albums.rowOf(grid.focusKey), hoverKey: grid.hoverKey,
			keyHover: grid.keyHover, shows: grid.showsKeyFocus, scroll: grid.scrollValue, maximum: grid.scrollMaximum,
			pitch: grid.cellHeight, gridFocused: grid.view.activeFocus, open: open !== null ? open.key : null,
			tableFocused: table !== null ? table.activeFocus : null, selected: table?.selectedRow ?? null,
			current: table?.currentRow ?? null, focusTrack: table?.focusTrack ?? null, topRow: table?.topRow ?? null,
			tracks: table?.rowCount ?? null, playingKey: playback.album.key ?? null, playingTrack: playback.trackIndex,
			focus: drive.describeFocus(focused)}))
	}
	readonly property var gridKeySteps: {
		const grid = () => drive.window.albumGridItem
		const press = (key, name) => [drive.keyStepMs, () => { drive.pressKey(key); drive.logGridKeys(name) }]
		const settled = (name) => [drive.keyStepMs, () => { drive.logGridKeys(name); drive.shot("gridkeys-" + name) }]
		const table = () => drive.findNamed(drive.window.albumViewItem.booklet, "trackTable")
		return [[drive.settleMs, () => drive.window.openFolder(folders.rootPath)],
			[drive.settleMs, () => drive.logGridKeys("start")],
			[0, () => { KeyboardFocus.byKeys = true; grid().view.forceActiveFocus(Qt.TabFocusReason) }],
			settled("tabbed"),
			press(Qt.Key_Right, "right"), press(Qt.Key_Right, "right-2"), press(Qt.Key_Down, "down"),
			settled("down-settled"),
			press(Qt.Key_Left, "left"), press(Qt.Key_Up, "up"),
			press(Qt.Key_PageDown, "page-down"), settled("page-down-settled"),
			press(Qt.Key_End, "end"), settled("end-settled"),
			press(Qt.Key_Up, "end-up"),
			press(Qt.Key_Home, "home"), settled("home-settled"),
			[0, () => KeyPresses.move(drive.window, grid().mapToItem(null, grid().width / 2, grid().height / 2))],
			[drive.keyStepMs, () => drive.logGridKeys("pointer")],
			press(Qt.Key_Right, "key-after-pointer"), press(Qt.Key_Left, "back-to-first"),
			press(Qt.Key_Return, "return"),
			[drive.settleMs, () => drive.logGridKeys("opened")],
			[0, () => { KeyboardFocus.byKeys = true; table().forceActiveFocus(Qt.TabFocusReason) }],
			settled("table-tabbed"),
			press(Qt.Key_Down, "table-down"), press(Qt.Key_Down, "table-down-2"), settled("table-down-settled"),
			press(Qt.Key_PageDown, "table-page-down"), settled("table-page-down-settled"),
			press(Qt.Key_End, "table-end"), settled("table-end-settled"), press(Qt.Key_Up, "table-end-up"),
			press(Qt.Key_Home, "table-home"), press(Qt.Key_Down, "table-down-3"),
			press(Qt.Key_Return, "table-return"),
			[drive.settleMs, () => drive.logGridKeys("playing")],
			[drive.stepMs, () => Qt.quit()]]
	}

	// Space (route "space", Python's play_action; run alone, as keys need the window active): an album playing, then
	// Space with the focus on the album grid, the play button, the file browser, a settings check box (no toggle: the
	// box's) and the album menu's search field (it types) ("space {...}": the play toggles counted).
	property int playToggles: 0
	Connections {
		target: driveRoute === "space" ? playback : null
		function onPlayingChanged() { ++drive.playToggles }
	}
	function findTyped(item, typeName) {
		if (String(item).startsWith(typeName + "(") || String(item).startsWith(typeName + "_QML"))
			return item
		for (const child of item.children) {
			const found = drive.findTyped(child, typeName)
			if (found !== null)
				return found
		}
		return null
	}
	property int togglesBefore: 0
	property var spaceTarget: null
	function spaceOn(name, itemOf) {
		return [[0, () => {
			drive.spaceTarget = itemOf()
			KeyboardFocus.byKeys = true
			drive.spaceTarget?.forceActiveFocus(Qt.TabFocusReason)
		}], [drive.keyStepMs, () => {
			drive.togglesBefore = drive.playToggles
			const box = drive.spaceTarget
			const checked = box?.checked
			drive.pressKey(Qt.Key_Space)
			drive.logSpace(name, checked)
		}]]
	}
	function logSpace(name, checkedBefore) {
		const target = drive.spaceTarget
		const field = drive.findTyped(drive.window.contextMenuItem, "QQuickTextInput")
		Qt.callLater(() => console.log("space " + JSON.stringify({name: name, target: drive.describeFocus(target),
			focus: drive.describeFocus(drive.window.activeFocusItem), toggles: drive.playToggles - drive.togglesBefore,
			playing: playback.playing, trap: String(KeyboardFocus.trap), textFocused: drive.window.textFocused,
			active: drive.window.active, boxToggled: checkedBefore === undefined ? null : target.checked !== checkedBefore,
			menuText: field !== null ? field.text : null})))
	}
	readonly property var spaceSteps: {
		const transportButton = () => drive.findNamed(drive.window.transportItem, "playButton")
		const settingsBox = () => drive.findTyped(drive.window.settingsWindow, "ChunkyCheckBox")
		const menuField = () => drive.findTyped(drive.window.contextMenuItem, "QQuickTextInput")
		return [[drive.settleMs, () => playback.playAlbum(albums.album(0), 0)],
			[drive.stepMs, () => console.log("space " + JSON.stringify({name: "start", playing: playback.playing}))]]
			.concat(drive.spaceOn("grid", () => drive.window.albumGridItem.view))
			.concat(drive.spaceOn("play button", transportButton))
			.concat(drive.spaceOn("file browser", () => drive.window.folderTreeItem.view))
			.concat(drive.spaceOn("play button again", transportButton))
			.concat([[drive.keyStepMs, () => drive.window.editSettings()]])
			.concat(drive.spaceOn("settings check box", settingsBox))
			.concat([[drive.keyStepMs, () => drive.window.settingsWindow.reject()],
				[drive.keyStepMs, () => drive.window.showAlbumMenu(Qt.point(drive.window.albumGridItem.x
					+ drive.menuPointInset, drive.window.albumGridItem.y + drive.menuPointInset), -1)]])
			.concat(drive.spaceOn("menu search field", menuField))
			.concat([[drive.keyStepMs, () => drive.pressKey(Qt.Key_Escape)],
				[drive.keyStepMs, () => drive.spaceOn("after menu", () => drive.window.albumGridItem.view)[0][1]()],
				[drive.keyStepMs, () => { drive.togglesBefore = drive.playToggles; drive.pressKey(Qt.Key_Space)
					drive.logSpace("after menu", undefined) }],
				[drive.stepMs, () => Qt.quit()]])
	}

	// The arrows between controls (route "arrows", the user's design with their picture; run offscreen): Paper
	// Lanterns open with an album playing and paused, the file browser given the focus as Tab gives it, then the
	// arrows round the window, an edit of the timeline and of the volume ("arrows {...}": where the focus is).
	function logArrows(name) {
		const transport = drive.window.transportItem
		const timeline = drive.findNamed(transport, "timeline")
		const volume = drive.findNamed(transport, "volumeSlider")
		console.log("arrows " + JSON.stringify({name: name, focus: drive.describeFocus(drive.window.activeFocusItem),
			byKeys: KeyboardFocus.byKeys, folder: albums.folder.split("/").pop(),
			gridFocus: albums.rowOf(drive.window.albumGridItem.focusKey), timelineEditing: timeline.editing,
			timelineShown: timeline.shownValue, position: playback.positionMs, volumeEditing: volume.editing,
			volumeShown: volume.shownValue, volume: Math.round(Math.sqrt(playback.volume) * 100),
			playing: playback.playing, open: drive.window.albumViewItem.album !== null}))
	}
	readonly property var arrowSteps: {
		const press = (key, name) => [drive.keyStepMs, () => { drive.pressKey(key); drive.logArrows(name) }]
		const lanterns = () => folders.rootPath + "/Paper Lanterns"
		const halfVolume = 0.25
		return [[drive.settleMs, () => drive.window.openFolder(lanterns())],
			[drive.stepMs, () => { playback.volume = halfVolume; playback.playAlbum(albums.album(0), 0) }],
			[drive.stepMs, () => playback.togglePlay()],
			[drive.stepMs, () => { KeyboardFocus.byKeys = true; drive.window.folderTreeItem.view.forceActiveFocus(Qt.TabFocusReason)
				drive.logArrows("tree") }],
			press(Qt.Key_Right, "tree right"), press(Qt.Key_Right, "grid right"), press(Qt.Key_Right, "grid right edge"),
			press(Qt.Key_Down, "grid down"), press(Qt.Key_Down, "grid down edge"),
			press(Qt.Key_Up, "timeline up"), press(Qt.Key_Left, "grid left"), press(Qt.Key_Left, "grid left edge"),
			[drive.keyStepMs, () => drive.shot("arrows-tree")],
			press(Qt.Key_Home, "tree home"), press(Qt.Key_Up, "tree up edge"), press(Qt.Key_Down, "settings down"),
			press(Qt.Key_End, "tree end"), press(Qt.Key_Down, "tree down edge"),
			press(Qt.Key_Right, "play right"), press(Qt.Key_Right, "previous right"), press(Qt.Key_Right, "timeline right"),
			press(Qt.Key_Right, "next right"), press(Qt.Key_Right, "volume right edge"), press(Qt.Key_Left, "volume left"),
			press(Qt.Key_Left, "next left"), [drive.keyStepMs, () => drive.shot("arrows-timeline")],
			press(Qt.Key_Space, "timeline space"), press(Qt.Key_Right, "timeline edit right"),
			press(Qt.Key_Right, "timeline edit right 2"), [drive.keyStepMs, () => drive.shot("arrows-timeline-editing")],
			press(Qt.Key_Return, "timeline return"), [drive.stepMs, () => drive.logArrows("timeline applied")],
			press(Qt.Key_Right, "timeline right again"), press(Qt.Key_Right, "next right again"),
			press(Qt.Key_Enter, "volume enter"), press(Qt.Key_Down, "volume edit down"), press(Qt.Key_Down, "volume edit down 2"),
			press(Qt.Key_Escape, "volume escape"), [drive.stepMs, () => drive.logArrows("volume applied")],
			press(Qt.Key_Space, "volume space"), press(Qt.Key_Space, "volume space again"),
			press(Qt.Key_Left, "volume left again"), press(Qt.Key_Left, "next left again"), press(Qt.Key_Left, "timeline left"),
			press(Qt.Key_Left, "previous left"), press(Qt.Key_Left, "play left edge"), press(Qt.Key_Up, "play up"),
			press(Qt.Key_Space, "tree space"),
			[drive.stepMs, () => Qt.quit()]]
	}

	// The arrows in the settings and the right-click menu (route "pagearrows", offscreen; the user's design): the
	// settings from their first tab, the tabs, into the page and down its rows, a dropdown, a slider's edit and a
	// check box; then the album menu's rows round both ways and its album size's edit ("page arrows {...}").
	function logPageArrows(name) {
		const focused = drive.window.activeFocusItem
		const settings = drive.window.settingsWindow
		const page = settings !== null && settings.visible ? drive.findNamed(settings, "page") : null
		const menu = drive.window.contextMenuItem
		console.log("page arrows " + JSON.stringify({name: name, focus: drive.describeFocus(focused),
			value: focused?.value ?? null, currentIndex: focused?.currentIndex ?? null, checked: focused?.checked ?? null,
			rect: focused !== null ? drive.windowRect(focused) : null, editing: focused?.editing ?? null, popup: settings !== null && settings.visible ? drive.findTyped(settings.contentItem, "DropdownPopup")?.open ?? null : null,
			tab: settings !== null && settings.visible ? settings.tabs[settings.currentTab]?.title : null,
			pageScroll: page?.scroll ?? null, menuOpen: menu.visible, activeIndex: menu.activeIndex,
			albumScale: appSettings.albumScale}))
	}
	readonly property var pageArrowSteps: {
		const press = (key, name) => [drive.keyStepMs, () => { drive.pressKey(key); drive.logPageArrows(name) }]
		const settings = () => drive.window.settingsWindow
		const steps = [[drive.settleMs, () => drive.window.editSettings()],
			[drive.stepMs, () => { KeyboardFocus.byKeys = true; drive.findNamed(settings(), "tab-General").forceActiveFocus(Qt.TabFocusReason)
				drive.logPageArrows("first tab") }],
			press(Qt.Key_Down, "tab down"), press(Qt.Key_Down, "tab down 2"), press(Qt.Key_Up, "tab up"),
			press(Qt.Key_Return, "tab return"), press(Qt.Key_Right, "into page")]
		const pageRows = 14
		for (let row = 0; row < pageRows; ++row)
			steps.push(press(Qt.Key_Down, "page down " + row))
		steps.push(press(Qt.Key_Up, "page up"), press(Qt.Key_Left, "page left"), press(Qt.Key_Right, "page right"))
		// A slider, a dropdown and a check box of the Style page, found by type, each given the focus as an arrow
		// gives it.
		const focusTyped = (typeName) => [drive.keyStepMs, () => {
			KeyboardFocus.byKeys = true
			drive.findTyped(drive.findNamed(settings(), "page"), typeName)?.forceActiveFocus(Qt.OtherFocusReason)
			drive.logPageArrows("on " + typeName)
		}]
		steps.push(focusTyped("VolumeSlider"), press(Qt.Key_Space, "slider space"),
			press(Qt.Key_Right, "slider edit right"), press(Qt.Key_Right, "slider edit right 2"),
			press(Qt.Key_Escape, "slider escape"), press(Qt.Key_Right, "slider right"),
			press(Qt.Key_Escape, "slider escape again"))
		steps.push([drive.keyStepMs, () => drive.window.editSettings()],
			focusTyped("SortDropdown"), press(Qt.Key_Down, "dropdown down"), press(Qt.Key_Up, "dropdown up"),
			press(Qt.Key_Return, "dropdown return"), press(Qt.Key_Down, "list down"), press(Qt.Key_Escape, "dropdown escape"),
			focusTyped("ChunkyCheckBox"), press(Qt.Key_Down, "box down"), press(Qt.Key_Up, "box up"),
			press(Qt.Key_Left, "box left"), [0, () => settings().reject()])
		steps.push([drive.keyStepMs, () => drive.window.showAlbumMenu(Qt.point(drive.window.albumGridItem.x
				+ drive.menuPointInset, drive.window.albumGridItem.y + drive.menuPointInset), -1)],
			[drive.keyStepMs, () => drive.logPageArrows("menu")])
		const menuRows = 7
		for (let row = 0; row < menuRows; ++row)
			steps.push(press(Qt.Key_Down, "menu down " + row))
		for (let row = 0; row < menuRows; ++row)
			steps.push(press(Qt.Key_Up, "menu up " + row))
		steps.push(press(Qt.Key_Down, "to zoom"), press(Qt.Key_Space, "zoom space"), press(Qt.Key_Right, "zoom edit right"),
			press(Qt.Key_Escape, "zoom escape"), press(Qt.Key_Right, "zoom right"), press(Qt.Key_Down, "zoom down"),
			press(Qt.Key_Escape, "menu escape"))
		// The menu of the first album: its items' rows follow the sort row, round to the search field.
		steps.push([drive.keyStepMs, () => drive.window.showAlbumMenu(Qt.point(drive.window.albumGridItem.x
				+ drive.menuPointInset, drive.window.albumGridItem.y + drive.menuPointInset), 0)],
			[drive.keyStepMs, () => drive.logPageArrows("album menu")])
		const albumMenuRows = 12
		for (let row = 0; row < albumMenuRows; ++row)
			steps.push(press(Qt.Key_Down, "album menu down " + row))
		steps.push(press(Qt.Key_Up, "album menu up"), press(Qt.Key_Escape, "album menu escape"),
			[drive.stepMs, () => Qt.quit()])
		return steps
	}

	// The settings closed soon after they open (route "settingsquick"), while the other tabs' pages may still be
	// being made in the background: each delay in ms from opening to closing, logged as "settings quick <delay>".
	readonly property var settingsQuickDelays: [0, 16, 33, 50, 100, 150, 200, 300, 400, 600]
	readonly property var settingsQuickSteps: {
		const steps = [[drive.settleMs, () => {}]]
		for (const delay of drive.settingsQuickDelays) {
			steps.push([drive.stepMs, () => drive.window.editSettings()])
			steps.push([delay, () => { console.log("settings quick " + delay); drive.window.settingsWindow.reject() }])
		}
		steps.push([drive.stepMs, () => Qt.quit()])
		return steps
	}

	// The music's output (route "outputs"): with a track playing, the audio_output_device setting set to each of the
	// system's outputs, to one that is not there and back to the default; each logged ("outputs {...}") with the
	// output the music is on, the track, its place and whether it plays.
	function logOutput(name) {
		console.log("outputs " + JSON.stringify({name: name, setting: String(appSettings.value("audio_output_device",
			"")), output: playback.currentOutput(), track: playback.trackIndex, positionMs: playback.positionMs,
			playing: playback.playing}))
	}
	readonly property string missingOutput: "6e6f2d737563682d646576696365"
	readonly property var outputSteps: {
		const steps = [[drive.settleMs, () => { console.log("outputs listed " + JSON.stringify(appSettings.audioOutputs()))
				playback.playAlbum(albums.album(0), 0) }],
			[drive.stepMs, () => drive.logOutput("default")]]
		const choose = (name, id) => [drive.stepMs, () => { appSettings.setValue("audio_output_device", id)
			drive.logOutput(name) }]
		for (const output of appSettings.audioOutputs())
			steps.push(choose(output.label, output.id))
		steps.push(choose("missing", drive.missingOutput), choose("back to default", ""),
			[drive.stepMs, () => { appSettings.remove("audio_output_device"); Qt.quit() }])
		return steps
	}

	// The handwritten sleeves of albums without art (route "sleeves", on screen, a library with some): the grid, the
	// grid after the marker colour changes, an album without art open, and the colour changed while it is open;
	// each album's artwork address is logged ("sleeves {...}").
	readonly property string sleeveTestInk: "#c03020"
	function logSleeves(name) {
		const urls = []
		for (let row = 0; row < albums.count; ++row)
			urls.push([albums.album(row).title, albums.album(row).artworkUrl])
		console.log("sleeves " + JSON.stringify({name: name, ink: sleeves.ink, maximumSize: sleeves.maximumSize,
			albums: urls}))
		drive.shot("sleeves-" + name)
	}
	readonly property var sleeveSteps: {
		const artless = () => {
			for (let row = 0; row < albums.count; ++row)
				if (albums.album(row).artworkUrl.startsWith("image://sleeve/"))
					return albums.album(row)
			return null
		}
		return [[drive.settleMs, () => drive.logSleeves("grid")],
			[drive.settleMs, () => appSettings.setValue("marker_text_color", drive.sleeveTestInk)],
			[drive.settleMs, () => drive.logSleeves("grid-red")],
			[drive.settleMs, () => drive.window.openAlbum(artless())],
			[drive.settleMs, () => drive.logSleeves("open-red")],
			[drive.settleMs, () => appSettings.remove("marker_text_color")],
			[drive.settleMs, () => drive.logSleeves("open-default")],
			[drive.stepMs, () => Qt.quit()]]
	}

	// The tooltips (route "tooltips"): the pointer moved onto controls with one (KeyPresses.move, as a real pointer),
	// what shows logged after it rests ("tooltip {...}": the text, the pointer and the label's rect) and pictured
	// (tooltip-<name>): the volume before and after the wake-up, followed as it moves, gone off it and on a key; in
	// the settings a dropdown's, a swatch's and a long one.
	// The tooltip area showing this text; skipped: how many earlier ones to pass over (a check box's label repeats it).
	function tipArea(text, skipped) {
		let passed = 0
		const search = (item) => {
			if (item.target !== undefined && item.text === text && item.shown && item.target.width > 0 && passed++ === (skipped ?? 0))
				return item
			for (const child of item.children) {
				const found = search(child)
				if (found !== null)
					return found
			}
			return null
		}
		return search(drive.tipWindow.contentItem)
	}
	function hoverTip(text, dx, skipped) {
		const area = drive.tipArea(text, skipped)
		if (area === null) {
			console.log("tooltip missing " + JSON.stringify(text))
			return
		}
		const corner = area.target.mapToItem(null, 0, 0)
		console.log("tooltip area " + JSON.stringify({text: text, rect: drive.windowRect(area.target), window: [drive.tipWindow.width,
			drive.tipWindow.height]}))
		KeyPresses.move(drive.tipWindow, Qt.point(corner.x + area.target.width / 2 + (dx ?? 0), corner.y + area.target.height / 2))
	}
	function logTip(name, picture) {
		const tip = drive.findTyped(drive.tipWindow.contentItem, "RaisedToolTip")
		console.log("tooltip " + JSON.stringify({name: name, shown: tip.shown, text: ToolTips.owner !== null ? ToolTips.text : null,
			point: [ToolTips.windowPoint.x, ToolTips.windowPoint.y], label: tip.shown ? [Math.round(tip.labelX),
			Math.round(tip.labelY), tip.labelWidth, tip.labelHeight] : null, margins: [tip.leftMargin, tip.topMargin,
			tip.rightMargin, tip.bottomMargin], depth: tip.depth}))
		if (picture && drive.tipWindow === drive.window)
			drive.shot("tooltip-" + name)
		else if (picture)
			drive.dialogShot(drive.tipWindow, "tooltip-" + name)
	}
	// The window the tooltip steps hover and log: the main window, or a dialog of it.
	property Window tipWindow: drive.window
	readonly property int beforeWakeMs: 300
	readonly property int afterWakeMs: 900
	readonly property int quickMs: 120
	readonly property var toolTipSteps: [
		[drive.settleMs, () => drive.hoverTip("0%")],
		[drive.beforeWakeMs, () => drive.logTip("volume-early")],
		[drive.afterWakeMs - drive.beforeWakeMs, () => drive.logTip("volume", true)],
		[drive.stepMs, () => drive.hoverTip("0%", 20)],
		[drive.quickMs, () => drive.logTip("volume-followed")],
		[drive.stepMs, () => KeyPresses.move(drive.window, Qt.point(drive.window.width / 2, drive.window.height / 2))],
		[drive.quickMs, () => drive.logTip("off", true)],
		[drive.stepMs, () => drive.hoverTip("0%")],
		[drive.afterWakeMs, () => { drive.logTip("volume-again"); KeyPresses.press(drive.window, Qt.Key_Shift) }],
		[drive.quickMs, () => drive.logTip("after-key")],
		// Tall enough for the Style tab's swatches to show.
		[drive.stepMs, () => { drive.resize(1280, 1000); drive.window.editSettings() }],
		[drive.stepMs, () => drive.window.settingsWindow.openTab(1)],
		[drive.stepMs, () => drive.hoverTip("Choose the interface font.")],
		[drive.afterWakeMs, () => drive.logTip("font", true)],
		[drive.stepMs, () => drive.hoverTip("Choose accent color")],
		[drive.afterWakeMs, () => drive.logTip("swatch", true)],
		// The dynamic theme on: the swatches are disabled and say so.
		[drive.stepMs, () => drive.window.settingsWindow.setValue(drive.window.settingsWindow.dynamicThemeRow, true)],
		[drive.stepMs, () => drive.hoverTip("Set by dynamic theming", 10)],
		[drive.afterWakeMs, () => drive.logTip("swatch-disabled", true)],
		// A check box's label shows the check box's tip.
		[drive.stepMs, () => drive.hoverTip("Match app colors to the playing album.")],
		[drive.afterWakeMs, () => drive.logTip("check-box", false)],
		[drive.stepMs, () => drive.hoverTip("Match app colors to the playing album.", 0, 1)],
		[drive.afterWakeMs, () => drive.logTip("check-label", true)],
		// A changed value's reset button.
		[drive.stepMs, () => { const settings = drive.window.settingsWindow
			settings.openTab(settings.tabs.findIndex(tab => tab.title === "Album list"))
			settings.setValue(settings.rowOf("album_horizontal_spacing"), 20) }],
		[drive.stepMs, () => drive.hoverTip(drive.window.settingsWindow.resetTip(null, "Horizontal spacing"))],
		[drive.afterWakeMs, () => drive.logTip("reset", true)],
		// The colour picker's field, in the picker's own window.
		[drive.stepMs, () => { const settings = drive.window.settingsWindow
			settings.openTab(1)
			settings.setValue(drive.window.settingsWindow.dynamicThemeRow, false)
			settings.chooseColor(settings.rowOf("theme_accent_color")) }],
		[drive.stepMs, () => { drive.tipWindow = drive.window.settingsWindow.colorPicker
			drive.hoverTip("Click or drag to choose saturation and brightness. Hue and RGB can also be adjusted with the keyboard.") }],
		[drive.afterWakeMs, () => drive.logTip("picker", true)],
		[drive.stepMs, () => { drive.tipWindow = drive.window; drive.window.settingsWindow.colorPicker.reject() }],
		[drive.stepMs, () => drive.window.settingsWindow.openTab(0)],
		[drive.stepMs, () => drive.hoverTip("Make everything larger or smaller. Works on top of your display scale, and applies after a restart.")],
		[drive.afterWakeMs, () => drive.logTip("long", true)],
		[drive.stepMs, () => Qt.quit()]]

	// The settings' Restart now (route "restart"): a run at the normal scale picks 1.25x in the General tab, logs the
	// note, and restarts; the new run (same arguments, so the same route) started at 1.25x logs its scale and quits.
	readonly property real restartScale: 1.25
	function logRestart(name) {
		const settings = drive.window.settingsWindow
		console.log("restart " + JSON.stringify({name: name, active: uiScale.active,
			devicePixelRatio: drive.window.devicePixelRatio, saved: appSettings.value("ui_scale", null),
			pending: settings !== null ? settings.scalePending : null,
			note: settings !== null ? settings.rowText("scaleRestart") : null,
			enabled: settings !== null ? settings.actionEnabled("restartForScale") : null,
			requested: uiScale.restartRequested}))
	}
	readonly property var restartSteps: uiScale.active === drive.restartScale
		? [[drive.settleMs, () => { drive.logRestart("restarted"); appSettings.setValue("ui_scale", 1.0) }],
			[drive.stepMs, () => Qt.quit()]]
		: [[drive.settleMs, () => drive.window.editSettings()],
			[drive.stepMs, () => { drive.window.settingsWindow.openTab(0); drive.logRestart("settings opened") }],
			[drive.stepMs, () => { const settings = drive.window.settingsWindow
				settings.setValue(settings.rowOf("ui_scale"), drive.restartScale)
				drive.logRestart("scale chosen") }],
			[drive.stepMs, () => drive.window.settingsWindow.runAction("restartForScale", null)],
			// Not reached: the window closes and the app restarts.
			[drive.stepMs, () => drive.logRestart("still running")]]

	// The listening stats (route "stats", with XDG_DATA_HOME set to a folder of its own): the Stats tab as it opens
	// (with no plays, or the plays a check put there beforehand), Clear pressed once and twice; then an album of 20 s
	// tracks played until its first counts (half of it), a jump forward that adds nothing, Next (the first play
	// keeps its heard time) and the end of playback.
	// An album of 20 s tracks: a play counts after 10 s.
	readonly property string statsAlbum: "Mira Holt/Second Islands"
	readonly property int statsCountedMs: 11000
	// The recap (route "recap", with XDG_DATA_HOME holding reference-app's seeded stats file): last year's recap opens
	// by itself at start; each page is logged as reference-app/dump_recap.py logs the Python app's (at its size) and
	// pictured; Done fades out and closes. Then this year's from the settings, Back, Dismiss, and the close button.
	readonly property size recapSize: Qt.size(500, 552)
	readonly property int recapFadeMs: 2500
	readonly property int recapCloseMs: 2500
	// Drive runs are muted; the fades need a volume to show in.
	readonly property real recapHostVolume: 0.2
	function logRecap(name) {
		const recap = drive.window.recapWindow
		if (recap === null) {
			console.log("recap " + JSON.stringify({name: name, open: false, pending: listeningStats.pendingRecap() !== null,
				shownYear: appSettings.value("recap_shown_year", null), hostPlaying: playback.playing,
				volume: playback.volume}))
			return
		}
		const parts = []
		const visit = (item) => {
			if (item.objectName !== "" && item.visible && item.width > 0) {
				const part = {name: item.objectName, rect: drive.windowRect(item)}
				if (item.text !== undefined)
					part.text = item.text
				if (item.font !== undefined)
					part.font = [item.font.pixelSize, item.font.bold]
				if (item.color !== undefined)
					part.color = String(item.color)
				if (item.shownFaceColor !== undefined)
					part.face = [String(item.shownFaceColor), String(item.textColor), item.enabled, item.textSize]
				parts.push(part)
			}
			for (const child of item.children)
				visit(child)
		}
		visit(recap.contentItem)
		console.log("recap " + JSON.stringify({name: name, open: true, size: [recap.width, recap.height],
			least: [recap.minimumWidth, recap.minimumHeight], title: recap.title, titleColor: String(recap.titleColor),
			base: String(recap.baseColor), index: recap.pageIndex, count: recap.pages.length, music: recap.page.path,
			pages: [recap.left, recap.top, recap.innerWidth, recap.pagesHeight], closing: recap.closing,
			hostPlaying: playback.playing, hostVolume: playback.volume,
			light: [recapFactory.reflectionStart, recapFactory.reflectionEnd],
			view: [recapFactory.viewWidth, recapFactory.viewHeight], parts: parts}))
		recap.contentItem.grabToImage(result => {
			result.saveToFile(drive.folder + "/recap-" + name + ".png")
			console.log("shot", name)
		})
	}
	readonly property var recapSteps: {
		const recap = () => drive.window.recapWindow
		const pageSteps = (year) => {
			const steps = [[drive.grabMs, () => { recap().width = drive.recapSize.width; recap().height = drive.recapSize.height }]]
			for (let page = 0; page < 4; ++page) {
				if (page > 0)
					steps.push([drive.grabMs, () => recap().turn(1)])
				steps.push([drive.stepMs, () => drive.logRecap(year + "-page" + page)])
			}
			return steps
		}
		return [[drive.settleMs, () => drive.logRecap("pending")],
			...pageSteps(2025),
			[drive.grabMs, () => recap().turn(1)],
			[drive.grabMs, () => drive.logRecap("done-fading")],
			[drive.recapCloseMs, () => drive.logRecap("done")],
			[drive.grabMs, () => drive.window.showPendingRecap()],
			[drive.grabMs, () => drive.logRecap("pending-again")],
			// This year's, from the settings' Stats tab (shown_stats_period: this year).
			[drive.grabMs, () => { playback.volume = drive.recapHostVolume; drive.playFolder(drive.statsAlbum) }],
			[drive.stepMs, () => drive.window.editSettings()],
			[drive.stepMs, () => drive.window.settingsWindow.runAction("showRecap", null)],
			...pageSteps(2026),
			[drive.recapFadeMs, () => drive.logRecap("2026-page3-music")],
			[drive.grabMs, () => recap().turn(-1)],
			[drive.grabMs, () => drive.logRecap("2026-back")],
			[drive.grabMs, () => { recap().turn(-1); recap().turn(-1) }],
			[drive.grabMs, () => recap().goBack()],
			[drive.grabMs, () => drive.logRecap("dismiss-fading")],
			[drive.recapCloseMs, () => drive.logRecap("dismissed")],
			[drive.grabMs, () => drive.window.settingsWindow.runAction("showRecap", null)],
			[drive.stepMs, () => recap().close()],
			[drive.grabMs, () => drive.logRecap("close-fading")],
			[drive.recapCloseMs, () => drive.logRecap("closed")],
			[drive.grabMs, () => Qt.quit()]]
	}
	// The first time setup (route "firstrun", with settings that show no use yet): it opens by itself at start; at
	// each of reference-app/dump_first_run.py's sizes each step is logged as that logs the Python app's and pictured.
	// Then a colour and the buttons previewed and dropped (the library opens after), and the setup from the settings,
	// accepted, and the settings cancelled.
	readonly property var firstRunSizes: [Qt.size(900, 680), Qt.size(600, 680), Qt.size(900, 480), Qt.size(901, 680)]
	readonly property var firstRunKeys: ["theme_background_color", "theme_text_color", "selected_color_theme",
		"artwork_theme_enabled", "artwork_theme_mode", "ui_thickness", "corner_roundness", "button_sound_volume",
		"welcome_started", "welcome_complete", "browser_root", "folder"]
	function logFirstRun(name, picture) {
		const setup = drive.window.firstRunWindow
		const keys = {}
		for (const key of drive.firstRunKeys)
			keys[key] = appSettings.contains(key) ? appSettings.value(key) : null
		const state = {name: name, open: setup !== null, needed: drive.window.firstRunNeeded, keys: keys,
			root: folders.rootPath, albums: albums.count, background: String(Theme.background)}
		if (setup === null) {
			console.log("firstrun " + JSON.stringify(state))
			return
		}
		const parts = []
		const visit = (item) => {
			if (!item.visible)
				return
			if (item.objectName !== "" && item.width > 0) {
				const part = {name: item.objectName, rect: drive.windowRect(item), enabled: item.enabled}
				if (item.text !== undefined)
					part.text = item.text
				if (item.font !== undefined)
					part.font = [item.font.pixelSize, item.font.bold]
				if (item.color !== undefined)
					part.color = String(item.color)
				if (item.checked !== undefined)
					part.checked = item.checked
				if (item.value !== undefined && item.maximum !== undefined)
					part.value = [item.minimum ?? 0, item.maximum, item.value]
				parts.push(part)
			}
			for (const child of item.children)
				visit(child)
		}
		visit(setup.contentItem)
		Object.assign(state, {size: [setup.width, setup.height], title: setup.title, step: setup.step,
			choice: setup.choice, startChoice: setup.startChoice, scroll: [0, setup.scrollMaximum, setup.scroll],
			viewport: [setup.left, setup.top, setup.viewWidth, setup.areaHeight], parts: parts})
		console.log("firstrun " + JSON.stringify(state))
		if (picture)
			setup.contentItem.grabToImage(result => {
				result.saveToFile(drive.folder + "/first-run-" + name + ".png")
				console.log("shot", name)
			})
	}
	readonly property var firstRunSteps: {
		const setup = () => drive.window.firstRunWindow
		const steps = [[drive.settleMs, () => drive.logFirstRun("start", false)]]
		for (const size of drive.firstRunSizes) {
			const label = size.width + "x" + size.height
			steps.push([drive.grabMs, () => { setup().width = size.width; setup().height = size.height }])
			for (let step = 0; step < 3; ++step) {
				steps.push([drive.grabMs, () => setup().setStep(step)])
				steps.push([drive.stepMs, () => drive.logFirstRun(label + "-step" + step, true)])
			}
		}
		return steps.concat([
			[drive.grabMs, () => { setup().width = 900; setup().height = 680; setup().setStep(1); setup().pick("fixed_dark") }],
			[drive.stepMs, () => drive.logFirstRun("fixed-dark", true)],
			[drive.grabMs, () => { setup().setStep(2); appSettings.setValue("ui_thickness", 0) }],
			[drive.stepMs, () => drive.logFirstRun("flat", true)],
			[drive.grabMs, () => setup().reject()],
			[drive.settleMs, () => drive.logFirstRun("rejected", false)],
			[drive.grabMs, () => drive.window.editSettings()],
			[drive.stepMs, () => drive.window.settingsWindow.runAction("firstTimeSetup", null)],
			[drive.stepMs, () => drive.logFirstRun("from-settings", false)],
			[drive.grabMs, () => { setup().pick("dark"); appSettings.setValue("corner_roundness", 80) }],
			[drive.stepMs, () => { setup().advance(); setup().advance(); setup().advance() }],
			[drive.stepMs, () => drive.logFirstRun("accepted", false)],
			[drive.grabMs, () => console.log("firstrun-settings " + JSON.stringify({
				mode: drive.window.settingsWindow.values["artwork_theme_mode"],
				roundness: drive.window.settingsWindow.values["corner_roundness"]}))],
			[drive.grabMs, () => drive.window.settingsWindow.reject()],
			[drive.stepMs, () => drive.logFirstRun("settings-cancelled", false)],
			[drive.grabMs, () => Qt.quit()]])
	}
	// Check for updates (route "updates", with --releases naming a made-up release list): the Updates row's note and
	// button after checking, and, in a build that installs updates, after installing (the app restarts; the restarted
	// run finds the marker file the update brought and logs what is left of the old files).
	readonly property string updateMarker: "update-marker.txt"
	function logUpdates(name) {
		const settings = drive.window.settingsWindow
		const buttonRow = {action: "checkForUpdates"}
		console.log("updates " + JSON.stringify({name: name, canInstall: appUpdates.canInstall,
			version: appUpdates.version, note: settings !== null ? settings.rowText("version", 0) : null,
			button: settings !== null ? (settings.actionText(buttonRow) ?? "Check for updates") : null,
			enabled: settings !== null ? settings.actionEnabled("checkForUpdates") : null,
			marker: folderListing.isFile(appUpdates.installFolder + "/" + drive.updateMarker),
			leftovers: folderListing.isFile(appUpdates.installFolder + "/.replaced-files")}))
	}
	readonly property var updateSteps: {
		if (folderListing.isFile(appUpdates.installFolder + "/" + drive.updateMarker))
			return [[drive.stepMs, () => drive.logUpdates("restarted")], [drive.grabMs, () => Qt.quit()]]
		return [[drive.settleMs, () => drive.window.editSettings()],
			[drive.grabMs, () => drive.logUpdates("opened")],
			[drive.grabMs, () => { drive.window.settingsWindow.runAction("checkForUpdates", null);
				drive.logUpdates("checking") }],
			[drive.stepMs, () => drive.logUpdates("checked")],
			[drive.grabMs, () => { drive.window.settingsWindow.runAction("checkForUpdates", null);
				drive.logUpdates("second press") }],
			[drive.stepMs, () => drive.logUpdates("after second press")],
			[drive.grabMs, () => Qt.quit()]]
	}
	readonly property int statsJumpMs: 15000
	readonly property int statsShortMs: 3000
	function logStats(name) {
		const settings = drive.window.settingsWindow
		const summary = listeningStats.summary(null)
		console.log("stats " + JSON.stringify({name: name, years: listeningStats.years(), allTime: {plays: summary.plays,
			seconds: Math.round(summary.seconds), differentSongs: summary.differentSongs, songs: summary.songs,
			albums: summary.albums, genres: summary.genres}, position: playback.positionMs,
			tab: settings === null ? null : {periods: settings.statsPeriodOptions.map(option => option.label),
				shown: settings.shownStatsPeriod, text: settings.rowText("stats"),
				recap: settings.actionEnabled("showRecap"),
				clear: settings.actionText({action: "clearStats"})}}))
	}
	readonly property var statsSteps: {
		const settings = () => drive.window.settingsWindow
		const statsTab = () => settings().tabs.findIndex(tab => tab.title === "Stats")
		return [[drive.settleMs, () => drive.window.editSettings()],
			[drive.stepMs, () => { settings().openTab(statsTab()); drive.logStats("opened")
				for (const year of [null, 2026, 2025])
					console.log("stats summary " + JSON.stringify(Object.assign(listeningStats.summary(year), {year: year}))) }],
			[drive.stepMs, () => drive.shot("stats-opened")],
			[drive.grabMs, () => { settings().setValue({optionsId: "statsPeriods"}, "all")
				drive.logStats("all time") }],
			[drive.stepMs, () => { settings().runAction("clearStats", null); drive.logStats("clear once") }],
			[drive.stepMs, () => { settings().runAction("clearStats", null); drive.logStats("cleared") }],
			[drive.stepMs, () => settings().accept()],
			[drive.stepMs, () => { drive.playFolder(drive.statsAlbum); drive.logStats("playing") }],
			[drive.statsCountedMs, () => drive.logStats("counted")],
			[0, () => playback.seek(playback.positionMs + drive.statsJumpMs - drive.statsCountedMs)],
			[drive.statsShortMs, () => drive.logStats("jumped")],
			[0, () => playback.next()],
			[drive.statsShortMs, () => drive.logStats("next")],
			[0, () => playback.finish()],
			[drive.stepMs, () => drive.logStats("finished")],
			[0, () => { drive.window.editSettings(); settings().openTab(statsTab()) }],
			[drive.stepMs, () => drive.logStats("reopened")],
			[drive.stepMs, () => Qt.quit()]]
	}

	// The media controls (route "mpris", on screen, so the app joins the session bus): the first album plays, and what
	// the app does is logged every tick ("mpris {...}") while a script outside calls its MPRIS methods with busctl.
	readonly property int mprisTickMs: 250
	readonly property int mprisRunMs: 16000
	Timer {
		running: driveRoute === "mpris"
		repeat: true
		interval: drive.mprisTickMs
		onTriggered: console.log("mpris " + JSON.stringify({track: playback.trackIndex, playing: playback.playing,
			position: playback.positionMs, volume: drive.window.transportItem.volumePercent,
			active: drive.window.active, visibility: drive.window.visibility}))
	}
	readonly property var mprisSteps: [[drive.settleMs, () => playback.playAlbum(albums.album(0), 0)],
		[drive.mprisRunMs, () => drive.window.close()]]

	// The last run's session and place put back at start (route "session", as dump_session.py; the settings hold
	// them): every tick for the first seconds, what is open, the track, its place, the colours, the albums' and
	// folders' place ("session {...}"), and pictures at some moments (session-<ms>).
	readonly property int sessionTickMs: 50
	readonly property var sessionShots: [300, 600, 1000, 1500, 2000, 3000]
	property double sessionStart: Date.now()
	property var sessionShotsLeft: drive.sessionShots.slice()
	function logSession() {
		const elapsed = Date.now() - drive.sessionStart
		const open = drive.window.albumViewItem.album
		const booklet = drive.window.albumViewItem.booklet
		const tree = drive.window.folderTreeItem
		const grid = drive.window.albumGridItem
		console.log("session " + JSON.stringify({ms: elapsed, viewed: open !== null ? open.key : null,
			track: playback.trackIndex, playing: playback.playing, position: playback.positionMs,
			duration: playback.durationMs, volume: drive.window.transportItem.volumePercent,
			paper: booklet !== null ? booklet.paperAmount : null, background: String(themeColors.background),
			focus: grid.focusKey, count: albums.count, gridScroll: grid.scrollValue, gridMax: grid.scrollMaximum,
			folder: albums.folder, treeScroll: Math.round(tree.scrollValue), treeMax: tree.scrollMaximum,
			namesHidden: tree.namesHidden, open: tree.openFolders(), place: [drive.window.x, drive.window.y,
			drive.window.width, drive.window.height, drive.window.visibility]}))
		while (drive.sessionShotsLeft.length > 0 && elapsed >= drive.sessionShotsLeft[0])
			drive.shot("session-" + String(drive.sessionShotsLeft.shift()).padStart(5, "0"))
	}
	Timer {
		running: driveRoute === "session"
		repeat: true
		interval: drive.sessionTickMs
		triggeredOnStart: true
		onTriggered: drive.logSession()
	}
	// drive/session_size in the settings (width and height): the window's size from the start, as dump_session.py's.
	// The route ends by closing the window, which saves the session (onClosing).
	function sizeForSession() {
		const size = String(appSettings.value("drive/session_size", ""))
		if (driveRoute === "session" && size !== "")
			drive.resize(Number(size.split(" ")[0]), Number(size.split(" ")[1]))
	}
	// After the pictures, Play: the restored track goes on from its place (logged as it plays).
	readonly property int sessionPlayMs: 3100
	readonly property int sessionPlayedMs: 600
	readonly property var sessionSteps: [[drive.sessionPlayMs, () => playback.togglePlay()],
		[drive.sessionPlayedMs, () => drive.window.close()]]

	// The music folder picker's edge fades (route "pickerfades", on screen, as dump_picker_fades.py): the picker over
	// the settings on /usr/share, its list at the top, the middle and the end, each logged ("picker fades {...}") and
	// pictured (picker-fade-<place>) once the fades have settled.
	readonly property string pickerFadeFolder: "/usr/share"
	readonly property int fadeSettleMs: 900
	function logPickerFades(place) {
		const picker = drive.window.settingsWindow.picker
		const fades = ["topFade", "bottomFade"].map(name => {
			const fade = drive.findNamed(picker.contentItem, name)
			return {name: name, rect: drive.windowRect(fade), shown: fade.visible, opacity: fade.opacity}
		})
		console.log("picker fades " + JSON.stringify({place: place, dialog: [picker.width, picker.height],
			list: drive.windowRect(drive.findNamed(picker.contentItem, "folderList")), topRow: picker.topRow,
			maximum: picker.layout.maximum, fades: fades}))
		drive.dialogShot(picker, "picker-fade-" + place)
	}
	readonly property var pickerFadeSteps: {
		const picker = () => drive.window.settingsWindow.picker
		const steps = [[drive.settleMs, () => drive.window.editSettings()],
			[drive.grabMs, () => { drive.window.settingsWindow.chooseLibrary(); picker().openDirectory(drive.pickerFadeFolder) }],
			[drive.settleMs, () => drive.logPickerFades("top")]]
		for (const place of ["middle", "end"]) {
			steps.push([drive.grabMs, () => picker().scrollTo(place === "middle" ? Math.floor(picker().layout.maximum / 2)
				: picker().layout.maximum)])
			steps.push([drive.fadeSettleMs, () => drive.logPickerFades(place)])
		}
		steps.push([drive.grabMs, () => Qt.quit()])
		return steps
	}
	// The folder picker's drives step (route "pickerdrives"): the picker on the top of a drive, Up to the drives
	// list, and the first drive opened, each logged ("picker drives {...}") and pictured (picker-drives-<step>).
	function logPickerDrives(step) {
		const picker = drive.window.settingsWindow.picker
		console.log("picker drives " + JSON.stringify({step: step, directory: picker.directory,
			showingDrives: picker.showingDrives, names: picker.names, paths: picker.drivePaths,
			selectable: picker.selectable, upEnabled: picker.placeEnabled("Up")}))
		drive.dialogShot(picker, "picker-drives-" + step)
	}
	readonly property var pickerDriveSteps: {
		const picker = () => drive.window.settingsWindow.picker
		return [[drive.settleMs, () => drive.window.editSettings()],
			[drive.grabMs, () => { drive.window.settingsWindow.chooseLibrary(); picker().openDirectory("/") }],
			[drive.settleMs, () => drive.logPickerDrives("top")],
			[drive.grabMs, () => picker().openPlace("Up")],
			[drive.settleMs, () => drive.logPickerDrives("drives")],
			[drive.grabMs, () => picker().openDirectory(picker().drivePaths[0])],
			[drive.settleMs, () => drive.logPickerDrives("opened")],
			[drive.grabMs, () => Qt.quit()]]
	}

	// The arrows with nothing playing (route "arrowsidle", offscreen): Down from the file browser's last folder.
	readonly property var arrowIdleSteps: {
		const press = (key, name) => [drive.keyStepMs, () => { drive.pressKey(key); drive.logArrows(name) }]
		return [[drive.settleMs, () => drive.window.openFolder(folders.rootPath + "/Paper Lanterns")],
			[drive.stepMs, () => { KeyboardFocus.byKeys = true; drive.window.folderTreeItem.view.forceActiveFocus(Qt.TabFocusReason)
				drive.logArrows("tree") }],
			press(Qt.Key_End, "tree end"), press(Qt.Key_Down, "tree down edge"), press(Qt.Key_Right, "right"),
			press(Qt.Key_Down, "grid down"), press(Qt.Key_Down, "grid down edge"), press(Qt.Key_Up, "volume up"),
			press(Qt.Key_Left, "grid left"), press(Qt.Key_Left, "grid left edge"), press(Qt.Key_Down, "tree down again"),
			press(Qt.Key_Left, "volume left"), press(Qt.Key_Right, "volume right"),
			[drive.stepMs, () => Qt.quit()]]
	}

	// Pictures of the sliders' focus and edit marks (route "arrowshots", on screen: pictures need it; no keys pressed,
	// the focus and the edits set as the keys set them).
	readonly property var arrowShotSteps: {
		const transport = () => drive.window.transportItem
		const timeline = () => drive.findNamed(transport(), "timeline")
		const volume = () => drive.findNamed(transport(), "volumeSlider")
		const focusOn = (item) => { KeyboardFocus.byKeys = true; item.forceActiveFocus(Qt.TabFocusReason) }
		const halfVolume = 0.25
		const editStepsMs = 20000
		return [[drive.settleMs, () => drive.window.openFolder(folders.rootPath + "/Paper Lanterns")],
			[drive.stepMs, () => { playback.volume = halfVolume; playback.playAlbum(albums.album(0), 0) }],
			[drive.stepMs, () => playback.togglePlay()],
			[drive.stepMs, () => focusOn(timeline())],
			[drive.keyStepMs, () => drive.shot("arrowshots-timeline-focus")],
			[0, () => { timeline().heldValue = timeline().value + editStepsMs; timeline().held = true; timeline().editing = true }],
			[drive.keyStepMs, () => drive.shot("arrowshots-timeline-editing")],
			[0, () => { timeline().editing = false; timeline().held = false; focusOn(volume()) }],
			[drive.keyStepMs, () => drive.shot("arrowshots-volume-focus")],
			[0, () => { volume().editValue = volume().value - 10; volume().editing = true }],
			[drive.keyStepMs, () => drive.shot("arrowshots-volume-editing")],
			[drive.stepMs, () => Qt.quit()]]
	}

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
	// A menu taller than its window (route "tallmenu", the user's choice: its rows scroll by finger or wheel, the
	// search bar staying): the album menu in a window shorter than it, a wheel notch down over its rows, the arrows to
	// its last item, then its Sort order options in a window shorter than them, each logged ("tall menu {...}") and
	// pictured.
	readonly property var tallMenuSize: Qt.size(900, 220)
	readonly property var shorterMenuSize: Qt.size(900, 190)
	function logTallMenu(name) {
		const menu = drive.window.contextMenuItem
		const rows = drive.findNamed(menu, "menuRows")
		const sortRows = drive.findNamed(menu, "sortRows")
		const sortPanel = drive.findNamed(menu, "sortPanel")
		console.log("tall menu " + JSON.stringify({name: name, window: [drive.window.width, drive.window.height],
			panel: drive.windowRect(menu.panelItem), fullHeight: menu.panelHeight, rows: drive.windowRect(rows),
			position: rows.position, maximum: rows.maximum, activeIndex: menu.activeIndex,
			sortRow: drive.windowRect(drive.findNamed(menu, "sortRow")),
			sortPanel: sortPanel.visible ? drive.windowRect(sortPanel) : null,
			sortPosition: sortRows.position, sortMaximum: sortRows.maximum}))
	}
	readonly property var tallMenuSteps: {
		const menu = () => drive.window.contextMenuItem
		const grid = () => drive.window.albumGridItem
		const rowsMiddle = () => {
			const rect = drive.windowRect(drive.findNamed(menu(), "menuRows"))
			return Qt.point(rect[0] + rect[2] / 2, rect[1] + rect[3] / 2)
		}
		const notch = 120
		return [[drive.settleMs, () => drive.resize(drive.tallMenuSize.width, drive.tallMenuSize.height)],
			[drive.settleMs, () => drive.window.showAlbumMenu(Qt.point(grid().x + drive.menuPointInset,
				grid().y + drive.menuPointInset), 0)],
			[drive.stepMs, () => { drive.logTallMenu("opened"); drive.shot("tall-menu-top") }],
			[0, () => KeyPresses.scroll(drive.window, rowsMiddle(), 0, -notch, 0)],
			[drive.stepMs, () => { drive.logTallMenu("wheel down"); drive.shot("tall-menu-wheel") }],
			[0, () => KeyPresses.scroll(drive.window, rowsMiddle(), 0, notch, 0)],
			[drive.stepMs, () => drive.logTallMenu("wheel up")],
			[0, () => { drive.pressKey(Qt.Key_Up) }],
			[drive.stepMs, () => { drive.logTallMenu("up to the last item"); drive.shot("tall-menu-last") }],
			[0, () => { drive.pressKey(Qt.Key_Down) }],
			[drive.stepMs, () => drive.logTallMenu("down round to the search")],
			[0, () => menu().close()],
			[0, () => drive.resize(drive.shorterMenuSize.width, drive.shorterMenuSize.height)],
			[drive.settleMs, () => drive.window.showAlbumMenu(Qt.point(grid().x + drive.menuPointInset,
				grid().y + drive.menuPointInset), 0)],
			[0, () => menu().openSortMenu(true)],
			[drive.stepMs, () => { drive.logTallMenu("sort options"); drive.shot("tall-menu-sort") }],
			[0, () => drive.pressKey(Qt.Key_Down)],
			[drive.stepMs, () => { drive.logTallMenu("sort options down"); drive.shot("tall-menu-sort-down") }],
			[0, () => menu().close()],
			[drive.grabMs, () => Qt.quit()]]
	}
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
			// The album size changes once Space starts its edit (the user's design), and Space again ends it.
			[drive.grabMs, () => { drive.findNamed(menu(), "menuZoom").forceActiveFocus(Qt.TabFocusReason)
				drive.pressKey(Qt.Key_Space); drive.pressKey(Qt.Key_PageUp); drive.pressKey(Qt.Key_Space) }],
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
			continuous_playback: appSettings.value("continuous_playback", "unset"),
			systemTheme: Theme.systemTheme(),
			colors: Object.values(Theme.colorKeys).map(key => appSettings.value(key, "unset")),
			shown: drive.window.settingsWindow?.settingRows.filter(row => Object.values(Theme.colorKeys).includes(row.key))
				.map(row => String(drive.window.settingsWindow.swatchValue(row)))}))
		return [[drive.settleMs, () => drive.window.editSettings()],
			[drive.stepMs, () => {
				const settings = drive.window.settingsWindow
				settings.setSliderPosition(find("case_speed"), 150)
				settings.setValue(find("continuous_playback"), false)
				settings.setValue(find("theme_background_color"), "#123456")
				settings.setValue(find("theme_text_color"), "#abcdef")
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
		// The folder tree's keys, from the first Tab (which reaches the tree first). Right goes on to the albums and
		// Left from their first column back (the arrows between controls, the user's design).
		steps.push([drive.stepMs, () => drive.pressKey(Qt.Key_Tab)])
		const treeKeys = [["down", Qt.Key_Down], ["down", Qt.Key_Down], ["right", Qt.Key_Right], ["left", Qt.Key_Left],
			["return", Qt.Key_Return], ["down", Qt.Key_Down], ["space", Qt.Key_Space], ["left", Qt.Key_Left],
			["enter", Qt.Key_Enter], ["space", Qt.Key_Space], ["end", Qt.Key_End], ["home", Qt.Key_Home]]
		for (const [name, key] of treeKeys)
			steps.push([drive.stepMs, () => {
				drive.pressKey(key)
				const tree = drive.window.folderTreeItem.view
				const chosenRow = tree.rowAtIndex(folders.indexOf(albums.folder))
				console.log("tree key " + JSON.stringify({key: name, folder: albums.folder.split("/Music")[1] ?? albums.folder,
					open: chosenRow >= 0 ? tree.isExpanded(chosenRow) : null, playing: playback.playing,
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
			album_horizontal_spacing: 40, album_vertical_spacing: 40}},
		// The Font setting: a system font with Regular and Bold faces, and a bundled marker font (only Regular).
		{name: "font-system", values: {ui_font: "system:Liberation Sans"}},
		{name: "font-marker", values: {ui_font: "handwriting/AlbumMarker01-Regular.ttf"}}]
	readonly property var styleKeys: ["ui_font", "ui_thickness", "corner_roundness", "main_font_size", "button_font_scale",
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
	// The status bar (route "statusbar"), at the times dump_status_bar.py looks: before, shown (a message for 1 s),
	// fading and after; then an "open in file manager" failure and, with --music naming a library whose first
	// album's track is not audio, a playback error.
	readonly property string statusMessage: "Playback error: The file could not be read."
	function logStatus(name) {
		const main = drive.window
		const bar = main.statusBarItem
		console.log("status " + JSON.stringify({name: name, window: [main.width, main.height], bar_visible: bar.visible,
			bar: drive.windowRect(bar), play: drive.windowRect(main.transportItem.playItem),
			grid: drive.windowRect(main.albumGridItem), message: bar.message, opacity: Math.round(bar.opacity * 1000) / 1000}))
		if (name !== "open folder failed" && name !== "playback failed")
			drive.shot("status-" + main.width + "x" + main.height + "-" + name)
	}
	readonly property var statusBarSteps: [
		[drive.settleMs, () => drive.window.openFolder(folders.rootPath)],
		[drive.settleMs, () => drive.logStatus("before")],
		[100, () => drive.window.statusBarItem.showMessage(drive.statusMessage, 1000)],
		[400, () => drive.logStatus("shown")],
		[850, () => drive.logStatus("fading")],
		[800, () => drive.logStatus("after")],
		[drive.stepMs, () => drive.window.openInFileManager(folders.rootPath + "/no such folder", "")],
		[drive.stepMs, () => drive.logStatus("open folder failed")],
		[drive.stepMs, () => { drive.window.statusBarItem.clearMessage(); playback.playAlbum(albums.album(0), 0) }],
		[drive.settleMs * 3, () => drive.logStatus("playback failed")],
		[drive.grabMs, () => Qt.quit()]]
	// The blank sleeve a case shows until its art is decoded (route "loadingsleeve", on screen, with --music naming a
	// library whose covers include one that cannot be decoded, so it keeps the blank sleeve): the grid, and each
	// album's artwork address.
	readonly property var loadingSleeveSteps: [
		[drive.settleMs, () => drive.window.openFolder(folders.rootPath + "/Test Artist")],
		[drive.settleMs, () => {
			for (let row = 0; row < albums.count; ++row)
				console.log("loading sleeve " + JSON.stringify({title: albums.album(row).title, artworkUrl: albums.album(row).artworkUrl}))
			drive.shot("loading-sleeve-grid")
		}],
		// A case texture whose art never loads (an address nothing answers), as a case shows while its art decodes.
		[drive.grabMs, () => {
			drive.loadingTexture = loadingTextureComponent.createObject(drive.window.contentItem,
				{textureData: factory.texture("", "image://artwork/never"), useLayer: false})
		}],
		[drive.settleMs, () => drive.loadingTexture.grabToImage(result => {
			result.saveToFile(drive.folder + "/loading-texture.png")
			console.log("loading sleeve texture " + JSON.stringify({width: drive.loadingTexture.width,
				height: drive.loadingTexture.height}))
		}, Qt.size(drive.loadingTexture.width, drive.loadingTexture.height))],
		[drive.grabMs, () => Qt.quit()]]
	property Item loadingTexture: null
	Component {
		id: loadingTextureComponent
		CaseTexture {}
	}
	// The album header while a scan runs (route "scancount", with --music naming a big library): its text each time
	// it changes, looked at every scanCountLookMs until the scan ends.
	readonly property int scanCountLookMs: 20
	readonly property int scanCountLooks: 1500
	property string lastScanCount: ""
	readonly property var scanCountSteps: {
		const steps = [[drive.settleMs, () => albums.scan(folders.rootPath)]]
		for (let look = 0; look < drive.scanCountLooks; ++look)
			steps.push([drive.scanCountLookMs, () => {
				const text = drive.window.albumHeaderItem.countText
				if (text !== drive.lastScanCount)
					console.log("scan count " + JSON.stringify({look: look, text: text, scanning: albums.scanning}))
				drive.lastScanCount = text
				if (!albums.scanning)
					Qt.quit()
			}])
		return steps
	}
	// Reaching the saved library (route "libraryprobe", with --music naming a folder the check script makes only a few
	// seconds in): the album header's note, the status bar and the open folder, once a second for 16 s.
	readonly property int libraryProbeLooks: 16
	readonly property var libraryProbeSteps: {
		const steps = []
		for (let look = 0; look < drive.libraryProbeLooks; ++look)
			steps.push([1000, () => console.log("library probe " + JSON.stringify({second: look + 1,
				note: drive.window.albumHeaderItem.countText, status: drive.window.statusBarItem.message,
				folder: albums.folder, albums: albums.count, skipped: albums.skippedFolders}))])
		steps.push([drive.grabMs, () => Qt.quit()])
		return steps
	}
	// The button icon size setting applied live (route "buttoniconsizes", only with a copy of the config: it saves
	// it), at the sizes dump_button_icon_size.py shows: the transport's rects and a picture of the main window.
	readonly property var comparedButtonIconSizes: [8, 28, 60]
	readonly property var buttonIconSizeSteps: {
		const steps = [[drive.settleMs, () => drive.window.openFolder(folders.rootPath)]]
		for (const size of drive.comparedButtonIconSizes) {
			steps.push([drive.grabMs, () => appSettings.setValue("button_icon_size", size)])
			steps.push([drive.settleMs, () => {
				const transport = drive.window.transportItem
				console.log("button icon size main " + JSON.stringify({icon_size: size,
					play: drive.windowRect(transport.playItem), previous: drive.windowRect(transport.previousItem),
					next: drive.windowRect(transport.nextItem)}))
				drive.shot("main-icon-" + size)
			}])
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
	readonly property int tabArrowHeight: 700
	readonly property int springSettleMs: 900
	// The settings action row's paging (route "actionarrows"), beside dump_overflow_arrows.py's "actions" lines: at
	// button sizes 44 and 72 the main window (holding the settings) at several widths, then at 320 scrolled right and
	// left. (The main window is at least 320 wide, so Python's 280 has no counterpart.)
	readonly property var actionArrowWidths: [480, 400, 360, 320]
	function logActions(size, name) {
		const settings = drive.window.settingsWindow
		const pager = settings.actionPager
		const rectOf = (objectName) => {
			const item = drive.findNamed(settings, objectName)
			if (!item || !item.visible || (item.shown !== undefined && !item.shown))
				return null
			const at = item.mapToItem(null, 0, 0)
			return [at.x, at.y, item.width, item.height]
		}
		console.log("action arrows " + JSON.stringify({size: size, name: name, window: [drive.window.width, drive.window.height],
			viewport: [settings.actionViewportLeft, settings.actionViewportWidth], count: settings.actionLeft > 0,
			buttons: ["back", "cancel", "ok"].map(objectName => [objectName, rectOf(objectName)]),
			pager: [pager.start, pager.end, pager.leftArrow, pager.rightArrow, Math.round(pager.offset * 10) / 10, pager.room],
			extents: pager.extents, left: rectOf("scrollControlsLeft"), right: rectOf("scrollControlsRight")}))
		drive.shot("actions-" + size + "-" + name)
	}
	function clickActionArrow(objectName) {
		drive.findNamed(drive.window.settingsWindow, objectName).clicked()
	}
	property var actionArrowSteps: {
		const steps = []
		for (const size of [44, 72]) {
			steps.push([drive.settleMs, () => appSettings.setValue("button_size", size)])
			steps.push([drive.stepMs, () => drive.window.editSettings()])
			for (const width of drive.actionArrowWidths) {
				steps.push([drive.stepMs, () => {
					drive.window.width = width
					drive.window.height = drive.tabArrowHeight
				}])
				steps.push([drive.stepMs, () => drive.logActions(size, "w" + width)])
			}
			steps.push([drive.grabMs, () => drive.clickActionArrow("scrollControlsRight")])
			steps.push([drive.springSettleMs, () => drive.logActions(size, "w320-right")])
			steps.push([drive.grabMs, () => drive.clickActionArrow("scrollControlsLeft")])
			steps.push([drive.springSettleMs, () => drive.logActions(size, "w320-left")])
			steps.push([drive.grabMs, () => drive.window.settingsWindow.reject()])
		}
		steps.push([drive.stepMs, () => Qt.quit()])
		return steps
	}
	// The settings action row's newcomers springing up (route "actionpop", as reference-app/dump_action_pop.py): at
	// button size 72, from 320 wide (paging: Cancel's page) to 400, from 320 scrolled right (OK's page) to 400, and
	// back to 320; each button's growth sampled each frame for popSampleFrames frames ("action pop {...}").
	property var actionPopSamples: ({})
	property string actionPopName: ""
	FrameAnimation {
		id: actionPopSampler
		running: false
		onTriggered: {
			const settings = drive.window.settingsWindow
			for (const button of settings.actionPager.items)
				drive.actionPopSamples[button.text].push(Math.round(button.popGrowth * 1000) / 1000)
			if (drive.actionPopSamples["OK"].length >= drive.popSampleFrames) {
				actionPopSampler.stop()
				console.log("action pop " + JSON.stringify({name: drive.actionPopName,
					page: [settings.actionPager.start, settings.actionPager.end], growth: drive.actionPopSamples}))
			}
		}
	}
	function sampleActionPop(name, width) {
		drive.actionPopName = name
		drive.actionPopSamples = ({})
		for (const button of drive.window.settingsWindow.actionPager.items)
			drive.actionPopSamples[button.text] = []
		drive.window.width = width
		actionPopSampler.start()
	}
	// The same in a dialog's PagedRow (route "placespop"): the folder picker's Up / Home / Music row narrowed until it
	// pages, then widened ("places pop {...}").
	property var placesPopSamples: ({})
	property string placesPopName: ""
	FrameAnimation {
		id: placesPopSampler
		running: false
		onTriggered: {
			const row = drive.findNamed(drive.window.settingsWindow.picker.contentItem, "placesRow")
			for (const button of row.pager.items)
				drive.placesPopSamples[button.text].push(Math.round(button.popGrowth * 1000) / 1000)
			if (drive.placesPopSamples["Up"].length >= drive.popSampleFrames) {
				placesPopSampler.stop()
				console.log("places pop " + JSON.stringify({name: drive.placesPopName,
					page: [row.pager.start, row.pager.end], growth: drive.placesPopSamples}))
			}
		}
	}
	function samplePlacesPop(name, width) {
		const picker = drive.window.settingsWindow.picker
		const row = drive.findNamed(picker.contentItem, "placesRow")
		drive.placesPopName = name
		drive.placesPopSamples = ({})
		for (const button of row.pager.items)
			drive.placesPopSamples[button.text] = []
		picker.width = width
		placesPopSampler.start()
	}
	readonly property int placesPopNarrow: 260
	readonly property int placesPopWide: 600
	readonly property var placesPopSteps: [
		[drive.settleMs, () => drive.window.editSettings()],
		[drive.grabMs, () => drive.window.settingsWindow.chooseLibrary()],
		[drive.settleMs, () => { drive.window.settingsWindow.picker.width = drive.placesPopNarrow }],
		[drive.springSettleMs, () => {
			const row = drive.findNamed(drive.window.settingsWindow.picker.contentItem, "placesRow")
			console.log("places narrow " + JSON.stringify([row.pager.start, row.pager.end, row.width]))
			drive.samplePlacesPop("narrow-to-wide", drive.placesPopWide)
		}],
		[drive.settleMs, () => Qt.quit()],
	]
	readonly property int actionPopSize: 72
	readonly property int actionPopNarrow: 320
	readonly property int actionPopWide: 400
	readonly property var actionPopSteps: [
		[drive.settleMs, () => appSettings.setValue("button_size", drive.actionPopSize)],
		[drive.stepMs, () => drive.window.editSettings()],
		[drive.settleMs, () => { drive.window.width = drive.actionPopNarrow; drive.window.height = drive.tabArrowHeight }],
		[drive.springSettleMs, () => drive.sampleActionPop("320-to-400", drive.actionPopWide)],
		[drive.settleMs, () => { drive.window.width = drive.actionPopNarrow }],
		[drive.springSettleMs, () => drive.clickActionArrow("scrollControlsRight")],
		[drive.settleMs, () => drive.sampleActionPop("320-right-to-400", drive.actionPopWide)],
		[drive.settleMs, () => drive.sampleActionPop("400-to-320", drive.actionPopNarrow)],
		[drive.settleMs, () => Qt.quit()],
	]
	// The custom order (route "customsort"): the library's albums in the custom order, then real mouse drags (press,
	// moves with the button held, release): the first album onto the third's cell, the third from last onto no album (the
	// last place, the albums scrolled to their end), the first dropped outside the albums (nothing moves), a drag cancelled by
// Escape (nothing moves); after each the order and the saved list, with
	// pictures mid-drag and mid-glide; then the folder read again, and another sort and back, keep the order.
	readonly property int dragMoveSteps: 6
	readonly property int dragStepMs: 30
	readonly property int glideShotMs: 120
	// The album dragged to the end: the third from last (on screen with the albums scrolled to their end).
	readonly property int endDragFromLast: 3
	function customOrderLog(name) {
		const titles = []
		for (let row = 0; row < albums.count; ++row)
			titles.push(albums.album(row).title)
		const grid = drive.window.albumGridItem
		const moved = []
		for (const key in grid.cells)
			if (grid.cells[key].lift !== 0 || grid.cells[key].tilt !== 0)
				moved.push([key.split("/").pop(), grid.cells[key].lift, grid.cells[key].tilt])
		console.log("custom order " + JSON.stringify({name: name, sort: albums.sortMode, titles: titles,
			dragging: grid.dragKey, hover: grid.hoverKey.split("/").pop(), hoverPoint: grid.hoverPoint, lifted: moved}))
	}
	function caseCentre(row) {
		const cell = drive.window.albumGridItem.cellOf(albums.album(row).key)
		const rect = cell.caseWindowRect()
		return Qt.point(rect.x + rect.width / 2, rect.y + rect.height / 2)
	}
	// A drag in steps from the point to the point, then the release (or the release left to a later step).
	function dragSteps(from, to, name, release) {
		const steps = [[drive.stepMs, () => KeyPresses.pressAt(drive.window, from())]]
		for (let step = 1; step <= drive.dragMoveSteps; ++step)
			steps.push([drive.dragStepMs, () => {
				const start = from(), end = to()
				KeyPresses.moveHeld(drive.window, Qt.point(start.x + (end.x - start.x) * step / drive.dragMoveSteps,
					start.y + (end.y - start.y) * step / drive.dragMoveSteps))
			}])
		steps.push([drive.grabMs, () => { drive.customOrderLog(name + "-held"); drive.shot(name + "-held") }])
		if (release !== false) {
			steps.push([drive.grabMs, () => KeyPresses.releaseAt(drive.window, to())])
			steps.push([drive.glideShotMs, () => { drive.customOrderLog(name + "-gliding"); drive.shot(name + "-gliding") }])
			steps.push([drive.stepMs, () => { drive.customOrderLog(name); drive.shot(name) }])
		}
		return steps
	}
	property var customSortSteps: {
		const grid = () => drive.window.albumGridItem
		// Beside the last row's case (the row is short and centred), the albums scrolled to their end: no album there.
		const emptyPlace = () => {
			const last = drive.caseCentre(albums.count - 1)
			return Qt.point(last.x - grid().cellWidth, last.y)
		}
		// An album on screen with the albums at their end.
		const nearEnd = () => drive.caseCentre(albums.count - drive.endDragFromLast)
		const outside = () => { const corner = grid().mapToItem(null, 0, 0); return Qt.point(corner.x - 40, corner.y + 40) }
		const steps = [[drive.settleMs, () => drive.window.openFolder(folders.rootPath)],
			[drive.settleMs, () => appSettings.albumSort = "custom"],
			[drive.stepMs, () => { drive.customOrderLog("start"); drive.shot("start") }]]
		steps.push(...drive.dragSteps(() => drive.caseCentre(0), () => drive.caseCentre(2), "first-onto-third"))
		steps.push([drive.stepMs, () => grid().scrollTo(grid().scrollMaximum)])
		steps.push(...drive.dragSteps(nearEnd, emptyPlace, "near-end-to-end"))
		steps.push([drive.stepMs, () => grid().scrollTo(0)])
		steps.push(...drive.dragSteps(() => drive.caseCentre(0), outside, "outside"))
		// Escape while held cancels: the release over the third album that follows moves nothing.
		steps.push(...drive.dragSteps(() => drive.caseCentre(0), () => drive.caseCentre(2), "escape", false))
		steps.push([drive.stepMs, () => drive.pressKey(Qt.Key_Escape)],
			[drive.stepMs, () => { drive.customOrderLog("escape-pressed"); drive.shot("escape-pressed") }],
			[drive.stepMs, () => KeyPresses.releaseAt(drive.window, drive.caseCentre(2))],
			[drive.settleMs, () => drive.customOrderLog("escape-released")])
		steps.push([drive.stepMs, () => drive.window.openFolder(folders.rootPath + "/" + drive.comparedFolder)],
			[drive.settleMs, () => drive.window.openFolder(folders.rootPath)],
			[drive.settleMs, () => drive.customOrderLog("read-again")],
			[drive.stepMs, () => appSettings.albumSort = "alphabetical"],
			[drive.stepMs, () => drive.customOrderLog("alphabetical")],
			[drive.stepMs, () => appSettings.albumSort = "custom"],
			[drive.stepMs, () => drive.customOrderLog("custom-again")],
			// A click with no drag still opens the album.
			[drive.stepMs, () => KeyPresses.click(drive.window, drive.caseCentre(0))],
			[drive.settleMs, () => console.log("custom order click " + JSON.stringify({opened:
				drive.window.albumViewItem.album?.title ?? null, first: albums.album(0).title}))],
			[drive.stepMs, () => drive.window.closeAlbum()],
			// No drag in another sort: the press and moves leave the order alone.
			[drive.stepMs, () => appSettings.albumSort = "alphabetical"])
		steps.push(...drive.dragSteps(() => drive.caseCentre(0), () => drive.caseCentre(2), "alphabetical-drag"))
		steps.push([drive.stepMs, () => console.log("saved order " + JSON.stringify(albums.savedCustomOrder()))])
		steps.push([drive.stepMs, () => Qt.quit()])
		return steps
	}
	// Text buttons at narrow widths (route "buttontext"): every shown text button under a window's content with its
	// set text size, the drawn text's scale (1 unless the last resort shrank it), its width and least width and its
	// rect; for the main window and its settings at button sizes 44 and 72, the editor (wide, then compact: the list,
	// a page, the list again), its tag dialog, the folder picker and the colour picker.
	readonly property var buttonTextWidths: [800, 560, 480, 400, 320]
	function logButtonTexts(window, name) {
		const buttons = []
		const visit = (item) => {
			if (!item.visible)
				return
			if (item.showsText === true && item.drawnText !== undefined && item.leastWidth !== undefined) {
				const corner = item.mapToItem(null, 0, 0)
				const clipped = (() => { for (let up = item.parent; up !== null; up = up.parent)
					if (up.clip) { const at = up.mapToItem(null, 0, 0)
						if (corner.x + item.width <= at.x || corner.x >= at.x + up.width) return true }
					return false })()
				buttons.push({text: item.text, size: item.textSize, scale: item.drawnText.scale,
					width: Math.round(item.width * 10) / 10, least: Math.round(item.leastWidth * 10) / 10,
					rect: [Math.round(corner.x), Math.round(corner.y), Math.round(item.width), Math.round(item.height)],
					clipped: clipped})
			}
			for (const child of item.children)
				visit(child)
		}
		visit(window.contentItem)
		console.log("button text " + JSON.stringify({name: name, window: [window.width, window.height], buttons: buttons}))
	}
	// Long enough for a resize's layout and a window to open offscreen; the route has some 80 steps.
	readonly property int buttonTextStepMs: 400
	// The "text-large" style case's main font size.
	readonly property int largeMainFontSize: 20
	property var buttonTextSteps: {
		const steps = [[drive.settleMs, () => drive.window.openFolder(folders.rootPath + "/" + drive.comparedFolder)]]
		const sized = (window, width, height) => () => { window().width = width; window().height = height }
		for (const width of drive.buttonTextWidths) {
			steps.push([drive.buttonTextStepMs, sized(() => drive.window, width, drive.tabArrowHeight)])
			steps.push([drive.buttonTextStepMs, () => drive.logButtonTexts(drive.window, "main-w" + width)])
		}
		for (const size of [44, 72]) {
			steps.push([drive.buttonTextStepMs, () => appSettings.setValue("button_size", size)])
			steps.push([drive.buttonTextStepMs, () => drive.window.editSettings()])
			for (const width of drive.buttonTextWidths) {
				steps.push([drive.buttonTextStepMs, sized(() => drive.window, width, drive.tabArrowHeight)])
				steps.push([drive.buttonTextStepMs, () => { drive.logButtonTexts(drive.window, "settings-" + size + "-w" + width)
					drive.shot("settings-" + size + "-w" + width) }])
			}
			steps.push([drive.grabMs, () => drive.window.settingsWindow.reject()])
		}
		steps.push([drive.buttonTextStepMs, () => appSettings.setValue("button_size", Theme.defaultButtonSize)])
		// The largest text: the size hints (at the default text size) are narrower than the text there. (Smaller
		// buttons fit their text to the face's height, which no window width changes.)
		const largeText = (on) => () => {
			appSettings.setValue("button_font_scale", on ? Theme.maximumFontScale : Theme.fullScale)
			appSettings.setValue("main_font_size", on ? drive.largeMainFontSize : Theme.defaultMainFontSize)
		}
		steps.push([drive.buttonTextStepMs, largeText(true)])
		steps.push([drive.buttonTextStepMs, () => drive.window.editSettings()])
		for (const width of [800, 320]) {
			steps.push([drive.buttonTextStepMs, sized(() => drive.window, width, drive.tabArrowHeight)])
			steps.push([drive.buttonTextStepMs, () => drive.logButtonTexts(drive.window, "settings-large-w" + width)])
		}
		steps.push([drive.grabMs, () => drive.window.settingsWindow.reject()])
		steps.push([drive.buttonTextStepMs, () => drive.window.openMetadataEditor(drive.editedAlbum(), -1)])
		steps.push([drive.editorLoadMs, () => {}])
		for (const width of [800, 320]) {
			steps.push([drive.buttonTextStepMs, sized(() => drive.window.metadataEditor, width, drive.tabArrowHeight)])
			steps.push([drive.buttonTextStepMs, () => drive.logButtonTexts(drive.window.metadataEditor, "editor-large-w" + width)])
		}
		steps.push([drive.buttonTextStepMs, () => drive.window.metadataEditor.openTab(2)])
		steps.push([drive.buttonTextStepMs, () => drive.logButtonTexts(drive.window.metadataEditor, "editor-large-w320-tab2")])
		steps.push([drive.grabMs, () => drive.window.metadataEditor.close()])
		steps.push([drive.buttonTextStepMs, largeText(false)])
		const editor = () => drive.window.metadataEditor
		steps.push([drive.buttonTextStepMs, () => drive.window.openMetadataEditor(drive.editedAlbum(), -1)])
		steps.push([drive.editorLoadMs, () => {}])
		for (const width of drive.buttonTextWidths) {
			steps.push([drive.buttonTextStepMs, sized(editor, width, drive.tabArrowHeight)])
			steps.push([drive.buttonTextStepMs, () => { drive.logButtonTexts(editor(), "editor-w" + width); drive.dialogShot(editor(), "editor-w" + width) }])
		}
		for (const tab of [0, 1, 2]) {
			steps.push([drive.buttonTextStepMs, () => editor().openTab(tab)])
			steps.push([drive.buttonTextStepMs, () => { drive.logButtonTexts(editor(), "editor-w320-tab" + tab); drive.dialogShot(editor(), "editor-w320-tab" + tab) }])
		}
		steps.push([drive.buttonTextStepMs, () => editor().showList()])
		steps.push([drive.buttonTextStepMs, () => { drive.logButtonTexts(editor(), "editor-w320-list"); drive.dialogShot(editor(), "editor-w320-list") }])
		steps.push([drive.buttonTextStepMs, () => editor().openTab(2)])
		steps.push([drive.buttonTextStepMs, () => editor().editTag(editor().session.tagRows[0].key)])
		for (const width of [480, 320]) {
			steps.push([drive.buttonTextStepMs, sized(() => editor().tagDialog, width, drive.tabArrowHeight)])
			steps.push([drive.buttonTextStepMs, () => drive.logButtonTexts(editor().tagDialog, "tagdialog-w" + width)])
		}
		steps.push([drive.grabMs, () => editor().tagDialog.reject()])
		steps.push([drive.grabMs, () => editor().close()])
		const settings = () => drive.window.settingsWindow
		steps.push([drive.buttonTextStepMs, () => drive.window.editSettings()])
		steps.push([drive.buttonTextStepMs, () => { settings().chooseLibrary(); settings().picker.openDirectory(folderListing.musicFolder) }])
		for (const width of [480, 320]) {
			steps.push([drive.buttonTextStepMs, sized(() => settings().picker, width, drive.tabArrowHeight)])
			steps.push([drive.buttonTextStepMs, () => drive.logButtonTexts(settings().picker, "picker-w" + width)])
		}
		steps.push([drive.grabMs, () => settings().picker.reject()])
		steps.push([drive.buttonTextStepMs, () => settings().chooseColor(settings().settingRows.find(row => row.key === "theme_accent_color"))])
		for (const width of [480, 320]) {
			steps.push([drive.buttonTextStepMs, sized(() => settings().colorPicker, width, drive.tabArrowHeight)])
			steps.push([drive.buttonTextStepMs, () => drive.logButtonTexts(settings().colorPicker, "colorpicker-w" + width)])
		}
		steps.push([drive.buttonTextStepMs, () => Qt.quit()])
		return steps
	}
	readonly property var editorSteps: [
		[drive.settleMs, () => drive.window.openFolder(folders.rootPath + "/" + drive.comparedFolder)],
		[drive.settleMs, () => drive.window.openMetadataEditor(drive.editedAlbum(), -1)],
		[drive.editorLoadMs, () => drive.editorShot("editor-fields")],
		[drive.grabMs, () => drive.window.metadataEditor.openTab(1)],
		[drive.stepMs, () => drive.editorShot("editor-artwork")],
		[drive.grabMs, () => drive.window.metadataEditor.openTab(2)],
		[drive.stepMs, () => drive.editorShot("editor-tags")],
		[drive.grabMs, () => drive.window.metadataEditor.editTag(drive.window.metadataEditor.session.tagRows[0].key)],
		[drive.stepMs, () => drive.dialogShot(drive.window.metadataEditor.tagDialog, "tag-dialog")],
		[drive.grabMs, () => drive.window.metadataEditor.tagDialog.reject()],
		[drive.grabMs, () => drive.window.metadataEditor.close()],
		[drive.stepMs, () => drive.window.openMetadataEditor(drive.editedAlbum(), 0)],
		[drive.editorLoadMs, () => drive.editorShot("track-fields")],
		[drive.grabMs, () => drive.window.metadataEditor.openTab(2)],
		[drive.stepMs, () => drive.editorShot("track-tags")],
		[drive.grabMs, () => drive.window.metadataEditor.close()],
		[drive.stepMs, () => Qt.quit()],
	]
	// The editor's tab column in short windows (route "editortabs"): at each size the tab list's scroll and strip, at
	// rest and scrolled to its end, then the list on its own (compact) scrolled by the page strip.
	readonly property var editorTabSizes: [[900, 700], [900, 330], [900, 260], [420, 300]]
	function logEditorTabs(name) {
		const editor = drive.window.metadataEditor
		const find = (objectName) => {
			const visit = (item) => {
				if (item.objectName === objectName)
					return item
				for (const child of item.children) {
					const found = visit(child)
					if (found !== null)
						return found
				}
				return null
			}
			return visit(editor.contentItem)
		}
		const rect = (item) => { const corner = item.mapToItem(null, 0, 0)
			return [Math.round(corner.x), Math.round(corner.y), Math.round(item.width), Math.round(item.height)] }
		const tabs = editor.tabNames.map(name => { const tab = find("tab-" + name); return tab.visible ? rect(tab) : null })
		const strip = find("tabScrollBar"), pageBar = find("fieldsScrollBar")
		console.log("editor tabs " + JSON.stringify({name: name, size: [editor.width, editor.height],
			compact: editor.tabsCompact, listAlone: editor.listAlone, scroll: editor.tabScroll,
			maximum: editor.tabScrollMaximum, column: [editor.tabsTop, editor.tabsHeight, editor.tabColumnRight],
			tabs: tabs, strip: strip.visible ? rect(strip) : null, pageBar: pageBar.visible ? [rect(pageBar),
				pageBar.value, pageBar.maximum] : null}))
		drive.dialogShot(editor, name)
	}
	property var editorTabSteps: {
		const editor = () => drive.window.metadataEditor
		const steps = [[drive.settleMs, () => drive.window.openFolder(folders.rootPath + "/" + drive.comparedFolder)],
			[drive.settleMs, () => drive.window.openMetadataEditor(drive.editedAlbum(), -1)]]
		for (const [width, height] of drive.editorTabSizes) {
			const name = "tabs-" + width + "x" + height
			steps.push([drive.editorLoadMs, () => { editor().width = width; editor().height = height }],
				[drive.grabMs, () => { if (editor().tabsCompact) editor().showList(); editor().scrollTabsTo(0) }],
				[drive.grabMs, () => drive.logEditorTabs(name)],
				[drive.grabMs, () => editor().scrollTabsTo(editor().tabScrollMaximum)],
				[drive.grabMs, () => drive.logEditorTabs(name + "-end")])
		}
		steps.push([drive.grabMs, () => editor().close()], [drive.stepMs, () => Qt.quit()])
		return steps
	}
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
		drive.sizeForSession()
		timer.interval = drive.steps[0][0]
		timer.start()
	}
}
