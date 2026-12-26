import QtQuick

// The window: the file browser and now playing on the left, the album grid (with an open album over it) on the right,
// the transport bar along the bottom, and the case stage over everything, which every travelling case moves through.
Window {
	id: window
	width: 1280
	height: 800
	// Shown once its last place is put back (restorePlace).
	visible: false
	// The app's own window frame (the default) or the system's (window_frame.SYSTEM_FRAME_KEY). Android draws the
	// app's frame too, for the desktop's look (the user's choice; Python's Android windows have none), but without
	// window buttons, grips or moving the window (WindowFrame.movesWindow, WindowEdges).
	readonly property bool appFrame: Qt.platform.os === "android" || !appSettings.systemWindowFrame
	// A phone's screen (its shorter side under responsive.NARROW_WIDTH): the logo would take too much room, so it is
	// left out and the settings button sits at the album view's top right; now playing is resizable there, starts
	// collapsed and never grows past what leaves the folder list its least height (the user's design). Routes can
	// force it on the desktop (smallScreenForced).
	readonly property real phoneScreenSide: 640
	property bool smallScreenForced: false
	readonly property bool smallScreen: window.smallScreenForced
		|| Math.min(Screen.width, Screen.height) < window.phoneScreenSide
	// The split between now playing and the folder list is the compact layout's then too.
	readonly property bool splitColumn: window.compact || window.smallScreen
	flags: window.appFrame ? Qt.Window | Qt.FramelessWindowHint : Qt.Window
	title: playback.trackTitle !== "" ? "Album Drive — " + playback.trackTitle : "Album Drive"
	// With the app's frame the window is see-through, so its rounded corners show the desktop past them.
	color: window.appFrame ? "transparent" : Theme.background
	// PlayerWindow: setMinimumSize(320, 320 if self.is_android else 600).
	minimumWidth: 320
	minimumHeight: Qt.platform.os === "android" ? 320 : 600

	// Layout, measured from the Python app at 1280 x 800 (reference-app/shots/1-grid.png and 4-closed.png).
	readonly property real margin: 16
	readonly property real leftColumnWidth: 260
	readonly property real gridLeft: 293
	readonly property real headerHeight: 44
	// The transport's rect, from reference-app/dump_controls.py: (8, 727, 1256, 67) in a 1280 x 800 window.
	readonly property real transportLeft: 8
	// Without scroll bars (Android) the right margin matches the left, so the bar is centred in the window (the
	// desktop's wider right margin sits beside the albums' scroll bar band).
	readonly property real transportRightMargin: Theme.scrollBars ? 16 : window.transportLeft
	readonly property real transportBottomMargin: 6
	// Without the app's frame the central widget's layout leaves 4 px under the transport (outer_layout's margins).
	readonly property real systemTransportBottomMargin: 4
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
	// With the app's frame (reference-app/main-python-app.jsonl at 1280 x 800): the sidebar ends at 293 and the title
	// bar starts there, 48 tall (it holds the album header); the logo's band on the frame reaches down to 60; the
	// albums start 8 right of the sidebar, below the title bar, end 16 from the window's right and the frame's
	// opening ends TRANSPORT_FRAME_GAP above the transport, where they end too.
	// AdaptiveWorkspace.arrange: the sidebar is sidebar_width (285) wide, but no more than 45% of the workspace, which
	// runs from the frame band on the left to WINDOW_MARGIN from the right (arrange_title_area); on whole pixels
	// (QRectF.toRect).
	readonly property real defaultSidebarWidth: 285
	readonly property real narrowSidebarShare: 0.45
	// Without the app's frame (arrange_title_area, framed False) the workspace starts WINDOW_MARGIN in on every side.
	readonly property real workspaceLeft: window.appFrame ? window.frameBand : window.margin
	readonly property real workspaceWidth: window.width - window.workspaceLeft - window.margin
	// WorkspaceHandle: dragging the gap between the sidebar and the albums sets sidebar_width, from 180 to the
	// workspace less 220 (saved; PlayerWindow keeps it across runs).
	readonly property real leastSidebarWidth: 180
	readonly property real leastLibraryWidth: 220
	property real chosenSidebarWidth: Number(appSettings.value("sidebar_width", window.defaultSidebarWidth))
	readonly property real sidebarWidth: Math.round(Math.min(window.chosenSidebarWidth,
		window.workspaceWidth * window.narrowSidebarShare))
	// The sidebar's right edge in the window: its pane's, which slides in the compact layout.
	readonly property real framedSidebarRight: window.sidebarPane.x + window.sidebarPane.width

	// The compact layout (PlayerWindow.update_responsive_layout), with the app's frame: below NARROW_WINDOW_WIDTH the
	// sidebar and the albums each take the whole workspace as pages of their own (AdaptiveWorkspace), the title bar
	// spans the window and holds the settings button, and the transport takes two rows. The change between the
	// layouts and between the pages slides (mode_mix, page_mix: 350 ms, InOutCubic); the pages slide only in the
	// compact layout. Without the app's frame the same pages slide, below the window's margin, and the albums take
	// their whole page (arrange_title_area's compact_gap 0).
	readonly property int narrowWindowWidth: 540
	// On Android the layout follows the screen's orientation instead (the user's request): portrait is always the
	// compact layout and landscape never is, whatever the UI scale makes the window's width (at 0.75 a portrait
	// phone is 548 wide, past narrowWindowWidth).
	readonly property bool followsOrientation: Qt.platform.os === "android"
	readonly property bool compact: window.followsOrientation ? window.height > window.width
		: window.width < window.narrowWindowWidth
	// AdaptiveWorkspace.page: "browser" or "library". It stays as it is when the window widens.
	property string compactPage: "browser"
	readonly property bool libraryPage: window.compact && window.compactPage === "library"
	readonly property bool browserPage: window.compact && window.compactPage === "browser"
	readonly property int layoutSlideMs: 350
	property real modeMix: window.compact ? 1 : 0
	Behavior on modeMix {
		NumberAnimation { id: modeAnimation; duration: window.layoutSlideMs; easing.type: Easing.InOutCubic }
	}
	property real pageMix: window.compactPage === "library" ? 1 : 0
	// Off for a moment when a page must show at once (set_page with animate=False).
	property bool pageSlides: true
	Behavior on pageMix {
		enabled: window.compact && window.pageSlides
		NumberAnimation { id: pageAnimation; duration: window.layoutSlideMs; easing.type: Easing.InOutCubic }
	}
	readonly property bool layoutMoving: modeAnimation.running || pageAnimation.running
	// update_responsive_layout: an album open when the window turns compact shows its page at once.
	onCompactChanged: {
		if (window.compact && albumView.album !== null) {
			window.pageSlides = false
			window.compactPage = "library"
			window.pageSlides = true
		}
		// Once the window's new size is all in (a resize sets its width and height one after the other).
		if (window.splitColumn)
			Qt.callLater(window.resetCompactSplit)
	}
	// AdaptiveWorkspace.arrange: the workspace runs from the frame band to WINDOW_MARGIN from the right, from the frame
	// band (or below the title bar in the compact layout) down to the transport's gap. On the desktop the sidebar
	// pane is sidebar_width wide (at most 45% of the workspace) and the library pane takes the rest past PANE_GAP;
	// compact, each pane is the workspace, side by side 16 apart, slid by the page mix. Lerped by the mode mix and
	// put on whole pixels.
	readonly property real paneGap: 6
	readonly property real narrowPageGap: 16
	readonly property real workspaceTop: !window.appFrame ? window.margin
		: window.compact ? window.framedTitleHeight : window.frameBand
	readonly property real workspaceBottom: transport.y - window.transportFrameGap
	readonly property real workspaceHeight: Math.max(0, window.workspaceBottom - window.workspaceTop)
	function lerpRect(start, end, amount) {
		return Qt.rect(start.x + (end.x - start.x) * amount, start.y + (end.y - start.y) * amount,
			start.width + (end.width - start.width) * amount, start.height + (end.height - start.height) * amount)
	}
	function paneRect(desktop, narrow) {
		const between = window.lerpRect(desktop, narrow, window.modeMix)
		const placed = openLayout.wholeRect(between)
		return Qt.rect(placed.x + window.workspaceLeft, placed.y + window.workspaceTop, placed.width, placed.height)
	}
	readonly property real desktopSidebarWidth: Math.min(window.chosenSidebarWidth,
		window.workspaceWidth * window.narrowSidebarShare)
	readonly property real pageOffset: window.pageMix * (window.workspaceWidth + window.narrowPageGap)
	// Without scroll bars (Android) nothing needs the band the workspace leaves for them on the right: the compact
	// file browser's page and the albums reach the frame's band there as they do on the left. Added to the pane's own
	// right edge, never tied to the window's, so a page sliding in or out keeps its width all the way.
	readonly property real scrollBarBandWidening: window.appFrame && !Theme.scrollBars ? window.margin - window.frameBand : 0
	readonly property rect sidebarPane: window.paneRect(Qt.rect(0, 0, window.desktopSidebarWidth, window.workspaceHeight),
		Qt.rect(-window.pageOffset, 0, window.workspaceWidth + window.scrollBarBandWidening, window.workspaceHeight))
	readonly property rect libraryPane: window.paneRect(Qt.rect(window.desktopSidebarWidth + window.paneGap, 0,
		Math.max(1, window.workspaceWidth - window.desktopSidebarWidth - window.paneGap), window.workspaceHeight),
		Qt.rect(window.workspaceWidth + window.narrowPageGap - window.pageOffset, 0, window.workspaceWidth,
			window.workspaceHeight))
	// How far the compact album page is from where it rests (sliding in or out), in the window.
	readonly property real compactLibraryShift: window.libraryPane.x - window.workspaceLeft
	readonly property bool sidebarShown: !window.compact || window.layoutMoving || window.compactPage === "browser"
	readonly property bool libraryShown: !window.compact || window.layoutMoving || window.compactPage === "library"
	// arrange_title_area: the sidebar's column ends a frame band above the workspace's bottom; compact, the logo sits
	// FRAME_BAND - TITLE_PANEL_PADDING below the title bar. The library's margin from its pane's left (library_gap,
	// WINDOW_MARGIN - FRAME_BAND - PANE_GAP; compact_gap, WINDOW_MARGIN - FRAME_BAND).
	readonly property real sidebarBottom: window.sidebarPane.y + window.sidebarPane.height - window.frameBand
	readonly property real compactLogoGap: window.frameBand - window.titlePanelPadding
	readonly property real libraryGap: window.margin - window.frameBand - window.paneGap
	readonly property real compactLibraryGap: window.margin - window.frameBand
	// The compact now playing panel's height in the browser column (QSplitter): 60% of the column when the window
	// turns compact or playback starts (setSizes 40 / 60). As the column changes, the folder list takes any growth,
	// and gives up height first when it shrinks, down to its size hint, before the panel does (the reference
	// app's dumps at 530 wide and 600 to 1000 tall: the list stops at 188). Within now_playing_limits: the panel's
	// least height, and no more than its width asks or than leaves the folder list BROWSER_MIN_HEIGHT.
	readonly property real compactNowPlayingShare: 0.6
	readonly property real browserMinimumHeight: 70
	readonly property real browserHintHeight: 188
	// From the sidebar's pane alone, so its parts never disagree for a moment while it moves.
	// Without the app's frame, the browser column's face (the splitter's contentsRect).
	readonly property real browserColumnHeight: !window.appFrame ? window.browserColumnFace.height
		: window.sidebarPane.height - window.frameBand
		- (window.compact ? window.compactLogoGap : 0) - window.logoRoom + window.columnRaise
	// The compact folders page of a small screen with no window buttons (Android): its title band holds nothing (no
	// logo, the album count is on the other page), so now playing and the folder list start a frame band below the
	// window's top instead (the user's request: no dead space above now playing).
	readonly property real columnRaise: window.appFrame && window.compact && window.smallScreen && !window.titleButtonsShown
		? Math.max(0, window.workspaceTop + window.compactLogoGap - window.frameBand) : 0
	property real compactNowPlayingSize: 0
	// Measured against the column the compact transport leaves, so a change of layout still sliding gives the same.
	// A small screen starts it collapsed: the case would take too much room (the user's design).
	function resetCompactSplit() {
		window.compactSplitDragged = false
		// A small screen (the user's design): the case at its full size when it and the folder list (its size hint)
		// both fit, otherwise now playing starts collapsed, as the case would leave the list too little room.
		if (window.smallScreen) {
			const bothFit = window.browserColumnHeight - nowPlaying.fullHeight >= window.browserHintHeight
			window.compactNowPlayingSize = bothFit ? nowPlaying.fullHeight : nowPlaying.leastHeight
			return
		}
		const column = window.browserColumnHeight + transport.height - transport.compactHeight
		window.compactNowPlayingSize = Math.round(column * window.compactNowPlayingShare)
	}
	// Until now playing's grip moves the split, a small screen keeps choosing between the full case and collapsed
	// as the column or the case's size changes (the window's size, the system bars and the playing album arrive
	// one after another), rather than leaving the case at a size between.
	property bool compactSplitDragged: false
	readonly property bool splitFollowsRoom: window.splitColumn && window.smallScreen && !window.compactSplitDragged
	onBrowserColumnHeightChanged: {
		if (window.splitFollowsRoom)
			Qt.callLater(window.resetCompactSplit)
		else if (window.splitColumn)
			window.compactNowPlayingSize = Math.min(window.compactNowPlayingSize,
				window.browserColumnHeight - window.browserHintHeight)
	}
	onSmallScreenChanged: {
		if (window.splitColumn)
			Qt.callLater(window.resetCompactSplit)
	}
	Connections {
		target: nowPlaying
		function onFullHeightChanged() {
			if (window.splitFollowsRoom)
				Qt.callLater(window.resetCompactSplit)
		}
	}
	onSomethingPlayingChanged: {
		if (window.somethingPlaying && window.splitColumn)
			window.resetCompactSplit()
	}
	readonly property real compactNowPlayingHeight: Math.max(nowPlaying.leastHeight,
		Math.min(nowPlaying.fullHeight, window.browserColumnHeight - window.browserMinimumHeight,
			window.compactNowPlayingSize))
	// Resizing now playing by its grip (drag_now_playing, set_now_playing_height, settle_now_playing). Compact, a
	// drag moves the browser column's split; on the desktop it limits the case's height (cover_limit), the full
	// height letting the case follow the sidebar's width again. Its limits (now_playing_limits): at least the
	// panel's least height, at most its full height or what leaves the folder list BROWSER_MIN_HEIGHT.
	property real nowPlayingCoverLimit: Infinity
	function nowPlayingLimits() {
		const minimum = nowPlaying.leastHeight
		return {minimum: minimum, maximum: Math.max(minimum, Math.min(nowPlaying.fullHeight,
			window.browserColumnHeight - window.browserMinimumHeight))}
	}
	function setNowPlayingHeight(height) {
		const limits = window.nowPlayingLimits()
		const clamped = Math.max(limits.minimum, Math.min(limits.maximum, height))
		if (window.splitColumn) {
			window.compactNowPlayingSize = clamped
			window.compactSplitDragged = true
		} else
			window.nowPlayingCoverLimit = clamped >= limits.maximum ? Infinity : clamped - nowPlaying.otherHeight
	}
	// Its handle is at its bottom (the user's design): dragging down makes it taller.
	function dragNowPlaying(delta) {
		settleAnimation.stop()
		window.setNowPlayingHeight(nowPlaying.height + Math.round(delta))
	}
	// Let go faster than NOW_PLAYING_FLICK_SPEED (px/s), it glides fully open or shut; let go with the case
	// NOW_PLAYING_SNAP_SHUT px tall or less, it glides shut; otherwise it stays.
	readonly property real nowPlayingFlickSpeed: 900
	readonly property real nowPlayingSnapShut: 100
	function settleNowPlaying(velocity) {
		const limits = window.nowPlayingLimits()
		let target
		if (Math.abs(velocity) >= window.nowPlayingFlickSpeed)
			target = velocity > 0 ? limits.maximum : limits.minimum
		else if (nowPlaying.coverHeight > 0 && nowPlaying.cover.caseRect.height <= window.nowPlayingSnapShut)
			target = limits.minimum
		else
			return
		settleAnimation.stop()
		settleAnimation.from = nowPlaying.height
		settleAnimation.to = target
		settleAnimation.start()
	}
	// split_animation: 180 ms, OutCubic.
	property real nowPlayingSettleHeight: 0
	NumberAnimation {
		id: settleAnimation
		target: window
		property: "nowPlayingSettleHeight"
		duration: 180
		easing.type: Easing.OutCubic
	}
	onNowPlayingSettleHeightChanged: {
		if (settleAnimation.running)
			window.setNowPlayingHeight(Math.round(window.nowPlayingSettleHeight))
	}
	// window_frame.FRAME_BAND, and the logo's widget height on the frame (the dump's brand rect).
	readonly property real frameBand: 8
	// The sidebar's layout spacing (the Fusion style's, measured: 6); FolderBrowser's BROWSER_PADDING; themes'
	// BUTTON_SHADOW and CONTROL_HEADROOM.
	readonly property real sidebarSpacing: 6
	readonly property real browserPadding: 16
	readonly property real buttonShadow: 9
	readonly property real controlHeadroom: 12
	// ChunkyBrand on the frame: as tall as its lettering's shadow reaches (frame_gap makes its size hint
	// ceil(shadow_bottom)), so the file browser starts below it at every text size and thickness.
	readonly property real framedLogoHeight: Math.ceil(logo.shadowBottom)
	// window_frame.TitleBar.place_content: the album header fills the bar between its left margin and the window
	// buttons; when it can't fit there (smallest_width) it wraps onto a line of its own below them. The bar grows to
	// hold it (title_bar_height), and the header rises so the sort dropdown's face starts where the window buttons'
	// faces do (align_title_content), its empty headroom running past the window's top.
	// TitleBar's left layout margin, TITLE_BAR_HEIGHT and TITLE_PANEL_PADDING; the window buttons' size and spacing
	// (TITLE_BUTTON_SIZE, TITLE_BUTTON_SPACING), three of them.
	readonly property real titleMarginLeft: 12
	readonly property real titleBarHeight: 32
	readonly property real titlePanelPadding: 5
	readonly property real titleButtonWidth: 38
	readonly property real titleButtonSpacing: 2
	readonly property int titleButtonCount: 3
	// The title bar starts at the logo's right (merge_widget) on the desktop and at the window's left when compact.
	readonly property real titleLeft: window.compact ? 0 : window.framedSidebarRight
	readonly property real titleBarWidth: window.width - window.titleLeft
	// update_compact_navigation: compact, the header shows on the album page only.
	readonly property bool headerShown: !window.compact || window.compactPage === "library"
	// The first window button's left edge, and its face (TitleBar.align_content and place_album_scale_icon read it).
	readonly property real titleFirstButtonX: window.width - window.frameBand
		- window.titleButtonCount * window.titleButtonWidth - (window.titleButtonCount - 1) * window.titleButtonSpacing
	readonly property var titleFirstButton: (controls.revision, controls.titleButton(window.titleFirstButtonX, window.titleButtonWidth,
		window.titleBarHeight, window.width, false))
	readonly property rect titleButtonFace: window.titleFirstButton.faceRect
	// The header ends the controls' gap before the first window button's face (user's choice; Python leaves about
	// 15 px there).
	// Without window buttons (Android) it ends the gap before the settings button there (a small screen), or before
	// the frame band.
	readonly property bool titleButtonsShown: window.appFrame && windowFrame.movesWindow
	readonly property real headerRight: (window.settingsInHeader ? settingsButton.x + window.controlHeadroom
		: window.titleButtonsShown ? window.titleFirstButtonX + window.titleFirstButton.restingFaceRect.x
		: window.width - window.frameBand) - albumHeader.controlGap + window.controlHeadroom
	// The header holds only the album count now (its controls are in the album grid's menu), which hides when it
	// does not fit, so the bar never wraps, and it keeps the bar's own height (the user's choice).
	// The header spans the bar as it shows, from the window's top edge to where the frame's face opens (the bar's
	// height less the frame's depth, as ControlShapes::windowFrame cuts it), so the count is centred on it (the
	// user's choice).
	readonly property real headerTop: 0
	// fit_title_bar: the bar's own height (the header fits in it now).
	// On a small screen it is tall enough for the settings button's face, a frame band above and below it, besides
	// the frame's thickness under it.
	// A small screen's settings button sits in the album header only where the media controls have no room for it.
	readonly property bool settingsInHeader: window.smallScreen && !transport.places.settingsShown
	readonly property real framedTitleHeight: window.settingsInHeader
		? Math.max(window.titleBarHeight, settingsButton.faceHeight + 2 * window.frameBand
			+ Math.ceil((controls.revision, controls.surfaceDepth())))
		: window.titleBarHeight
	// WindowFrame's beside_top: the frame's band around the merged logo ends its background's height below its top.
	readonly property real framedLogoBottom: logo.y + logo.shapes.backgroundHeight
	readonly property real framedGridRightMargin: 16
	readonly property real transportFrameGap: 6

	// The colours every case shares. Cases keep them through a theme fade and change once it ends
	// (PlayerWindow.freeze_case_theme).
	property var caseColors: factory.palette(themeColors.settledBackground)
	// The light and the cases' depth are worked out over the whole window; a resize moves only the light (the
	// factory's light properties) and rebuilds the cases' shapes, never their colours.
	onWidthChanged: factory.setView(window.width, window.height)
	onHeightChanged: factory.setView(window.width, window.height)

	readonly property bool somethingPlaying: playback.album.key !== undefined
	property string playingKey: ""

	Component.onCompleted: {
		desktopMedia.setSystemBars(window.systemBarsColor)
		window.checkFirstRun()
		window.restorePlace()
		// The interface's sounds load now (prepare_button_sounds, prepare_case_sounds), so the first press clicks.
		Sounds.prepare()
		themeColors.configure(Theme.savedColors, Theme.dynamicTheme, Theme.themeBrightness, Theme.themeFadeSeconds)
		if (window.splitColumn)
			window.resetCompactSplit()
		factory.setView(window.width, window.height)
		if (!window.firstRunNeeded)
			window.openLibraryWhenReachable(appSettings.libraryRoot, appSettings.lastFolder)
		window.restoreSession()
		browsingRestore.schedule()
		if (driveFolder !== "")
			driveComponent.createObject(window, {window: window, folder: driveFolder})
		Qt.callLater(window.showFirstRunSetup)
	}
	// needs_first_run: not once the setup has been finished; again when it was started and left; otherwise only when
	// nothing shows the app has been used (no window place, library or own colours saved). Then the theme starts as
	// the system's (apply_system_theme: its fixed theme, when the system has a colour scheme), and the library opens
	// only after the setup.
	readonly property var usedKeys: ["window_geometry", "folder", "browser_root", "custom_theme_colors"]
	// Read once as the window opens (first_run_needed), and cleared once the setup has closed.
	property bool firstRunNeeded: false
	function checkFirstRun() {
		window.firstRunNeeded = firstRunChecks && !Theme.settingFlag("welcome_complete", false)
			&& (Theme.settingFlag("welcome_started", false) || !window.usedKeys.some(key => appSettings.contains(key)))
		if (!window.firstRunNeeded)
			return
		const colors = Theme.fixedThemes[Theme.systemTheme()]
		for (const key in colors ?? {})
			appSettings.setValue(key, colors[key])
	}
	// show_first_run_setup: the setup over the window when it is needed (marked started as it opens), then the
	// library; else last year's recap when it is due.
	property FirstRun firstRunWindow: null
	function showFirstRunSetup() {
		if (!window.firstRunNeeded) {
			if (recapChecks)
				window.showPendingRecap()
			return
		}
		appSettings.setValue("welcome_started", true)
		appSettings.sync()
		window.showFirstRun({})
	}
	// The setup, from the start or from Settings (open_quick_start: preselected and keeping the current colours).
	function showFirstRun(properties) {
		if (window.firstRunWindow !== null) {
			window.firstRunWindow.requestActivate()
			return
		}
		window.firstRunWindow = firstRunComponent.createObject(null, Object.assign({appFrame: window.appFrame,
			transientParent: window}, properties))
		window.firstRunWindow.show()
	}
	Component {
		id: firstRunComponent
		FirstRun {
			modality: Qt.WindowModal
			onAccepted: window.firstRunDone(true)
			onRejected: window.firstRunDone(false)
		}
	}
	function firstRunDone(accepted) {
		const fromSettings = window.settingsWindow !== null && window.settingsWindow.visible
		Qt.callLater(window.forgetFirstRun)
		if (fromSettings) {
			if (accepted)
				window.settingsWindow.reloadValues()
			return
		}
		if (window.firstRunNeeded) {
			window.firstRunNeeded = false
			window.openLibraryWhenReachable(appSettings.libraryRoot, appSettings.lastFolder)
		}
	}
	function forgetFirstRun() {
		if (window.firstRunWindow === null)
			return
		window.firstRunWindow.destroy()
		window.firstRunWindow = null
	}
	// PlayerWindow.select_folder: the library opens at root with selected open in it (its parents opened as the
	// folders load) and its albums read. Only choosing a library changes the root; browsing in it keeps it.
	property string folderToReveal: ""
	function openLibrary(root, selected) {
		// Whatever opens now wins over a saved folder that is still being reached.
		folderProbe.cancel()
		libraryRetry.stop()
		if (window.libraryWaiting !== null && window.libraryRetryDelay !== window.libraryRetryFirstMs)
			statusBar.clearMessage()  // The "can't reach" note no longer applies.
		window.libraryWaiting = null
		if (folders.rootPath !== root)
			folders.setRootPath(root)
		appSettings.libraryRoot = root
		window.closeAlbum()
		window.openFolder(selected)
	}
	// Android's all-files access granted while the app runs (the first start asks for it over the app): the folders
	// and albums are read again as the app comes back, since what was read before was read without it.
	property bool allFilesAccess: folderListing.allFilesAccess()
	Connections {
		target: Qt.application
		function onStateChanged() {
			if (Qt.application.state !== Qt.ApplicationActive || window.allFilesAccess || !folderListing.allFilesAccess())
				return
			window.allFilesAccess = true
			folders.reload()
			if (albums.folder !== "")
				albums.scan(albums.folder)
		}
	}
	// open_library_when_reachable: a saved music folder opens once it answers. A network share may be asleep or
	// offline, so the check runs in the background (FolderProbe) and retries, waiting twice as long each time (5 s
	// up to a minute), with a note on the status bar until it answers.
	readonly property int libraryRetryFirstMs: 5000
	readonly property int libraryRetryLongestMs: 60000
	property var libraryWaiting: null
	property int libraryRetryDelay: libraryRetryFirstMs
	// library_reconnected: the folder answered after a retry, so the scan's end says so.
	property bool libraryReconnected: false
	// The album header's note while nothing is open: the folder is being reached, or it did not answer.
	property string libraryNote: ""
	function openLibraryWhenReachable(root, selected) {
		const chosen = selected !== undefined && selected !== "" ? selected : root
		if (window.libraryWaiting === null || window.libraryWaiting.root !== root || window.libraryWaiting.selected !== chosen)
			window.libraryRetryDelay = window.libraryRetryFirstMs
		window.libraryWaiting = {root: root, selected: chosen}
		libraryRetry.stop()
		if (albums.folder === "")
			window.libraryNote = "Opening music folder…"
		folderProbe.check(chosen !== root ? [root, chosen] : [root])
	}
	Timer {
		id: libraryRetry
		repeat: false
		onTriggered: if (window.libraryWaiting !== null)
			window.openLibraryWhenReachable(window.libraryWaiting.root, window.libraryWaiting.selected)
	}
	Connections {
		target: folderProbe
		// library_reachable
		function onAnswered(request, found) {
			if (request !== folderProbe.request || window.libraryWaiting === null)
				return
			const waiting = window.libraryWaiting
			if (found === "") {
				if (albums.folder === "")
					window.libraryNote = "Music folder not reachable"
				statusBar.showMessage("Can't reach " + folderListing.shownPath(waiting.root) + ". Trying again…", 0)
				libraryRetry.interval = window.libraryRetryDelay
				libraryRetry.start()
				window.libraryRetryDelay = Math.min(window.libraryRetryLongestMs, 2 * window.libraryRetryDelay)
				return
			}
			const retried = window.libraryRetryDelay !== window.libraryRetryFirstMs
			window.libraryNote = ""
			if (found === waiting.root)
				window.openLibrary(waiting.root, waiting.selected)
			else
				window.openLibrary(found, found)
			// The scan's end shows the note, so its own tidy-up of the status bar doesn't wipe it.
			window.libraryReconnected = retried
		}
	}
	// scan_complete: the status bar tells of skipped folders, or that the folder answered after a retry, and is
	// cleared otherwise.
	Connections {
		target: albums
		function onScanningChanged() {
			if (albums.scanning)
				return
			const reconnected = window.libraryReconnected
			window.libraryReconnected = false
			const skipped = albums.skippedFolders
			if (skipped.length > 0)
				statusBar.showMessage(skipped.length + " inaccessible folders skipped. " + skipped[0])
			else if (reconnected)
				statusBar.showMessage("Music folder connected.", window.connectedNoteMs)
			else
				statusBar.clearMessage()
		}
	}
	readonly property int connectedNoteMs: 4000
	// PlayerWindow.scan: a folder's albums are read and it is saved as the last one opened.
	function openFolder(path) {
		albums.scan(path)
		appSettings.lastFolder = path
		window.folderToReveal = folderTree.revealFolder(path) ? "" : path
	}
	Connections {
		target: folders
		enabled: window.folderToReveal !== ""
		function onDirectoryLoaded() {
			if (folderTree.revealFolder(window.folderToReveal))
				window.folderToReveal = ""
		}
	}
	// apply_settings' marker_text_color (handwritingColor) and the handwriting's size: the ink and largest size of
	// the titles on the sleeves of albums without art.
	Binding {
		target: sleeves
		property: "ink"
		value: (appSettings.revision, String(appSettings.value("marker_text_color", "")))
	}
	Binding {
		target: sleeves
		property: "maximumSize"
		value: Theme.handwritingFontSize
	}
	// apply_settings' audio_output_device: the music plays on the chosen output (refresh_audio_output), as the
	// interface sounds do (Sounds).
	Binding {
		target: playback
		property: "outputDevice"
		value: (appSettings.revision, String(appSettings.value("audio_output_device", "")))
	}
	// playback_error: on the status bar.
	Connections {
		target: playback
		function onPlaybackError(message) { statusBar.showMessage("Playback error: " + message) }
	}
	// PlayerWindow.edit_theme_settings: the settings, shown over the main interface in this window (the user's
	// design: Python opens a window of its own beside it). Its library choice shows at once (apply_settings: a new
	// root opens with its folder).
	readonly property SettingsWindow settingsWindow: settingsLoader.item
	function editSettings() {
		if (settingsLoader.active)
			return
		settingsLoader.active = true
		window.settingsWindow.open(appSettings.libraryRoot, appSettings.lastFolder)
	}
	Component {
		id: settingsComponent
		SettingsWindow {
			id: settingsDialog
			appFrame: window.appFrame
			visible: false
			buttonTextSize: window.buttonTextSize
			// The title written as the logo is, where the logo is; the title bar as tall as the band beside the logo.
			// On a small screen there is no logo: the title is centred across the window (it sat where the logo's
			// lettering would have been, off the middle: the user's report).
			letteringRect: window.smallScreen ? Qt.rect(0, logo.y, window.width, logo.height)
				: Qt.rect(window.frameBand, logo.y, logo.width, logo.height)
			letteringCenter: window.smallScreen ? window.width / 2 : logo.letteringCenter
			// The logo's resting place (compact, the logo slides away with the folders' page).
			letteringLeft: window.smallScreen ? NaN : window.frameBand + logo.inkLeft
			letteringBaseline: logo.y + logo.shownBaseline
			titleBarHeight: Math.max(window.framedLogoBottom, window.framedTitleHeight)
			// apply_settings: a new library root opens once it answers (unless it is the one being waited for).
			onLibraryPreviewed: (root, folder) => {
				if (root !== folders.rootPath && root !== window.libraryWaiting?.root)
					window.openLibraryWhenReachable(root, folder)
			}
			onAccepted: {
				if (settingsDialog.restartRequested)
					Qt.callLater(window.requestRestart)
				window.forgetSettings()
			}
			onRejected: window.forgetSettings()
			onRecapRequested: (summary) => window.showRecap(summary)
			onFirstRunRequested: (choice) => window.showFirstRun({startChoice: choice, keepsCurrentColors: true})
		}
	}
	// show_recap: one recap at a time (show_pending_recap leaves an open one be; the settings' Recap button brings it
	// to the front), over this window.
	property Recap recapWindow: null
	function showRecap(summary) {
		if (window.recapWindow !== null) {
			window.recapWindow.raise()
			window.recapWindow.requestActivate()
			return
		}
		window.recapWindow = recapComponent.createObject(null, {appFrame: window.appFrame, transientParent: window,
			summary: summary})
		window.recapWindow.show()
	}
	Component {
		id: recapComponent
		Recap {
			onAccepted: window.forgetRecap()
			onRejected: window.forgetRecap()
		}
	}
	function forgetRecap() {
		if (window.recapWindow === null)
			return
		window.recapWindow.destroy()
		window.recapWindow = null
	}
	// show_pending_recap: last year's recap once, when the new year has come, at start (show_first_run_setup, when
	// there is no setup to show) and every RECAP_CHECK_MS after; marked shown as it opens.
	function showPendingRecap() {
		if (window.recapWindow !== null)
			return
		const summary = listeningStats.pendingRecap()
		if (summary === null)
			return
		appSettings.setValue("recap_shown_year", summary.year)
		window.showRecap(summary)
	}
	Timer {
		id: recapTimer
		interval: 60000
		repeat: true
		running: recapChecks
		onTriggered: window.showPendingRecap()
	}
	// request_restart: close normally, saving the session; the app starts again once this run has ended (main.cpp).
	function requestRestart() {
		uiScale.requestRestart()
		window.close()
	}
	// Closing the app with the settings open drops their changes, as Cancel does (the user's choice). The place the
	// app was left in is saved for the next run (PlayerWindow.closeEvent).
	onClosing: {
		if (window.settingsWindow !== null && window.settingsWindow.visible)
			window.settingsWindow.reject()
		recapTimer.stop()
		// The recap is the window's child in the Python app: it goes with it.
		window.forgetRecap()
		window.savePlace()
		window.saveSession(true)
		desktopMedia.update({state: "stopped"})
	}
	// save_on_background: the app going to the background (a phone may end it there) or losing the focus saves the
	// same, the folders' and albums' place only once it has been put back.
	Connections {
		target: Qt.application
		function onStateChanged() {
			if (Qt.application.state !== Qt.ApplicationActive && !window.firstRunNeeded)
				window.saveSession(browsingRestore.done)
		}
	}

	// PlayerWindow's window_geometry (saveGeometry on close, restoreGeometry at start): the window's place and size
	// while it was last neither maximized nor full screen, and whether it was, kept on a screen that is there now
	// (WindowPlace.fitted). Where windows can't choose their place (Wayland) only the size is kept; on Android the
	// window fills the screen. The windowed place is taken once the window has been still a moment, so the size a
	// window is given as it maximizes (which may come before its new state) is not taken for it.
	property rect windowedPlace: Qt.rect(window.x, window.y, window.width, window.height)
	readonly property int windowedPlaceSettleMs: 300
	Timer {
		id: windowedPlaceSettle
		interval: window.windowedPlaceSettleMs
		onTriggered: window.takeWindowedPlace()
	}
	function takeWindowedPlace() {
		if (window.visibility === Window.Windowed)
			window.windowedPlace = Qt.rect(window.x, window.y, window.width, window.height)
	}
	Connections {
		target: window
		function onXChanged() { windowedPlaceSettle.restart() }
		function onYChanged() { windowedPlaceSettle.restart() }
		function onWidthChanged() { windowedPlaceSettle.restart() }
		function onHeightChanged() { windowedPlaceSettle.restart() }
		function onVisibilityChanged() { windowedPlaceSettle.restart() }
	}
	function restorePlace() {
		let saved = null
		if (Qt.platform.os !== "android") {
			try {
				saved = JSON.parse(String(appSettings.value("window_geometry", "")))
			} catch (error) {
				saved = null
			}
		}
		const valid = saved !== null && typeof saved === "object"
			&& ["x", "y", "width", "height"].every(key => Number.isFinite(saved[key]))
		if (valid) {
			const place = windowPlace.fitted(Qt.rect(saved.x, saved.y, Math.max(window.minimumWidth, saved.width),
				Math.max(window.minimumHeight, saved.height)))
			if (windowPlace.positioned) {
				window.x = place.x
				window.y = place.y
			}
			window.width = place.width
			window.height = place.height
		}
		window.windowedPlace = Qt.rect(window.x, window.y, window.width, window.height)
		if (valid && saved.fullScreen === true)
			window.showFullScreen()
		else if (valid && saved.maximized === true)
			window.showMaximized()
		else
			window.visible = true
	}
	function savePlace() {
		if (Qt.platform.os === "android")
			return
		if (windowedPlaceSettle.running) {
			windowedPlaceSettle.stop()
			window.takeWindowedPlace()
		}
		const place = window.windowedPlace
		appSettings.setValue("window_geometry", JSON.stringify({x: place.x, y: place.y, width: place.width,
			height: place.height, maximized: window.visibility === Window.Maximized,
			fullScreen: window.visibility === Window.FullScreen}))
	}

	// sync_media: the system's media controls (MPRIS on Linux, desktopMedia) are told what is playing as it changes,
	// and what they ask for is done as the transport's buttons do it (media_command).
	function syncMedia() {
		const tracks = playback.album.tracks ?? []
		const index = playback.trackIndex
		if (index < 0 || index >= tracks.length) {
			desktopMedia.update({state: "stopped"})
			return
		}
		const track = tracks[index]
		desktopMedia.update({state: playback.playing ? "playing" : "paused", title: track.title,
			artist: track.artist || playback.album.artist, album: playback.album.title, coverKey: playback.album.key,
			duration: playback.durationMs, track: track.path, volume: transport.volumePercent,
			canNext: transport.nextEnabled})
	}
	Connections {
		target: playback
		function onPlayingChanged() { window.syncMedia() }
		function onDurationChanged() { window.syncMedia() }
		function onTrackChanged() { window.syncMedia() }
		function onAlbumChanged() { window.syncMedia() }
		function onVolumeChanged() { window.syncMedia() }
	}
	Connections {
		target: transport
		function onNextEnabledChanged() { window.syncMedia() }
	}
	readonly property real fullVolumePercent: 100
	// set_system_bars (Android): the status and navigation bars in the background colour, as it fades too.
	readonly property color systemBarsColor: Theme.background
	onSystemBarsColorChanged: desktopMedia.setSystemBars(window.systemBarsColor)
	Connections {
		target: desktopMedia
		function onCommand(name, value) {
			switch (name) {
			case "next": playback.next(); break
			case "previous": playback.previous(); break
			case "seek":
				playback.seek(value)
				window.syncMedia()
				break
			case "volume": playback.volume = Math.pow(value / window.fullVolumePercent, 2); break
			case "raise":
				if (window.visibility === Window.Minimized)
					window.showNormal()
				window.raise()
				window.requestActivate()
				break
			case "quit": window.close(); break
			case "play":
				if (!playback.playing)
					playback.togglePlay()
				break
			case "pause":
				if (playback.playing)
					playback.togglePlay()
				break
			}
		}
	}

	// The last run's session (save_session, save_session_palette and the volume): the playing album, its track and
	// the place in it, and the colours the window showed, with what they were worked out from (palette_preferences),
	// so they are shown again only while those still give them.
	function saveSession(withBrowsing) {
		if (withBrowsing && !appSettings.libraryOverridden)
			browsingRestore.save()
		const tracks = playback.album.tracks ?? []
		if (playback.trackIndex >= 0 && playback.trackIndex < tracks.length) {
			appSettings.setValue("session/track", tracks[playback.trackIndex].path)
			appSettings.setValue("session/album", playback.album.key)
			appSettings.setValue("session/position", playback.savedPositionMs())
		}
		appSettings.setValue("session/palette", JSON.stringify({colors: themeColors.shownColors(),
			preferences: window.palettePreferences()}))
		appSettings.setValue("volume", transport.volumePercent)
		appSettings.sync()
	}
	function palettePreferences() {
		return {colors: Theme.savedColors, dynamic: Theme.dynamicTheme, mode: Theme.themeBrightness}
	}
	// finish_playback: nothing is left to resume.
	function forgetSession() {
		for (const key of ["session/track", "session/album", "session/position"])
			appSettings.remove(key)
	}
	// load_session_palette: the colours the last run ended in, while the theme settings still give them and its album
	// is still there to resume; null otherwise.
	function sessionPalette() {
		if (!folderListing.isFile(String(appSettings.value("session/track", "")))
			|| !folderListing.isFolder(String(appSettings.value("session/album", ""))))
			return null
		try {
			const snapshot = JSON.parse(String(appSettings.value("session/palette", "{}")))
			if (snapshot === null || typeof snapshot.colors !== "object" || snapshot.colors === null
				|| JSON.stringify(snapshot.preferences) !== JSON.stringify(window.palettePreferences()))
				return null
			return snapshot.colors
		} catch (error) {
			return null
		}
	}

	// restore_last_session: the last run's album is read and shown open, its track current but not playing, at the
	// place it was left, in its colours at once (fades are for later album changes). Its case flies from its cell
	// when the album is in the grid, else it is shown in its place. Nothing is restored over something playing.
	property string sessionTrack: ""
	function restoreSession() {
		const track = String(appSettings.value("session/track", ""))
		const folder = String(appSettings.value("session/album", ""))
		if (window.somethingPlaying || !folderListing.isFile(track) || !folderListing.isFolder(folder))
			return
		const palette = window.sessionPalette()
		if (palette !== null)
			themeColors.showAtOnce(palette)
		window.sessionTrack = track
		albums.readAlbums(folder)
	}
	// The albums read, kept until the folder's own albums are in the grid, so the case can fly from its cell (the
	// Python app's grid has always been filled first).
	property var sessionAlbums: null
	Connections {
		target: albums
		function onAlbumsRead(folder, read) {
			if (window.sessionTrack === "")
				return
			window.sessionAlbums = read
			window.resumeSession()
		}
		function onScanningChanged() {
			if (!albums.scanning)
				window.resumeSession()
		}
	}
	function resumeSession() {
		if (window.sessionAlbums === null || albums.scanning)
			return
		// The grid makes its cells once it lays out after the albums came in.
		Qt.callLater(() => {
			const track = window.sessionTrack
			const read = window.sessionAlbums
			if (track === "" || read === null)
				return
			window.sessionTrack = ""
			window.sessionAlbums = null
			if (!window.somethingPlaying) {
				for (const album of read) {
					const index = album.tracks.findIndex(entry => entry.path === track)
					if (index < 0)
						continue
					window.showRestoredAlbum(album)
					playback.cueAlbum(album, index, Math.max(0, Number(appSettings.value("session/position", 0))))
					themeColors.followAtOnce(album.key)
					if (albums.rowOf(album.key) >= 0)
						albumGrid.focusKey = album.key
					browsingRestore.schedule()
					return
				}
				// The album no longer holds the track: the window takes the saved theme (Python keeps showing the
				// last run's colours).
				themeColors.followAtOnce("")
			}
			browsingRestore.schedule()
		})
	}
	function showRestoredAlbum(album) {
		const cell = albumGrid.cellOf(album.key)
		const fromGrid = cell !== null && cell.albumCase !== null
		const albumCase = fromGrid ? stage.takeCase(album) : stage.caseInPlace(album, albumView)
		if (albumCase === null)
			return
		albumView.album = album
		window.showCompactLibrary()
		stage.sendTo(albumCase, albumView, stage.layerItIsIn)
		albumView.startOpening(albumCase, !fromGrid)
	}

	// restore_browsing_state: the folders open in the last run open again as they load, the file browser and the
	// albums scroll back to where they were and the album chosen there is chosen again, while the same library and
	// folder are shown; otherwise the folder shown is scrolled into sight and the playing album chosen. It is tried
	// again every tick until nothing moves for a few ticks, and stops at once when anything is pressed, scrolled or
	// typed (cancel_browsing_restore). The folder names stay hidden meanwhile, at most folderNamesLimit.
	QtObject {
		id: browsingRestore
		readonly property var state: {
			try {
				const parsed = JSON.parse(String(appSettings.value("browsing_state", "{}")))
				return parsed !== null && typeof parsed === "object" ? parsed : {}
			} catch (error) {
				return {}
			}
		}
		readonly property int attemptLimit: 100
		readonly property int readyIntervalMs: 30
		readonly property int waitingIntervalMs: 100
		// FOLDER_RESTORE_STEADY_TICKS, and the ticks the whole place must stay put.
		readonly property int steadyFolderTicks: 3
		readonly property int steadyTicks: 3
		property int attempts: 0
		readonly property bool done: browsingRestore.attempts >= browsingRestore.attemptLimit
		property string signature: ""
		property int stable: 0
		property string folderSignature: ""
		property int folderStable: 0
		Component.onCompleted: {
			if (browsingRestore.state.root) {
				folderTree.namesHidden = true
				folderNamesLimit.start()
			}
		}
		function number(value) { return Math.max(0, Math.round(Number(value) || 0)) }
		function schedule() {
			if (!browsingRestore.done)
				restoreTicks.start()
		}
		function cancel() {
			browsingRestore.attempts = browsingRestore.attemptLimit
			restoreTicks.stop()
			folderTree.namesHidden = false
		}
		function save() {
			appSettings.setValue("browsing_state", JSON.stringify({root: folders.rootPath, folder: albums.folder,
				expanded: folderTree.openFolders(), browser_scroll: Math.round(folderTree.scrollValue),
				album: albumGrid.focusKey, album_scroll: albumGrid.scrollValue}))
		}
		function step() {
			const ready = window.sessionTrack === "" && !albums.scanning
			if (ready)
				browsingRestore.attempts += 1
			const state = browsingRestore.state
			const browserScroll = browsingRestore.number(state.browser_scroll)
			const albumScroll = browsingRestore.number(state.album_scroll)
			const matches = state.root === folders.rootPath && state.folder === albums.folder
			if (matches) {
				for (const path of Array.isArray(state.expanded) ? state.expanded : [])
					folderTree.openFolder(String(path))
				folderTree.scrollToValue(browserScroll)
			} else if (albums.folder !== "") {
				folderTree.showFolder(albums.folder)
			}
			if (ready) {
				const album = matches ? String(state.album ?? "") : window.playingKey
				if (albums.rowOf(album) >= 0) {
					albumGrid.focusKey = album
					if (!matches)
						albumGrid.showAlbum(album)
				}
				if (matches)
					albumGrid.scrollTo(Math.min(albumScroll, albumGrid.scrollMaximum))
			}
			const folderSignature = folderTree.scrollMaximum + "," + Math.round(folderTree.scrollValue)
			browsingRestore.folderStable = folderSignature === browsingRestore.folderSignature
				? browsingRestore.folderStable + 1 : 0
			browsingRestore.folderSignature = folderSignature
			const foldersPlaced = !matches || folderTree.scrollMaximum >= browserScroll
			if (foldersPlaced && browsingRestore.folderStable >= browsingRestore.steadyFolderTicks)
				folderTree.namesHidden = false
			const signature = folderTree.scrollMaximum + "," + albumGrid.scrollMaximum + "," + albums.count
			browsingRestore.stable = signature === browsingRestore.signature ? browsingRestore.stable + 1 : 0
			browsingRestore.signature = signature
			const settled = !matches || (folderTree.scrollMaximum >= browserScroll
				&& albumGrid.scrollMaximum >= albumScroll)
			if (ready && settled && browsingRestore.stable >= browsingRestore.steadyTicks) {
				browsingRestore.cancel()
				return
			}
			if (!browsingRestore.done) {
				restoreTicks.interval = ready ? browsingRestore.readyIntervalMs : browsingRestore.waitingIntervalMs
				restoreTicks.start()
			}
		}
	}
	Timer {
		id: restoreTicks
		interval: browsingRestore.readyIntervalMs
		onTriggered: browsingRestore.step()
	}
	// FOLDER_RESTORE_LIMIT_MS
	Timer {
		id: folderNamesLimit
		interval: 2000
		onTriggered: folderTree.namesHidden = false
	}
	Connections {
		target: userInput
		enabled: !browsingRestore.done
		function onHappened() { browsingRestore.cancel() }
	}
	Connections {
		target: folders
		enabled: !browsingRestore.done
		function onDirectoryLoaded() { browsingRestore.schedule() }
	}
	Connections {
		target: albums
		enabled: !browsingRestore.done
		function onScanningChanged() { browsingRestore.schedule() }
	}
	function forgetSettings() {
		// After the page's own accepted or rejected handlers have run.
		Qt.callLater(() => {
			if (window.settingsWindow !== null)
				window.settingsWindow.discarding = true
			settingsLoader.active = false
		})
	}
	Component {
		id: driveComponent
		Drive {}
	}
	// For Drive.qml.
	property alias albumGridItem: albumGrid
	property alias albumViewItem: albumView
	property alias folderTreeItem: folderTree
	property alias albumHeaderItem: albumHeader
	property alias logoItem: logo
	property alias settingsButtonItem: settingsButton
	property alias nowPlayingItem: nowPlaying
	property alias contextMenuItem: contextMenu
	property alias transportItem: transport
	property alias casesStage: stage

	// The background as an item rather than the window's colour, so pictures of the window (Drive.qml) include it.
	// The main window's content sits on the darker panel base (themes.has_dark_base); the app's frame covers it in
	// the theme background but for the content opening.
	Rectangle {
		anchors.fill: parent
		anchors.margins: window.appFrame ? windowFrame.baseInset : 0
		color: Theme.panel
		radius: window.appFrame ? windowFrame.baseRadius : 0
	}

	WindowFrame {
		id: windowFrame
		anchors.fill: parent
		visible: window.appFrame
		titleHeight: window.framedTitleHeight
		titleLeft: window.titleLeft
		// Beside the title bar the logo is merged into the frame on the desktop; compact, nothing is.
		besideTop: Math.max(window.compact ? window.frameBand : window.framedLogoBottom, window.framedTitleHeight)
		footerTop: transport.y - window.transportFrameGap
		rightColumnLeft: window.albumBarShown ? window.width - window.browserStrip : NaN
		// merge_side: the sidebar's column is on the frame while it shows.
		leftColumnRight: window.sidebarShown ? window.framedSidebarRight : NaN
	}

	// On the app's frame (ChunkyBrand with onWindowFrame): in the frame's top left band, as wide as the sidebar,
	// its lettering centred on the file browser's list (PlayerWindow.center_logo_on_browser).
	Logo {
		id: logo
		visible: window.sidebarShown && !window.smallScreen
		x: window.sidebarPane.x
		y: window.sidebarPane.y + (window.appFrame && window.compact ? window.compactLogoGap : 0)
		width: window.sidebarPane.width
		height: window.appFrame ? window.framedLogoHeight : logo.shapes.raisedHeight
		// Without the app's frame it paints its own raised background (ChunkyBrand off the frame).
		raised: !window.appFrame
		windowX: x
		viewWidth: window.width
		// PlayerWindow.center_logo_on_browser: over the folder rows' middle, but never over the settings button where
		// it sits beside the logo (on a small screen it is at the album view's top right, and the logo is hidden; the
		// settings page writes its title where the logo's lettering is).
		readonly property real browserMiddle: folderTree.x + folderTree.viewport.x + Math.floor(folderTree.viewport.width / 2) - x
		letteringCenter: window.smallScreen ? logo.browserMiddle
			: Math.max(logo.browserMiddle, Math.ceil(settingsButton.x + settingsButton.width - x + bounds.width / 2))
		// Part of the title bar (WindowFrame.merge_widget) on the desktop: it moves the window too.
		MouseArea {
			anchors.fill: parent
			enabled: window.appFrame && !window.compact && windowFrame.movesWindow
			onPressed: window.startSystemMove()
			onDoubleClicked: windowFrame.toggleMaximized()
		}
	}

	// BrowserColumn without the app's frame: the file browser and now playing share one raised panel in the browser's
	// shade, below the logo (the sidebar's spacing apart) down to the sidebar's bottom; what is on it sits on its face.
	readonly property rect browserColumnRect: Qt.rect(window.sidebarPane.x, logo.y + logo.height + window.sidebarSpacing,
		window.sidebarPane.width, Math.max(0, window.sidebarPane.y + window.sidebarPane.height
			- (logo.y + logo.height + window.sidebarSpacing)))
	readonly property var browserColumnSurface: (controls.revision, controls.raisedSurface(Qt.rect(0, 0,
		window.browserColumnRect.width, window.browserColumnRect.height), window.browserColumnRect.x, window.width))
	// fit_face: the face's margins, on whole pixels.
	readonly property rect browserColumnFace: {
		const face = window.browserColumnSurface.faceRect
		const left = Math.round(face.x)
		const top = Math.round(face.y)
		return Qt.rect(window.browserColumnRect.x + left, window.browserColumnRect.y + top,
			window.browserColumnRect.width - left - Math.round(window.browserColumnRect.width - face.x - face.width),
			window.browserColumnRect.height - top - Math.round(window.browserColumnRect.height - face.y - face.height))
	}
	Item {
		visible: !window.appFrame && window.sidebarShown
		x: window.browserColumnRect.x
		y: window.browserColumnRect.y
		FilledPath { pathData: window.browserColumnSurface.body; fill: controls.darker(Theme.background, window.surfaceBodyDarker) }
		FilledPath { pathData: window.browserColumnSurface.face; fill: Theme.background }
	}
	readonly property int surfaceBodyDarker: 125
	// The sidebar's column's top: below the logo (the app frame), or the browser column's face.
	readonly property real sidebarColumnTop: window.appFrame ? logo.y + window.logoRoom - window.columnRaise
		: window.browserColumnFace.y
	// The logo and the spacing below it, or nothing where it is left out.
	readonly property real logoRoom: window.smallScreen ? 0 : window.framedLogoHeight + window.sidebarSpacing

	FolderTree {
		id: folderTree
		// The app frame: the sidebar's column below the logo, or below now playing while something plays (now playing
		// above the file browser, the user's design): its well starts where the panel ends, listGap below the title's
		// letters, the heading centred between. Its well ends level with the albums' area, at the pane's bottom
		// (user's choice).
		visible: window.sidebarShown
		x: window.appFrame ? window.sidebarPane.x : window.browserColumnFace.x
		y: window.somethingPlaying ? nowPlaying.y + nowPlaying.height - topPadding : window.sidebarColumnTop
		width: window.appFrame ? window.sidebarPane.width : window.browserColumnFace.width
		height: (window.appFrame ? window.sidebarPane.y + window.sidebarPane.height + controls.browserBottomPadding
			: window.browserColumnFace.y + window.browserColumnFace.height) - y
		windowX: x
		viewWidth: window.width
		// Android's compact page (no scroll bars): the well as far from the window's sides as the albums' (the frame's
		// opening face, window_frame's unpushed edge), the user's request.
		readonly property real frameDepth: (controls.revision, controls.surfaceDepth())
		readonly property real openingFaceEdge: (window.frameBand - frameDepth) / (1 - 2 * frameDepth / window.width)
		rimInset: window.appFrame && window.compact && !Theme.scrollBars ? openingFaceEdge - window.frameBand : NaN
		// The sidebar's pane rests at the frame band (it slides from there in the compact layout).
		// Without the app's frame the strip is measured from the browser column's own edge.
		edgeGap: window.appFrame ? window.frameBand : 0
		// PlayerWindow.place_brand: the first folder's row lines up under the lettering as the lettering sits under the
		// window's top; never less than the thickness, which the search button's face rises by.
		// fit_browser_to_logo: compact, the lettering's gap is measured from the title bar's panel padding.
		readonly property real letteringGap: logo.y + logo.letteringTop
			- (window.compact ? window.framedTitleHeight - window.titlePanelPadding : 0)
		readonly property real belowLogo: y - (logo.y + logo.height)
		// Under now playing the well starts at the panel's end: no more room above it than the thickness needs.
		readonly property real leastTopPadding: Math.ceil((controls.revision, controls.surfaceDepth()))
		topPadding: !window.appFrame ? window.browserPadding : window.somethingPlaying || window.smallScreen ? leastTopPadding
			: Math.max(leastTopPadding, Math.round(logo.letteringBottom + letteringGap - Math.ceil(logo.shadowBottom)
				- belowLogo))
		onMenuRequested: (windowPoint, path) => window.showFolderMenu(windowPoint, path)
		onFolderSelected: (path) => {
			window.closeAlbum()
			window.openFolder(path)
		}
		onFolderChosen: (path) => {
			window.closeAlbum()
			window.openFolder(path)
			// open_compact_folder: compact, choosing a folder shows its albums.
			window.showCompactLibrary()
		}
	}

	// The settings button on the sidebar (PlayerWindow.place_settings_button): centred over the scroll bar's strip,
	// its face's middle on the logo's. (Python's search button is under it; searching is in the right-click menus
	// now, user's design.)
	// update_transport_icons: its accessible name as its tooltip.
	ToolTipArea {
		target: settingsButton
		text: "Settings"
	}
	RaisedButton {
		id: settingsButton
		readonly property var searchSizes: folderTree.searchBar
		// button_paint_rect with centerFlatFace: the face's middle between the shadow's room and the paint rect's foot.
		readonly property real faceMiddle: (window.buttonShadow + window.controlHeadroom
			+ (height - window.buttonShadow - window.controlHeadroom)) / 2
		readonly property rect faceRect: shapes.faceRect
		readonly property real faceHeight: faceRect.height
		// Compact, it sits on the window in the frame's top left corner, where it is beside the logo on the desktop,
		// and only on the folders' page.
		// On a small screen it sits at the album view's top right instead, as far from the window's right edge as it
		// is from the left one beside the logo, while the albums show (the user's design).
		// In the media controls right of Next when the compact row has room (the user's design), on both pages.
		readonly property bool inTransport: window.smallScreen && transport.places.settingsShown
		readonly property rect transportRect: transport.places.settings
		visible: inTransport || (window.smallScreen ? window.headerShown : !window.compact || window.compactPage === "browser")
		opacity: inTransport ? transport.mix : 1
		readonly property real besideLogoX: folderTree.x + folderTree.shapes.searchLeft
		// Mirrored from where the sidebar's pane rests (the frame band), not where it is: compact, it slides away.
		x: inTransport ? transport.x + transportRect.x
			: window.smallScreen ? window.width - (window.frameBand + folderTree.shapes.searchLeft) - width : besideLogoX
		// On a small screen its face is centred on the album header's line (the count's).
		y: inTransport ? transport.y + transportRect.y
			: window.smallScreen ? Math.round(albumHeader.y + albumHeader.height / 2 - (faceRect.y + faceRect.height / 2))
			: window.appFrame && window.compact
			? Math.round(Math.round(window.frameBand + logo.backgroundMiddle) - faceMiddle)
			: Math.round(logo.y + Math.round(logo.backgroundMiddle) - faceMiddle)
		width: inTransport ? transportRect.width : searchSizes.collapsedWidth
		height: inTransport ? transportRect.height : searchSizes.height
		iconName: "settings"
		iconSize: inTransport ? Theme.buttonIconSize : searchSizes.iconSize
		// In the transport it is one of the media buttons, as thick as they are.
		maxDepth: inTransport ? Infinity : controls.titleDepthCap
		centerFlatFace: true
		windowX: x
		viewWidth: window.width
		onClicked: window.editSettings()
	}

	NowPlaying {
		id: nowPlaying
		caseColors: window.caseColors
		visible: window.somethingPlaying && window.sidebarShown
		// At the top of the sidebar's column, below the logo (the user's design; Python's sits at its bottom).
		x: window.appFrame ? window.sidebarPane.x : window.browserColumnFace.x
		width: window.appFrame ? window.sidebarPane.width : window.browserColumnFace.width
		y: window.sidebarColumnTop
		resizable: window.splitColumn
		height: window.splitColumn ? window.compactNowPlayingHeight : implicitHeight
		windowX: x
		viewWidth: window.width
		onCaseClicked: window.openNowPlayingAlbum()
		onMenuRequested: (windowPoint) => window.showPlayingMenu(windowPoint)
		coverLimit: window.appFrame ? window.nowPlayingCoverLimit : Infinity
		onDragged: (delta) => window.dragNowPlaying(delta)
		onDragFinished: (velocity) => window.settleNowPlaying(velocity)
	}

	// setRootIndex: another music folder ends the folder search at once, and its folders are indexed anew.
	Binding { target: folderSearch; property: "rootPath"; value: folders.rootPath }
	Connections {
		target: folders
		function onRootChanged() {
			folderSearch.query = ""
			folderSearch.invalidate()
		}
	}

	// HeaderPanel without the app's frame: a raised panel in the browser's shade behind the album header, floating over
	// the albums at the library's top, LIBRARY_GAP in from its pane; as tall as the header's controls' base (the skip
	// buttons' face) with HEADER_PANEL_PADDING above and below and the surface's depth. The albums start below it.
	readonly property real headerPanelPadding: window.controlHeadroom
	readonly property real headerPanelSidePadding: 12
	readonly property real systemLibraryGap: 16
	// arrange_title_area: the library's margin from its pane's left (library_gap, or compact_gap when compact).
	readonly property real libraryPaneGap: !window.appFrame ? (window.compact ? 0 : window.systemLibraryGap)
		: window.compact ? window.compactLibraryGap : window.libraryGap
	readonly property rect headerPanelRect: Qt.rect(window.libraryPane.x + window.libraryPaneGap, window.libraryPane.y,
		Math.max(0, window.libraryPane.width - window.libraryPaneGap),
		Theme.skipButtonFace + 2 * window.headerPanelPadding + Math.ceil((controls.revision, controls.surfaceDepth())))
	readonly property var headerPanelSurface: (controls.revision, controls.raisedSurface(Qt.rect(0, 0,
		window.headerPanelRect.width, window.headerPanelRect.height), window.headerPanelRect.x, window.width))
	readonly property rect headerPanelFace: window.headerPanelSurface.faceRect
	Item {
		id: headerPanel
		visible: !window.appFrame && window.headerShown
		x: window.headerPanelRect.x
		y: window.headerPanelRect.y
		z: 1
		FilledPath { pathData: window.headerPanelSurface.body; fill: controls.darker(Theme.background, window.surfaceBodyDarker) }
		FilledPath { pathData: window.headerPanelSurface.face; fill: Theme.background }
	}

	// The album header on the title bar (with the app's frame).
	AlbumHeader {
		id: albumHeader
		visible: window.headerShown
		// Without the app's frame: on the header panel's face, HEADER_PANEL_SIDE_PADDING in from its sides
		// (HeaderPanel.place_header), the count centred on the face (the user's choice for the title bar).
		z: 1
		x: window.appFrame ? window.titleLeft + window.titleMarginLeft
			: window.headerPanelRect.x + Math.round(window.headerPanelFace.x) + window.headerPanelSidePadding
		y: window.appFrame ? window.headerTop : window.headerPanelRect.y + window.headerPanelFace.y
		width: Math.max(0, window.appFrame ? window.headerRight - x
			: window.headerPanelRect.x + Math.round(window.headerPanelFace.x + window.headerPanelFace.width)
				- window.headerPanelSidePadding - x)
		height: window.appFrame ? window.framedTitleHeight - (controls.revision, controls.surfaceDepth())
			: window.headerPanelFace.height
		fade: 1 - albumView.gridDimming
		libraryNote: window.libraryNote
	}
	// change_album_size: while the slider is held the grid follows it on a timer (album_scale_timer), at once
	// otherwise.
	property int appliedAlbumScale: appSettings.albumScale
	readonly property int albumScaleDelayMs: 33
	Timer {
		id: albumScaleTimer
		interval: window.albumScaleDelayMs
		onTriggered: window.appliedAlbumScale = appSettings.albumScale
	}
	Connections {
		target: appSettings
		function onAlbumScaleChanged() {
			if (contextMenu.zoomDragging || window.albumPinchScale > 0) {
				if (!albumScaleTimer.running)
					albumScaleTimer.start()
			} else {
				albumScaleTimer.stop()
				window.appliedAlbumScale = appSettings.albumScale
			}
		}
	}
	Binding {
		target: albums
		property: "sortMode"
		value: appSettings.albumSort
	}

	// pinch_albums: a pinch holds the size as a held slider would, scaling the size it began at; finish_album_pinch
	// applies it. 0 while no pinch goes on.
	property int albumPinchScale: 0
	AlbumGrid {
		id: albumGrid
		albumScale: window.appliedAlbumScale
		onPinchStarted: window.albumPinchScale = appSettings.albumScale
		onPinchScaled: (factor) => appSettings.albumScale = Math.max(contextMenu.smallestScale,
			Math.min(contextMenu.largestScale, Math.round(window.albumPinchScale * factor)))
		onPinchFinished: {
			window.albumPinchScale = 0
			albumScaleTimer.stop()
			window.appliedAlbumScale = appSettings.albumScale
		}
		openingShape: window.appFrame ? windowFrame.openingShape : null
		// Nothing lifts while the menu or an open album is over the albums (Python's grid gets a leave event then).
		hoverAllowed: !contextMenu.visible && !albumView.isOpen
		visible: window.libraryShown
		// The library pane past its margin; on the desktop below the title bar (below_title), compact at its top.
		x: window.libraryPane.x + window.libraryPaneGap
		y: window.appFrame && !window.compact ? window.framedTitleHeight : window.libraryPane.y
		// Without a scroll bar (Android) nothing needs the band the workspace leaves for it on the right: the albums
		// reach the frame's band, as the well does, so they sit centred in it (scrollBarBandWidening; it was the
		// window's edge less the band, which made the page grow from nothing as it slid in).
		width: window.libraryPane.x + window.libraryPane.width + window.scrollBarBandWidening - x
		height: window.libraryPane.y + window.libraryPane.height - y
		// place_album_scroll_bar: the albums end where the band would be widened for the scroll bar, so none slide
		// under it, whether or not it shows (the reference dump at 1600 x 1000, with nothing to scroll: a 1238 px
		// viewport). The grid reaches the albums' resting gap from the window's edge, so nothing more is taken off.
		// Without the app's frame the albums start below the floating header panel (place_album_header's covered),
		// and the grid's own scroll bar takes its right while there is more to see.
		topInset: !window.appFrame ? (window.headerShown ? window.headerPanelRect.height : 0)
			: (!window.compact ? window.albumHeaderGap : 0) + window.albumSearchInset
		// Without a scroll bar (Android) the albums keep the same margin on the right as on the left, so they centre.
		viewRightMargin: !Theme.scrollBars ? window.libraryPaneGap
			: window.appFrame ? Math.max(0, window.browserStrip - window.framedGridRightMargin)
			: window.systemGridBarShown ? folderTree.shapes.sideBarRect.width : 0
		stage: stage
		caseColors: window.caseColors
		// PlayerWindow.open_album: an album whose case is in now playing is opened from there, not from its empty cell.
		onMenuRequested: (windowPoint, row) => window.showAlbumMenu(windowPoint, row)
		onAlbumClicked: (row) => {
			const album = albums.album(row)
			if (album.key !== window.playingKey || !stage.isAway(album.key))
				window.openAlbum(album)
		}
	}

	// Without the app's frame the albums' grid keeps its own scroll bar (a part of the grid, so an opened album and the
	// flying cases cover it) at its right, below the header panel, while
	// there is more to see.
	// Decided step by step like Qt's as-needed bar (shown once there is more to see, hidden once there is none), as
	// the bar's own width changes how much there is.
	property bool systemGridBarWanted: false
	// Android has no scroll bars on its lists (ScrollShadowInstaller: ScrollBarAlwaysOff).
	readonly property bool systemGridBarShown: !window.appFrame && Qt.platform.os !== "android" && window.libraryShown
		&& window.systemGridBarWanted
	function updateSystemGridBar() {
		if (!window.systemGridBarWanted && albumGrid.scrollMaximum > 0)
			window.systemGridBarWanted = true
		else if (window.systemGridBarWanted && albumGrid.scrollMaximum <= 0)
			window.systemGridBarWanted = false
	}
	Connections {
		target: albumGrid
		function onScrollMaximumChanged() { Qt.callLater(window.updateSystemGridBar) }
	}
	TrackScrollBar {
		id: systemGridBar
		visible: window.systemGridBarShown
		// QAbstractScrollArea's bar: beside the albums' viewport, below the header panel floating over them (the
		// reference dump: [1204, 76, 60, 647] at 1280 x 800).
		x: albumGrid.x + albumGrid.width - width
		y: albumGrid.y + albumGrid.topInset
		width: folderTree.shapes.sideBarRect.width
		height: Math.max(1, albumGrid.height - albumGrid.topInset)
		windowX: x
		value: albumGrid.scrollValue
		maximum: albumGrid.scrollMaximum
		pageStep: Math.round(albumGrid.height)
		grooveTop: folderTree.shapes.grooveEnd
		grooveBottom: folderTree.shapes.grooveEnd
		grooveSide: folderTree.shapes.grooveSide
		fillsSurface: false
		surface: Theme.background
		accent: Theme.accent
		railAccent: Theme.backgroundAccent
		onMoved: (value) => albumGrid.scrollTo(value)
		onHeldChanged: albumGrid.scrollBarHeld = held
	}

	AlbumView {
		id: albumView
		anchors.fill: albumGrid
		visible: window.libraryShown
		// With the app's frame the album page is the albums' own rect (the dump's library_pages and grid agree).
		pageRect: Qt.rect(albumGrid.x, albumGrid.y, albumGrid.width, albumGrid.height)
		// opening_sides: from the sidebar's right to the frame's right band, or the album scroll bar's wider one.
		topRoom: !window.appFrame ? albumGrid.topInset : window.compact ? 0 : window.albumHeaderGap
		// Compact, the album page's own sides, moved with the page as it slides (the file browser's page beside it is
		// not in the way then).
		openingLeft: window.appFrame ? (window.compact ? window.frameBand + window.compactLibraryShift
			: window.sidebarShown ? Math.max(window.frameBand, window.framedSidebarRight) : window.frameBand) : NaN
		openingRight: window.appFrame
			? (window.albumBarShown ? window.width - window.browserStrip : window.width - window.frameBand)
				+ (window.compact ? window.compactLibraryShift : 0) : NaN
		stageItem: stage
		flightFloor: albumGrid.y + albumGrid.height
		openingShape: window.appFrame ? windowFrame.openingShape : null
		onCloseRequested: window.closeAlbum()
		onMenuRequested: (windowPoint, trackIndex) => window.showOpenAlbumMenu(windowPoint, trackIndex)
		onTrackChosen: (index) => playback.playAlbum(albumView.album, index)
	}

	// The albums' scroll bar on the frame's right band (PlayerWindow.place_album_scroll_bar), only while there is
	// more to see: the band then widens to the file browser's strip, from the window's edge to its folder list,
	// and the bar's track is centred on it. It starts below the header's gap and leaves the frame showing behind it.
	// Measured inside the sidebar (its pane slides when compact), from the frame band. Centred like the folders' bar,
	// so its gaps to the window's edge and to the albums are the same whole number of pixels.
	readonly property real browserStrip: window.frameBand + Math.round(folderTree.shapes.stripRight)
	readonly property bool albumBarShown: Theme.scrollBars && window.appFrame && window.libraryShown
		&& albumGrid.scrollMaximum > 0
	// arrange_title_area: the albums' header gap beside the logo (WINDOW_MARGIN - FRAME_BAND).
	readonly property real albumHeaderGap: window.margin - window.frameBand
	TrackScrollBar {
		id: albumScrollBar
		visible: window.albumBarShown
		readonly property real grooveCenter: width / 2
		x: window.width - controls.pythonRound(window.browserStrip / 2 + albumScrollBar.grooveCenter)
		// Its knob's face rests the end gap inside the albums' area at both ends (user's choice; Python's bar starts
		// at the grid's top inset and ends at its bottom).
		readonly property real endReach: folderTree.shapes.scrollBarEndGap - folderTree.shapes.knobFaceInset
		y: albumGrid.y + endReach
		width: folderTree.shapes.sideBarRect.width
		height: Math.max(1, albumGrid.height - 2 * endReach)
		windowX: x
		value: albumGrid.scrollValue
		maximum: albumGrid.scrollMaximum
		pageStep: Math.round(albumGrid.height)
		grooveTop: folderTree.shapes.grooveEnd
		grooveBottom: folderTree.shapes.grooveEnd
		grooveSide: folderTree.shapes.grooveSide
		fillsSurface: false
		surface: Theme.background
		accent: Theme.accent
		railAccent: Theme.backgroundAccent
		onMoved: (value) => albumGrid.scrollTo(value)
		onHeldChanged: albumGrid.scrollBarHeld = held
	}

	// The status bar (FadingStatusBar) under the central widget: between the frame's side bands, at the window's foot.
	StatusBar {
		id: statusBar
		x: window.appFrame ? window.frameBand : 0
		y: window.height - height
		width: window.width - 2 * x
		onYChanged: Qt.callLater(() => ++statusBar.placeRevision)
		onShownChanged: Qt.callLater(() => ++statusBar.placeRevision)
	}
	property alias statusBarItem: statusBar
	property alias systemGridBarItem: systemGridBar
	TransportBar {
		id: transport
		x: window.appFrame ? window.transportLeft : window.margin
		width: window.width - x - (window.appFrame ? window.transportRightMargin : window.margin)
		windowX: x
		viewWidth: window.width
		height: implicitHeight
		y: window.height - statusBar.room - (window.appFrame ? window.transportBottomMargin : window.systemTransportBottomMargin)
			- height
		mix: window.modeMix
		// update_compact_navigation: not on Android, which has its own Back.
		backShown: window.libraryPage && Qt.platform.os !== "android" && !touchLayoutForced
		textSize: window.buttonTextSize
		// update_album_shortcut: not while the playing album is the one open. Python also takes it away on the file
		// browser's page while the now playing case is there to click; the rewrite keeps it there (user's request).
		readonly property bool showingPlaying: albumView.album !== null && albumView.album.key === window.playingKey
			&& window.playingKey !== "" && !window.browserPage
		albumWanted: !showingPlaying
		settingsWanted: window.smallScreen
		albumEnabled: window.somethingPlaying
		onBackClicked: window.navigateBack()
		onAlbumClicked: window.openNowPlayingAlbum()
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
		// PlayerWindow.library_pages: the grid's and the open album's places together.
		albumsArea: {
			const page = albumView.pageRect
			const left = Math.min(albumGrid.x, page.x)
			const top = Math.min(albumGrid.y, page.y)
			return Qt.rect(left, top, Math.max(albumGrid.x + albumGrid.width, page.x + page.width) - left,
				Math.max(albumGrid.y + albumGrid.height, page.y + page.height) - top)
		}
		behindOpenAlbum: albumView.behindFlights
		gridDimming: albumView.gridDimming
		gridDimmingTarget: albumView.gridDimmingTarget
		dimColor: albumView.dimColor
	}

	// WorkspaceHandle: a PANE_GAP wide strip over the gap between the sidebar and the albums (not in the compact
	// layout, nor while it moves); dragging it sets the sidebar's width.
	MouseArea {
		id: sidebarHandle
		visible: !window.compact && !window.layoutMoving
		x: window.workspaceLeft + Math.round(window.desktopSidebarWidth) - Math.floor(window.paneGap / 2)
		y: window.workspaceTop
		width: window.paneGap
		height: window.workspaceHeight
		cursorShape: Qt.SplitHCursor
		onPositionChanged: (mouse) => {
			if (!pressed)
				return
			const pointer = mapToItem(null, mouse.x, mouse.y).x - window.workspaceLeft
			window.chosenSidebarWidth = Math.max(window.leastSidebarWidth,
				Math.min(window.workspaceWidth - window.leastLibraryWidth, pointer))
		}
		onReleased: appSettings.setValue("sidebar_width", Math.round(window.chosenSidebarWidth))
	}

	// Holds the keyboard focus while no control has it, so the first Tab goes to KeyboardFocus (which moves it along
	// the chain itself, to know it came by key) and not to Qt Quick's own Tab handling.
	Item {
		id: keyCatcher
		focus: true
		Keys.onPressed: (event) => KeyboardFocus.handleTab(keyCatcher, event)
	}
	onActiveFocusItemChanged: {
		if (window.activeFocusItem === null || window.activeFocusItem === window.contentItem)
			Qt.callLater(() => {
				if (window.activeFocusItem === null || window.activeFocusItem === window.contentItem)
					keyCatcher.forceActiveFocus(Qt.OtherFocusReason)
			})
	}

	// The settings, over everything but the window's buttons and grips: at the header's z (1), which it follows, so the
	// album count stays under it; the grips, the context menu and the tooltip after it take the same z to stay above.
	Loader {
		id: settingsLoader
		anchors.fill: parent
		z: 1
		active: false
		sourceComponent: settingsComponent
	}

	WindowEdges {
		anchors.fill: parent
		z: 1
		visible: window.appFrame && windowFrame.movesWindow
		frame: windowFrame
	}

	// The style settings every raised shape is built with (themes.corner_radius, ui_depth).
	Binding { target: controls; property: "cornerRoundness"; value: Theme.cornerRoundness }
	Binding { target: controls; property: "thickness"; value: Theme.thickness }
	Binding { target: controls; property: "buttonScale"; value: Theme.buttonScale }
	// The track list's text size and spacing, which the booklet's layout is measured with.
	Binding { target: openLayout; property: "trackFontSize"; value: Theme.trackListFontSize }
	Binding { target: openLayout; property: "trackVerticalSpacing"; value: Theme.trackListVerticalSpacing }
	// The booklet's thickness, which places its face.
	Binding { target: openLayout; property: "uiDepth"; value: controls.depth }

	// The theme settings, handed to the window's colours as they change (PlayerWindow.apply_settings ->
	// theme_from_now_playing).
	readonly property var themeSettings: [Theme.savedColors, Theme.dynamicTheme, Theme.themeBrightness,
		Theme.themeFadeSeconds]
	onThemeSettingsChanged: themeColors.configure(Theme.savedColors, Theme.dynamicTheme, Theme.themeBrightness,
		Theme.themeFadeSeconds)
	// The sort dropdown's list, over everything.

	// ButtonTextSizing: the text buttons showing share the largest size that fits all of them.
	readonly property int buttonTextSize: {
		let size = Theme.buttonFontSize
		if (window.libraryPage)
			size = Math.min(size, controls.fittedButtonTextSize("Back", Theme.fontFamily, Theme.buttonFontSize,
				transport.backFace, false, Theme.interfaceBold))
		if (window.settingsWindow !== null && window.settingsWindow.visible)
			size = Math.min(size, window.settingsWindow.fittedTextSize)
		return size
	}

	// show_compact_library and show_compact_browser: the pages, only in the compact layout.
	function showCompactLibrary() {
		if (window.compact)
			window.compactPage = "library"
	}
	function showCompactBrowser() {
		if (window.compact)
			window.compactPage = "browser"
	}
	// navigate_back (Back, Esc and the Back key): an open album closes (compact, only from its page), else the compact
	// album page goes back to the folders.
	function navigateBack() {
		if (albumView.album !== null && (!window.compact || window.compactPage === "library"))
			window.closeAlbum()
		else if (window.libraryPage)
			window.showCompactBrowser()
	}
	Shortcut {
		sequences: ["Esc", "Back"]
		// Not while an album is dragged (Escape cancels the drag, AlbumGrid) or a right-click menu is open (Back
		// closes it, ContextMenu).
		enabled: !settingsLoader.active && albumGrid.dragKey === "" && !contextMenu.visible
			&& (window.libraryPage || (!window.compact && albumView.album !== null))
		onActivated: window.navigateBack()
	}
	// play_action (Space, the window's shortcut): play or pause (toggle_play), whatever holds the focus, a button
	// included, which does not click (reference-app/dump_space.py: one toggle and no click on the focused play button,
	// the grid, the file browser and the settings button). Not while a text field holds the focus (Space types there),
	// nor while a page or menu is over the window (KeyboardFocus.trap: the settings, a right-click menu): Python's are
	// windows of their own, which the main window's shortcut does not reach (Space toggled a settings check box).
	readonly property bool textFocused: window.activeFocusItem instanceof TextInput
		|| window.activeFocusItem instanceof TextEdit
	Shortcut {
		sequences: ["Space"]
		enabled: KeyboardFocus.trap === null && !window.textFocused
		onActivated: playback.togglePlay()
	}
	// open_now_playing_album: the playing album, or just its page when it is already open.
	function openNowPlayingAlbum() {
		if (!window.somethingPlaying)
			return
		if (albumView.album !== null && albumView.album.key === window.playingKey) {
			window.showCompactLibrary()
			return
		}
		window.openAlbum(playback.album)
	}

	// Opening an album: its case flies from wherever it is (its cell, now playing, or out of its folder name).
	// Compact, its page shows (show_album).
	function openAlbum(album) {
		if (album === undefined || album.key === undefined)
			return
		if (albumView.album !== null) {
			if (albumView.album.key === album.key)
				return
			// show_album: another album opening over an open one plays only the opening.
			window.closeAlbum(true)
		}
		const albumCase = stage.takeCase(album)
		if (albumCase === null)
			return
		Sounds.caseSound("open")
		albumView.album = album
		// Compact, from the folders page (the album shortcut, a folder's album): the album page slides in while the
		// case flies, so the case flies to where the open album will rest once the page is in, not to where the page
		// is as it starts (it flew to the page's corner off the window's right edge), and comes to rest in it once the
		// page has stopped (the user's report).
		window.showCompactLibrary()
		const pageSlides = window.compact && pageAnimation.running
		stage.sendTo(albumCase, albumView, stage.layerItIsIn,
			pageSlides ? () => Qt.point(-window.compactLibraryShift, 0) : undefined,
			pageSlides ? window.whenPageSettled(albumCase) : undefined)
		albumView.startOpening(albumCase)
	}
	// Runs take once the compact page slide has ended, unless the case has flown on meanwhile (an album closed or
	// another opened during the slide: its flight then decides where it goes).
	property var pageSettledWaits: []
	function whenPageSettled(albumCase) {
		return function (take) {
			if (!pageAnimation.running) {
				take()
				return
			}
			window.pageSettledWaits.push({albumCase: albumCase, take: take})
		}
	}
	Connections {
		target: pageAnimation
		function onRunningChanged() {
			if (pageAnimation.running)
				return
			const waits = window.pageSettledWaits
			window.pageSettledWaits = []
			for (const wait of waits) {
				if (wait.albumCase.flight === null && stage.inFlight(wait.albumCase))
					wait.take()
			}
		}
	}

	// album_in_now_playing (now_playing_case_placement): Python's now playing holds the playing album's case only
	// while it is shown with its cover big enough to press, and otherwise (the compact albums page, a short sidebar)
	// leaves it in its grid cell. Here now playing always holds it, and its cell shows the footprint (the user's
	// report: the playing album must not show among the albums).
	readonly property bool nowPlayingHoldsCase: true
	onNowPlayingHoldsCaseChanged: {
		const key = window.playingKey
		if (key === "" || (albumView.album !== null && albumView.album.key === key))
			return
		if (window.nowPlayingHoldsCase)
			stage.placeAtOnce(playback.album, nowPlaying)
		else
			stage.returnAtOnce(key)
	}
	// Closing: the playing album's case goes to now playing, any other one home to the grid; the case's closing
	// sound plays (close_album, show_albums) unless silent.
	function closeAlbum(silent) {
		const album = albumView.album
		if (album === null)
			return
		albumView.album = null
		if (silent !== true)
			Sounds.caseSound("close")
		const albumCase = stage.takeCase(album)
		if (albumCase === null) {
			albumView.dropPaper()
			return
		}
		albumView.startClosing(albumCase)
		if (album.key === window.playingKey && window.nowPlayingHoldsCase)
			stage.sendTo(albumCase, nowPlaying, stage.overEverything)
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
				stage.sendHome(stage.takeCase({key: previous}), true)
			if (window.playingKey !== "" && window.playingKey !== openKey && window.nowPlayingHoldsCase) {
				// Now playing off the screen (the compact albums page): the case goes there at once rather than
				// flying out of sight.
				if (!window.sidebarShown) {
					stage.placeAtOnce(playback.album, nowPlaying)
				} else {
					const albumCase = stage.takeCase(playback.album)
					if (albumCase !== null)
						stage.sendTo(albumCase, nowPlaying, stage.behindTheOpenAlbum)
				}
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
				// finish_playback: the closing sound, once, whether an album was open or not.
				playback.finish()
				window.forgetSession()
				window.closeAlbum(true)
				Sounds.caseSound("close")
			}
		}
	}

	// PlayerWindow.next_album: the first album with tracks after the playing one in the grid's order, or null when
	// there is none, the playing album is not in the folder shown, or Continuous playback is off (then Next stops at
	// the album's last track and the album playing out ends playback).
	function nextAlbum() {
		if (!Theme.continuousPlayback)
			return null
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

	// The right-click menus (user's design): each opens with a search bar that searches only the part of the window
	// it was opened on (the folders, the albums shown, the open album's tracks), and Python's items for what was
	// clicked (show_folder_menu, show_metadata_menu).
	ContextMenu {
		id: contextMenu
		z: 1
	}
	// What each menu searches, and where its results show (area(): in the window's content, for the Android search
	// that lifts to the top, ContextMenu.searchArea): the file browser, the albums, the open album's booklet.
	function contentRectOf(item, rect) {
		const corner = item.mapToItem(window.contentItem, rect.x, rect.y)
		return Qt.rect(corner.x, corner.y, rect.width, rect.height)
	}
	function folderScope() {
		return {text: folderSearch.query, apply: (text) => { folderSearch.query = text },
			area: () => window.contentRectOf(folderTree, Qt.rect(0, 0, folderTree.width, folderTree.height))}
	}
	function albumScope() {
		return {text: albums.filter, apply: (text) => { albums.filter = text }, coversAlbums: true,
			area: () => window.contentRectOf(albumGrid, Qt.rect(0, 0, albumGrid.width, albumGrid.height))}
	}
	function trackScope() {
		return {text: albumView.trackFilter, apply: (text) => { albumView.trackFilter = text },
			area: () => window.contentRectOf(albumView, albumView.bookletRect)}
	}
	// The whole window's content moves up under the lifted Android search (ContextMenu.contentShift), the menu
	// itself excepted (it takes the move back off).
	contentItem.transform: Translate { y: -contextMenu.contentShift }
	// The album grid's first row stays out from under the lifted search bar, the grid at the top of its results.
	readonly property real albumSearchInset: contextMenu.scope !== null && contextMenu.scope.coversAlbums === true
		? contextMenu.liftedCover : 0
	onAlbumSearchInsetChanged: albumGrid.scrollTo(0)
	// open_in_file_manager: a failure shows on the status bar.
	function openInFileManager(folder, selectedFile) {
		const error = folderListing.openInFileManager(folder, selectedFile)
		if (error !== "")
			statusBar.showMessage("Unable to open folder: " + error)
	}
	function fileManagerItem(folder, selectedFile) {
		return {text: folderListing.fileManagerLabel(), action: () => window.openInFileManager(folder, selectedFile)}
	}
	// show_folder_menu: on a folder's row, the folder in the file manager (not on Android).
	function showFolderMenu(point, path) {
		const items = path !== "" && folderListing.hasFileManager() && folderListing.isFolder(path)
			? [window.fileManagerItem(path, "")] : []
		contextMenu.openAt(point, window.folderScope(), items)
	}
	// show_metadata_menu for an album (or one of its tracks, by index; -1 for the album): Navigate to album for the
	// playing one in now playing, View metadata, and its folder (or the track's, the track selected on Windows) in the
	// file manager.
	function albumItems(album, trackIndex, navigable) {
		const items = []
		if (navigable)
			items.push({text: "Navigate to album", action: () => window.navigateToPlayingAlbum()})
		if (album === null)
			return items
		const track = trackIndex >= 0 ? album.tracks[trackIndex] : null
		items.push({text: "View metadata", action: () => window.openMetadataEditor(album, trackIndex)})
		if (folderListing.hasFileManager())
			items.push(track !== null ? window.fileManagerItem(folderListing.parentFolder(track.path), track.path)
				: window.fileManagerItem(album.key, ""))
		return items
	}
	// The album grid's menu also holds the sort order and the album size (the user's design: Python has them on the
	// title bar).
	function showAlbumMenu(point, row) {
		contextMenu.openAt(point, window.albumScope(), row >= 0 ? window.albumItems(albums.album(row), -1, false) : [],
			true)
	}
	function showOpenAlbumMenu(point, trackIndex) {
		contextMenu.openAt(point, window.trackScope(), window.albumItems(albumView.album, trackIndex, false))
	}
	function showPlayingMenu(point) {
		if (!window.somethingPlaying)
			return
		// On the compact folders page the albums are on the other page, out of sight: the search there is the file
		// browser's, under now playing (the user's choice).
		contextMenu.openAt(point, window.browserPage ? window.folderScope() : window.albumScope(),
			window.albumItems(playback.album, -1, true))
	}
	// navigate_to_playing_album: the playing album's folder opened (in the library, or as the library when it is
	// outside it) and the album scrolled to the middle of the grid once its folder's albums are in. (Python starts
	// from the folder playback started in, playing_from, which the rewrite does not keep: the album's parent.)
	property string albumToReveal: ""
	function navigateToPlayingAlbum() {
		const key = playback.album.key
		if (key === undefined)
			return
		const folder = folderListing.parentFolder(key)
		window.showCompactLibrary()
		if (albums.folder === folder) {
			if (albumView.album !== null)
				window.closeAlbum()
			if (albumGrid.revealAlbum(key))
				return
		}
		window.albumToReveal = key
		const root = folders.rootPath
		if (folder === root || folder.startsWith(root + "/")) {
			window.closeAlbum()
			window.openFolder(folder)
		} else {
			window.openLibrary(folder, folder)
		}
	}
	Connections {
		target: albums
		function onScanningChanged() {
			if (!albums.scanning && window.albumToReveal !== "")
				Qt.callLater(() => {
					albumGrid.revealAlbum(window.albumToReveal)
					window.albumToReveal = ""
				})
		}
	}

	// open_metadata_editor: one editor at a time (an open one comes to the front). While it saves, playback lets go
	// of the files being written (prepare_metadata_save) and opens the track again afterwards
	// (resume_metadata_playback); saved albums are read again and shown (refresh_metadata).
	property MetadataEditor metadataEditor: null
	function openMetadataEditor(album, trackIndex) {
		if (window.metadataEditor !== null) {
			window.metadataEditor.raise()
			window.metadataEditor.requestActivate()
			return
		}
		window.metadataEditor = metadataEditorComponent.createObject(null, {appFrame: window.appFrame,
			transientParent: window, album: album, trackIndex: trackIndex})
		window.metadataEditor.show()
	}
	Component {
		id: metadataEditorComponent
		MetadataEditor {
			onSavingStarted: (paths) => playback.releaseForSave(paths)
			onSaved: albums.refreshFolder(album.key)
			onSaveFinished: playback.resumeAfterSave()
			onAccepted: window.forgetMetadataEditor()
			onRejected: window.forgetMetadataEditor()
		}
	}
	function forgetMetadataEditor() {
		if (window.metadataEditor === null)
			return
		window.metadataEditor.destroy()
		window.metadataEditor = null
	}
	Connections {
		target: albums
		function onAlbumsRefreshed(keys) {
			for (const key of keys) {
				const album = albums.refreshedAlbum(key)
				playback.updateAlbum(album)
				if (albumView.album !== null && albumView.album.key === key)
					albumView.album = album
			}
		}
	}

	// The tooltips shown in this window (raised_tooltip), over everything.
	RaisedToolTip { z: 1 }
	// Any touch that begins ends the last long press's hold (TouchPress), wherever it lands, and every finger's place
	// is noted there for the hovers to leave out; it only listens.
	Item {
		anchors.fill: parent
		z: 1
		PointHandler {
			id: fingerTracker
			acceptedDevices: PointerDevice.TouchScreen
			onActiveChanged: {
				if (fingerTracker.active) {
					TouchPress.held = false
					TouchPress.fingerTravel = 0
				}
				TouchPress.fingerDown = fingerTracker.active
			}
			onPointChanged: {
				const point = fingerTracker.point
				TouchPress.lastFingerPoint = point.scenePosition
				if (fingerTracker.active)
					TouchPress.fingerTravel = Math.max(TouchPress.fingerTravel, Math.hypot(
						point.scenePosition.x - point.scenePressPosition.x, point.scenePosition.y - point.scenePressPosition.y))
			}
		}
	}
}
