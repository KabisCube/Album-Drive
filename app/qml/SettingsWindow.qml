import QtQuick
import QtQuick.Effects
import "SettingsCatalog.js" as Catalog
import "ListeningText.js" as ListeningText

// theme_settings.ThemeSettingsDialog: the Settings window with its tab column on the frame's left band (each page ends
// with its own Restore defaults), the open tab's page in the frame's opening with its scroll bar on the right band, and Cancel and
// OK below. Every row saves its setting at once under the Python app's key (queue_preview); OK keeps the changes and
// Cancel puts back what was saved when the window opened (done). The library's root shows at once too. The tab column
// scrolls in its own strip when the tabs do not fit, and the page stacks each label above its control when the wide
// layout does not fit (prepare_pages). A window too narrow for the page beside the tabs shows them one at a time
// (update_compact): the tab list, and the page with Back below it. It is shown in the main window, over its
// interface, rather than as a window of its own (the user's design; see FramedPage).
FramedPage {
	id: settings
	// The music library as the window opens: what Cancel goes back to.
	property string originalRoot: ""
	property string originalFolder: ""
	// The root being shown (theme_settings' library_folder).
	property string libraryFolder: ""
	// ButtonTextSizing: the size the app's text buttons share, and the largest at which this window's fit.
	property int buttonTextSize: Theme.buttonFontSize
	readonly property int fittedTextSize: Math.min(settings.tabsFittedSize, cancelButton.fittedSize, okButton.fittedSize)
	// queue_preview and done: the library to show now, while the window is open and after it closes.
	signal libraryPreviewed(string root, string folder)
	// show_recap: the shown period's recap, opened by the main window.
	signal recapRequested(var summary)
	// open_quick_start: the first time setup, opened by the main window with this colour choice checked.
	signal firstRunRequested(string choice)

	// Compact, an open page is titled with its tab (the tab list beside it is gone); the tab list is the settings.
	title: settings.showingCompactPage ? (settings.tabs[settings.currentTab]?.title ?? "Settings") : "Settings"
	darkBase: true
	footerTop: settings.pageBottom
	// Compact, the page fills the opening; the tab list on its own leaves no opening (the frame shows round it).
	leftColumnRight: !settings.compact ? settings.tabColumnRight
		: settings.listAlone ? settings.width - settings.stripWidth : NaN
	rightColumnLeft: settings.width - settings.stripWidth

	function open(root, folder) {
		settings.loadValues()
		settings.statsPeriod = undefined
		settings.clearArmed = false
		settings.statsRead++
		settings.originalRoot = root
		settings.originalFolder = folder
		settings.libraryFolder = root
		settings.pageShown = !settings.compact
		// On Android they always open fresh, at the first tab (compact: the tab list), at the top: reopening a page
		// with nothing around it was confusing there (the user's request). Elsewhere they open where they were left.
		if (settings.reopensWhereLeft)
			settings.restorePlace()
		else
			settings.openFresh()
		settings.visible = true
		settings.placeOpened = true
	}
	// ThemeSettingsDialog.keyPressEvent: Escape and Back go from a compact page back to the tabs; otherwise Escape
	// keeps the settings (accept), and so does Back except on Android, where it drops them (reject).
	onEscaped: (back) => {
		if (settings.compact && settings.pageShown)
			settings.showList()
		else if (back && Qt.platform.os === "android")
			settings.reject()
		else
			settings.accept()
	}
	onRejected: {
		settings.restoreOriginals()
		if (settings.libraryFolder !== settings.originalRoot)
			settings.libraryPreviewed(settings.originalRoot, settings.originalFolder)
	}
	// keyPressEvent: on a compact page Escape and Back go back to the tab list; otherwise Escape closes the window
	// keeping the changes, and Android's Back drops them.
	readonly property bool showingCompactPage: settings.compact && settings.pageShown
	Shortcut {
		sequences: [StandardKey.Cancel]
		onActivated: {
			if (settings.showingCompactPage)
				settings.showList()
			else
				settings.accept()
		}
	}
	Shortcut {
		sequence: "Back"
		onActivated: {
			if (settings.showingCompactPage)
				settings.showList()
			else if (Qt.platform.os === "android")
				settings.reject()
			else
				settings.accept()
		}
	}

	// window_frame.FRAME_BAND; TAB_COLUMN_PADDING and ACTION_FRAME_GAP (both FRAME_BAND); the page strip's width
	// (ScrollStrip: the scroll bar's 60); the form's margins (16), SETTING_INDENT, its horizontal spacing (16) and
	// CONTROL_MAX_WIDTH; the button spacing in the action row (6).
	readonly property real tabColumnPadding: settings.frameBand
	readonly property real actionFrameGap: settings.frameBand
	// The right band widens to hold the page's scroll bar (ScrollStrip); Android has no scroll bars, so its band
	// stays a frame band and the page reaches it (the user's choice).
	readonly property real stripWidth: !Theme.scrollBars ? settings.frameBand : 60
	readonly property real formMargin: 16
	readonly property real settingIndent: 16
	readonly property real fieldGap: 16
	readonly property real controlMaxWidth: 300
	readonly property real actionSpacing: 6
	// themes.ThemedButton.sizeHint: the text's advance at the default button font size (button_font_metrics) and 40,
	// at the button scale, two headrooms across; 44 at the scale, a headroom and two shadows down.
	readonly property real buttonTextRoom: 40
	readonly property real controlHeadroom: 12
	readonly property real buttonShadow: 9
	readonly property real buttonFaceHeight: 44
	readonly property real buttonHeight: Theme.scaledButton(settings.buttonFaceHeight) + settings.controlHeadroom
		+ 2 * settings.buttonShadow
	// ThemedButton.sizeHint's width, or the text's least width at the size it is drawn at when that is wider (a
	// small button size or a larger button text scale): no button is narrower than its text (the user's design).
	function buttonWidth(text) {
		return Math.max(Theme.scaledButton(controls.textAdvance(text, Theme.fontFamily, Theme.defaultButtonFontSize, Theme.interfaceBold)
			+ settings.buttonTextRoom) + 2 * settings.controlHeadroom,
			controls.leastButtonWidth(text, Theme.fontFamily, Theme.buttonFontSize, Theme.interfaceBold))
	}
	// layout_actions: narrower than responsive.NARROW_WIDTH, Restore defaults and Check for updates say less.
	readonly property real narrowWidth: 640
	readonly property bool shortTexts: settings.width < settings.narrowWidth
	// Each page ends with its own Restore defaults (the user's design; Python has one under the tabs for all of them).
	readonly property string restoreText: settings.shortTexts ? "Reset defaults" : "Restore defaults"

	// update_compact: the tab list and the open page show one at a time when the page beside the tab column (with
	// its scroll strip's room, which counts while hidden) and the page strip would be narrower than
	// COMPACT_PAGE_MIN_WIDTH, and always on Android; the list first (show_page), the page once a tab opens.
	readonly property real compactPageMinWidth: 420
	// The tab column is as wide as its widest tab asks (the tab list's QVBoxLayout), capped, though never narrower
	// than a tab's text (the user's design).
	readonly property real wideTabButtonWidth: Math.max(Math.min(settings.controlMaxWidth,
		Math.max(...settings.tabs.map(tab => settings.buttonWidth(tab.title)))),
		...settings.tabs.map(tab => controls.leastButtonWidth(tab.title, Theme.fontFamily, Theme.buttonFontSize,
			Theme.interfaceBold)))
	readonly property real compactBelowWidth: settings.contentLeft + settings.stripWidth + settings.wideTabButtonWidth
		+ 2 * settings.tabColumnPadding + settings.compactPageMinWidth + settings.stripWidth
	// On Android it follows the screen's orientation, as the main window does (portrait compact, landscape not).
	readonly property bool compact: Qt.platform.os === "android" ? settings.height > settings.width
		: settings.width < settings.compactBelowWidth
	property bool pageShown: false
	readonly property bool listAlone: settings.compact && !settings.pageShown
	onCompactChanged: settings.pageShown = !settings.compact
	// Back: from the open page to the tab list. On Android too (Python leaves it to the system's Back there): it shows
	// there is a list to go back to (the user's request).
	readonly property bool backShown: settings.compact && settings.pageShown
	function showList() {
		settings.pageShown = false
	}

	// The action row: the frame's footer, a frame band above the window's bottom; Cancel (not on Android) and OK as
	// wide as the wider one's size hint at the row's right end, Back at its left, after OverflowControls' count
	// label (an empty QLabel here) and the row's spacing (measured 16 px) while the row has room for it.
	readonly property real actionsTop: settings.height - settings.actionFrameGap - settings.buttonHeight
	readonly property real actionWidth: Math.max(settings.buttonWidth("Cancel"), settings.buttonWidth("OK"))
	readonly property bool cancelShown: Qt.platform.os !== "android"
	readonly property int actionCount: settings.cancelShown ? 2 : 1
	readonly property real actionRowWidth: settings.width - settings.contentLeft - settings.contentRight
	readonly property real backWidth: settings.buttonWidth("Back")
	// layout_actions: Cancel and OK are as wide as the wider one only while the row holds that (with Back when it
	// shows); otherwise each is its own size hint.
	readonly property bool actionsEqual: (settings.backShown ? settings.backWidth + settings.actionSpacing : 0)
		+ settings.actionCount * settings.actionWidth + (settings.actionCount - 1) * settings.actionSpacing
		<= settings.actionRowWidth
	readonly property real cancelWidth: settings.actionsEqual ? settings.actionWidth : settings.buttonWidth("Cancel")
	readonly property real okWidth: settings.actionsEqual ? settings.actionWidth : settings.buttonWidth("OK")
	// OverflowControls.refresh (fill): the row's buttons (Back, then a stretch, which takes no spacing, then Cancel
	// and OK) after the count label (an empty QLabel, 10 wide, and the row's spacing) while there is room for it.
	// While they fit they fill the row, Back at its left and the others at its right; otherwise they page
	// (SnapPager) between scroll arrows that take their room only while there is somewhere to go, clipped to the
	// page.
	readonly property real countLabelRoom: 16
	readonly property var actionExtents: {
		const widths = []
		if (settings.backShown)
			widths.push(settings.backWidth)
		if (settings.cancelShown)
			widths.push(settings.cancelWidth)
		widths.push(settings.okWidth)
		const extents = []
		let x = 0
		for (const width of widths) {
			extents.push([x, x + width])
			x += width + settings.actionSpacing
		}
		return extents
	}
	readonly property real actionContentWidth: settings.actionExtents[settings.actionExtents.length - 1][1]
	readonly property real actionLeft: settings.actionRowWidth >= settings.actionContentWidth + settings.countLabelRoom
		? settings.countLabelRoom : 0
	readonly property real actionAvailable: Math.max(1, settings.actionRowWidth - settings.actionLeft)
	readonly property bool actionsFit: settings.actionContentWidth <= settings.actionAvailable
	// OverflowControls.arrow_width: round(32 at the button scale) and a headroom on both sides.
	readonly property real actionArrowFaceRoom: 32
	readonly property real actionArrowWidth: Theme.scaledButton(settings.actionArrowFaceRoom) + 2 * settings.controlHeadroom
	SnapPager {
		id: actionPager
		items: [settings.backShown ? backButton : null, settings.cancelShown ? cancelButton : null, okButton]
			.filter(button => button !== null)
	}
	readonly property alias actionPager: actionPager
	function layoutActions(animate) {
		actionPager.update(settings.actionExtents, settings.actionAvailable,
			settings.actionArrowWidth, animate)
	}
	onActionExtentsChanged: settings.layoutActions(false)
	onActionAvailableChanged: settings.layoutActions(false)
	onActionsFitChanged: settings.layoutActions(false)
	// reveal_focus: a button the keyboard focus reaches is paged into view.
	function revealAction(index) {
		if (!actionPager.paging)
			return
		actionPager.reveal(index)
		settings.layoutActions(true)
	}
	function scrollActions(direction) {
		actionPager.scroll(direction)
		settings.layoutActions(true)
	}
	// The page the buttons show through: from the left arrow to the page's end (or the right arrow) while paging.
	readonly property real actionViewportLeft: settings.contentLeft + settings.actionLeft
		+ (actionPager.paging ? actionPager.leftArrow : 0)
	readonly property real actionViewportWidth: !actionPager.paging ? settings.actionAvailable
		: Math.max(1, Math.min(actionPager.pageWidth,
			settings.actionRowWidth - actionPager.rightArrow - settings.actionLeft - actionPager.leftArrow))
	// A button's left in the window: filling the row while they fit, else as the pager has scrolled them.
	function actionX(index) {
		if (!actionPager.paging) {
			const fromRight = settings.actionContentWidth - settings.actionExtents[index][0]
			return index === 0 && settings.backShown ? settings.actionViewportLeft
				: settings.actionViewportLeft + settings.actionAvailable - fromRight
		}
		return settings.actionViewportLeft - Math.round(actionPager.offset) + settings.actionExtents[index][0]
	}
	// The page and the tab list end a frame band above the action row; compact, the row is under both, the window's
	// layout spacing (Fusion's 6) above it.
	readonly property real compactActionGap: 6
	readonly property real pageBottom: settings.actionsTop - (settings.compact ? settings.compactActionGap
		: settings.actionFrameGap)

	// The tab column is as wide as its widest button, Restore defaults; its scroll strip (a ScrollStrip, 60 wide, on its
	// left) shows while the tabs overflow the column (hide_when_unneeded), from the title bar to a frame band above the
	// window's bottom. On its own (compact) the list is as wide as the window, its buttons as wide as the list; while
	// it overflows the page strip scrolls it and it ends at that strip's face_left (measured 11 px into the strip).
	readonly property real tabViewTop: settings.titleBarHeight
	readonly property real tabViewHeight: Math.max(0, (settings.compact ? settings.pageBottom
		: settings.height - settings.actionFrameGap) - settings.tabViewTop)
	readonly property real tabListHeight: settings.tabs.length * settings.buttonHeight
	readonly property real tabScrollMaximum: Math.max(0, settings.tabListHeight - settings.tabViewHeight)
	readonly property bool tabsOverflow: settings.tabScrollMaximum > 0
	readonly property real tabStripRoom: settings.tabsOverflow && !settings.compact ? settings.stripWidth : 0
	readonly property real stripFaceLeft: 11
	readonly property real tabLeft: settings.contentLeft + settings.tabStripRoom + settings.tabColumnPadding
	readonly property real tabColumnRight: !settings.compact ? settings.contentLeft + settings.tabStripRoom
		+ settings.wideTabButtonWidth + 2 * settings.tabColumnPadding
		: settings.width - (settings.tabsOverflow ? settings.stripWidth - settings.stripFaceLeft : settings.contentRight)
	readonly property real tabButtonWidth: settings.compact
		? Math.max(0, settings.tabColumnRight - settings.tabLeft - settings.tabColumnPadding) : settings.wideTabButtonWidth

	// The page: the frame's opening, from the tab column (compact, the frame band) to the page strip, below the title
	// bar to the footer.
	readonly property real pageLeft: settings.compact ? settings.contentLeft : settings.tabColumnRight
	readonly property rect page: Qt.rect(settings.pageLeft, settings.titleBarHeight,
		settings.width - settings.stripWidth - settings.pageLeft, settings.pageBottom - settings.titleBarHeight)

	// ---- The tabs: a column of buttons, the open one highlighted (mark_current_tab), Restore defaults below ----
	readonly property var tabs: Catalog.tabs({showsDisplay: true,
		showsWindow: Qt.platform.os !== "android"})
	property int currentTab: 0
	// The tab list (tab_scroll's viewport): the buttons one under another, scrolled by the wheel (TopSnap) and the
	// strip's bar, with the halftone fades at the ends it can scroll towards.
	property real tabScroll: 0
	function scrollTabsTo(value) {
		settings.wantedTabScroll = -1
		settings.tabScroll = Math.max(0, Math.min(settings.tabScrollMaximum, value))
	}
	onTabScrollMaximumChanged: settings.wantedTabScroll >= 0 ? settings.applyWantedTabScroll()
		: settings.scrollTabsTo(settings.tabScroll)
	Item {
		id: tabView
		objectName: "tabView"
		visible: !settings.compact || settings.listAlone
		y: settings.tabViewTop
		width: settings.tabColumnRight
		height: settings.tabViewHeight
		clip: true
		// The fades are painted on the list's background (paint_scroll_background), under the buttons.
		EdgeFade {
			width: tabView.width
			height: settings.fadeHeight
			atBottom: false
			shown: settings.tabScroll > 0
			color: Theme.background
		}
		EdgeFade {
			y: tabView.height - settings.fadeHeight
			width: tabView.width
			height: settings.fadeHeight
			atBottom: true
			shown: settings.tabScroll < settings.tabScrollMaximum
			color: Theme.background
		}
		Repeater {
			id: tabButtons
			model: settings.tabs
			delegate: RaisedButton {
				required property var modelData
				required property int index
				objectName: "tab-" + modelData.title
				readonly property int fittedSize: controls.fittedButtonTextSize(text, Theme.fontFamily,
					Theme.buttonFontSize, shapes.faceRect, false, Theme.interfaceBold)
				x: settings.tabLeft
				y: index * settings.buttonHeight - settings.tabScroll
				width: settings.tabButtonWidth
				height: settings.buttonHeight
				text: modelData.title
				textSize: settings.buttonTextSize
				// mark_current_tab: a tab list on its own screen is a menu, so no tab there stands out as open.
				highlighted: index === settings.currentTab && !settings.compact
				windowX: x
				viewWidth: settings.width
				onClicked: settings.openTab(index)
			}
		}
		// scroll_snap.layout_bands of the tab list's QVBoxLayout: each button's face, the shadow room left out.
		TopSnap {
			id: tabSnap
			value: settings.tabScroll
			maximum: settings.tabScrollMaximum
			bands: {
				const bands = []
				for (let index = 0; index < settings.tabs.length; ++index) {
					const top = index * settings.buttonHeight
					const bottom = top + settings.buttonHeight
					const faceTop = Math.min(top + settings.buttonShadow + settings.controlHeadroom - formMetrics.faceDepth,
						bottom)
					bands.push([top, bottom, faceTop, Math.max(faceTop, bottom - settings.buttonShadow + formMetrics.faceDepth)])
				}
				return bands
			}
			singleStep: settings.scrollStep
			pageStep: tabView.height
			held: tabScrollBar.held || tabTouch.busy
			onScrollRequested: (value) => {
				if (!(tabSnap.settling && settings.wantedTabScroll >= 0))
					settings.scrollTabsTo(value)
			}
		}
		TouchFlick {
			id: tabTouch
			position: settings.tabScroll
			maximum: settings.tabScrollMaximum
			onMoved: (value) => settings.scrollTabsTo(value)
		}
	}
	// The tab strip's bar, centred in the strip, its knob's face resting the end gap inside the list at both ends (as
	// the page's bar).
	TrackScrollBar {
		id: tabScrollBar
		objectName: "tabScrollBar"
		visible: Theme.scrollBars && settings.tabsOverflow && !settings.compact
		readonly property real endReach: settings.barMetrics.endGap - settings.barMetrics.knobFaceInset
		width: settings.barMetrics.width
		x: settings.contentLeft + controls.pythonRound(settings.stripWidth / 2 - width / 2)
		y: settings.tabViewTop + endReach
		height: Math.max(1, settings.tabViewHeight - 2 * endReach)
		windowX: x
		value: Math.round(settings.tabScroll)
		maximum: settings.tabScrollMaximum
		pageStep: Math.round(settings.tabViewHeight)
		grooveTop: settings.barMetrics.grooveEnd
		grooveBottom: settings.barMetrics.grooveEnd
		grooveSide: settings.barMetrics.grooveSide
		fillsSurface: false
		surface: Theme.background
		accent: Theme.accent
		railAccent: Theme.backgroundAccent
		onMoved: (value) => settings.scrollTabsTo(value)
	}
	readonly property int tabsFittedSize: {
		let size = Theme.buttonFontSize
		for (let index = 0; index < tabButtons.count; ++index)
			size = Math.min(size, tabButtons.itemAt(index)?.fittedSize ?? size)
		return size
	}
	function openTab(index) {
		// Wanted before the switch: the new page's height change must not save the old page's scroll as this tab's.
		settings.wantedPageScroll = settings.tabScrolls[index] ?? 0
		settings.currentTab = index
		settings.pageShown = true
		pageView.applyWanted()
	}
	// Each tab keeps its scroll position while the window is open (prepare_pages).
	property var tabScrolls: ({})

	// The settings open where they were left (the user's request; Python's dialog always opens at its first tab, at
	// the top): the open tab, each tab's scroll, the tab list's scroll and, compact, whether a page or the list
	// showed. Kept under settings_place as JSON when the settings hide, by the tabs' titles (the tabs differ by
	// platform). A scroll waits for its page (made in the background) to be tall enough.
	readonly property string placeKey: "settings_place"
	// Only a page that was opened keeps its place: one being made counts as hidden for a moment first.
	property bool placeOpened: false
	property real wantedPageScroll: -1
	property real wantedTabScroll: -1
	function restorePlace() {
		let place = null
		try {
			place = JSON.parse(String(appSettings.value(settings.placeKey, "null")))
		} catch (error) {
			place = null
		}
		if (place === null || typeof place !== "object")
			return
		const scrolls = {}
		settings.tabs.forEach((tab, index) => {
			const saved = Number(place.scrolls?.[tab.title])
			if (Number.isFinite(saved) && saved > 0)
				scrolls[index] = saved
		})
		settings.tabScrolls = scrolls
		const foundIndex = settings.tabs.findIndex(tab => tab.title === place.tab)
		const restoredTab = foundIndex >= 0 ? foundIndex : settings.currentTab
		// Wanted before the switch, as in openTab.
		settings.wantedPageScroll = scrolls[restoredTab] ?? 0
		settings.currentTab = restoredTab
		if (settings.compact && place.pageShown === true)
			settings.pageShown = true
		settings.wantedTabScroll = Number.isFinite(Number(place.tabScroll)) ? Number(place.tabScroll) : 0
		pageView.applyWanted()
		settings.applyWantedTabScroll()
	}
	readonly property bool reopensWhereLeft: Qt.platform.os !== "android"
	function openFresh() {
		settings.tabScrolls = {}
		settings.wantedPageScroll = 0
		settings.currentTab = 0
		settings.wantedTabScroll = 0
		pageView.applyWanted()
		settings.applyWantedTabScroll()
	}
	function applyWantedTabScroll() {
		if (settings.wantedTabScroll < 0)
			return
		settings.tabScroll = Math.max(0, Math.min(settings.tabScrollMaximum, settings.wantedTabScroll))
		if (settings.tabScrollMaximum >= settings.wantedTabScroll)
			settings.wantedTabScroll = -1
	}
	function rememberPlace() {
		const scrolls = {}
		settings.tabs.forEach((tab, index) => {
			const scroll = settings.tabScrolls[index]
			if (scroll !== undefined && scroll > 0)
				scrolls[tab.title] = Math.round(scroll)
		})
		appSettings.setValue(settings.placeKey, JSON.stringify({tab: settings.tabs[settings.currentTab]?.title ?? "",
			scrolls: scrolls, tabScroll: Math.round(settings.tabScroll), pageShown: settings.pageShown}))
	}

	// The settings' search (the window's right-click menu, user's design): on the open tab, a setting shows while the
	// text is in its section's name or its own label, a section while any of its settings shows.
	property string settingsFilter: ""
	MenuPress {
		onRequested: (windowPoint) => settingsMenu.openAt(windowPoint, {text: settings.settingsFilter,
			apply: (text) => { settings.settingsFilter = text }}, [])
	}
	ContextMenu {
		id: settingsMenu
		parent: settings.contentItem
	}
	// After the window's first frame, the other tabs' pages are made in the background.
	property bool pagesPreloading: false
	// Set as the settings close, before they are destroyed: every page goes, so the ones still being made in the
	// background are stopped by their Loaders instead of being cut off by the destruction (which Qt reports as
	// "Object or context destroyed during incubation" and "Cannot create delegate").
	property bool discarding: false
	Connections {
		target: settings
		enabled: !settings.pagesPreloading
		function onFrameSwapped() { settings.pagesPreloading = true }
	}
	// The open tab's page (null until it is made), and a form with no rows for the sizes every page shares.
	readonly property Item pageForm: (pageForms.count, pageForms.itemAt(settings.currentTab)?.item ?? null)
	SettingsForm {
		id: formMetrics
		visible: false
		host: settings
		sections: []
		windowX: 0
		viewWidth: settings.width
	}
	// For Drive.qml.
	property alias menu: settingsMenu
	readonly property var pageFormItem: settings.pageForm
	property alias pageSnapItem: pageSnap
	property alias tabSnapItem: tabSnap
	function rowLabel(row) {
		if (row.kind === "text" || row.kind === "note")
			return settings.rowText(row.kind === "text" ? row.textId : row.noteId)
		return row.labelId !== undefined ? settings.rowText(row.labelId) : row.label
	}
	// The page's last part: a Defaults section with the tab's Restore defaults, its row named after the tab (the
	// user's design; shown while the search is empty, as it restores the whole page).
	function restoreSection(tabIndex) {
		return {title: "Defaults", rows: [{kind: "button", label: (settings.tabs[tabIndex]?.title ?? "") + " settings",
			text: "Restore defaults", shortText: "Reset defaults", action: "restoreTab", tab: tabIndex}]}
	}
	function shownSections(tabIndex, filter) {
		const sections = settings.tabs[tabIndex]?.sections ?? []
		// No filter (nothing but spaces, as textMatches trims it): every section, as the same objects, so the page's
		// rows are not made again.
		if (folderSearch.textMatches("", filter))
			return sections.filter(section => section.rows.length > 0).concat(settings.restoreSection(tabIndex))
		const shown = []
		for (const section of sections) {
			// A line of text belongs to the row above it (the library's root under Root folder, the stats under
			// Recap) and shows with it.
			const rows = []
			let previousShown = false
			for (const row of section.rows) {
				const shown = folderSearch.textMatches(section.title, filter)
					|| folderSearch.textMatches(settings.rowLabel(row), filter)
					|| (row.kind === "text" && previousShown)
				if (shown)
					rows.push(row)
				previousShown = shown
			}
			if (rows.length > 0)
				shown.push({title: section.title, rows: rows})
		}
		return shown
	}

	// ---- The page: the open tab's form on the panel base, scrolled by the wheel and the scroll bar ----
	// label_column_width: the widest label on any page (notes left out) with LABEL_COLUMN_GAP, at most
	// SETTING_LABEL_WIDTH.
	readonly property real labelColumnGap: 24
	readonly property real settingLabelWidth: 320
	readonly property real labelColumnWidth: {
		let widest = 0
		for (const tab of settings.tabs)
			for (const section of tab.sections)
				for (const row of section.rows)
					if (row.label !== undefined)
						widest = Math.max(widest, controls.textAdvance(row.label, Theme.fontFamily, Theme.mainFontSize, Theme.interfaceBold))
		return Math.min(settings.settingLabelWidth, widest + settings.labelColumnGap)
	}
	// prepare_pages: the labels go above their controls (QFormLayout.WrapAllRows) when the window is narrower than
	// responsive.NARROW_WIDTH or the wide layout would not fit the page (wide_layout_width: the label column, the
	// form's spacing, the widest field's least width and the form's margins). A field's least width is its control's
	// (at most CONTROL_MAX_WIDTH) and, beside a reset button, wrap_setting_reset's spacing and the button; NumericSlider's
	// is its ThemeSlider's (15, measured) and SLIDER_VALUE_WIDTH (SLIDER_VALUE_GAP is 0).
	readonly property real sliderLeastWidth: 15 + formMetrics.sliderValueWidth
	readonly property real checkBoxRoomBase: 42
	function fieldLeastWidth(row) {
		let least = 0
		switch (row.kind) {
		case "check": least = Theme.scaledButton(settings.checkBoxRoomBase) + 2 * settings.controlHeadroom; break
		case "slider": least = settings.sliderLeastWidth; break
		case "combo": least = Math.min(settings.controlMaxWidth, Theme.comboHintWidth(settings.comboOptions(row.optionsId)))
			break
		case "swatch": least = formMetrics.swatchWidth; break
		case "button":
		case "note": least = Math.min(settings.controlMaxWidth, settings.buttonWidth(row.text ?? "")); break
		default: return 0
		}
		return row.resettable ? least + formMetrics.resetSpacing + formMetrics.resetWidth : least
	}
	readonly property real wideLayoutWidth: {
		let widest = 0
		for (const tab of settings.tabs)
			for (const section of tab.sections)
				for (const row of section.rows)
					widest = Math.max(widest, settings.fieldLeastWidth(row))
		return settings.labelColumnWidth + settings.fieldGap + widest + 2 * settings.formMargin
	}
	readonly property bool narrow: settings.width < settings.narrowWidth || settings.wideLayoutWidth > settings.page.width
	// update_vertical_spacing: the settings' vertical spacing, -40 to 40.
	readonly property int verticalSpacing: Theme.settingsVerticalSpacing
	// QScrollArea's single step (20 px), QApplication.wheelScrollLines of them a wheel notch; the halftone fades.
	readonly property real scrollStep: 20
	readonly property real fadeHeight: 24
	readonly property var barMetrics: controls.scrollBarMetrics()

	Rectangle {
		id: pageView
		objectName: "page"
		visible: !settings.compact || settings.pageShown
		x: settings.page.x
		y: settings.page.y
		width: settings.page.width
		height: settings.page.height
		color: Theme.panel
		clip: true
		// Cut to the frame's rounded opening, not to its square bounds, so no corner shows over the rim.
		layer.enabled: settings.cutsToOpening
		layer.effect: MultiEffect {
			maskEnabled: true
			maskSource: pageViewCut
			maskThresholdMin: 0.5
			maskSpreadAtMin: 1
		}
		OpeningCut {
			id: pageViewCut
			opening: settings.openingShape
			offset: Qt.point(pageView.x, pageView.y)
		}
		property real scroll: 0
		readonly property real maximum: Math.max(0, Math.round((settings.pageForm?.implicitHeight ?? 0) - pageView.height))
		function scrollTo(value) {
			// A scroll by the user (or a control brought into sight) replaces one still waiting for its page.
			settings.wantedPageScroll = -1
			pageView.scroll = Math.max(0, Math.min(pageView.maximum, value))
			settings.tabScrolls[settings.currentTab] = pageView.scroll
		}
		// A remembered scroll, as far as the page reaches yet; it keeps waiting until the page is tall enough.
		function applyWanted() {
			if (settings.wantedPageScroll < 0)
				return
			const wanted = settings.wantedPageScroll
			pageView.scroll = Math.max(0, Math.min(pageView.maximum, wanted))
			if (pageView.maximum >= wanted)
				settings.wantedPageScroll = -1
		}
		onMaximumChanged: {
			if (settings.wantedPageScroll >= 0)
				pageView.applyWanted()
			else
				pageView.scrollTo(pageView.scroll)
		}
		// QScrollArea.focusNextPrevChild: a control Tab gives the focus to is scrolled into sight
		// (ensureWidgetVisible, with its default 50 px margins).
		readonly property real focusMargin: 50
		Connections {
			target: KeyboardFocus
			function onMoved(item) {
				const form = settings.pageForm
				if (form === null || !KeyboardFocus.inside(form, item))
					return
				const top = item.mapToItem(form, 0, 0).y
				const bottom = top + item.height
				if (top < pageView.scroll + pageView.focusMargin)
					pageView.scrollTo(top - pageView.focusMargin)
				else if (bottom > pageView.scroll + pageView.height - pageView.focusMargin)
					pageView.scrollTo(bottom - pageView.height + pageView.focusMargin)
			}
		}

		// prepare_pages: every tab's page is made once and kept, so changing tab is quick (making a page's rows is
		// the slow part); only the open tab's page shows.
		Repeater {
			id: pageForms
			model: settings.tabs.length
			delegate: Loader {
				id: pageLoader
				required property int index
				readonly property bool current: pageLoader.index === settings.currentTab
				property bool made: false
				onCurrentChanged: if (pageLoader.current) pageLoader.made = true
				active: (pageLoader.made || pageLoader.current || settings.pagesPreloading) && !settings.discarding
				// The open tab's page is made at once; the rest in the background, finished at once if opened first.
				asynchronous: !pageLoader.current
				visible: pageLoader.current
				// The search filters the open tab; the others keep the filter they had until they open, so typing
				// remakes only the open page's rows.
				property string heldFilter: ""
				readonly property string filter: pageLoader.current ? settings.settingsFilter : pageLoader.heldFilter
				onFilterChanged: pageLoader.heldFilter = pageLoader.filter
				// Likewise the page's width, layout and place in the window: a hidden page keeps them as they were, so
				// resizing the window lays out and leans the open page's controls only; a page catches up as it opens.
				property real heldWidth: pageView.width
				property bool heldNarrow: settings.narrow
				property real heldWindowX: settings.page.x
				property real heldViewWidth: settings.width
				Component.onCompleted: {
					pageLoader.heldWidth = pageLoader.pageWidth
					pageLoader.heldNarrow = pageLoader.narrow
					pageLoader.heldWindowX = pageLoader.windowX
					pageLoader.heldViewWidth = pageLoader.viewWidth
				}
				readonly property real pageWidth: pageLoader.current ? pageView.width : pageLoader.heldWidth
				readonly property bool narrow: pageLoader.current ? settings.narrow : pageLoader.heldNarrow
				readonly property real windowX: pageLoader.current ? settings.page.x : pageLoader.heldWindowX
				readonly property real viewWidth: pageLoader.current ? settings.width : pageLoader.heldViewWidth
				onPageWidthChanged: pageLoader.heldWidth = pageLoader.pageWidth
				onNarrowChanged: pageLoader.heldNarrow = pageLoader.narrow
				onWindowXChanged: pageLoader.heldWindowX = pageLoader.windowX
				onViewWidthChanged: pageLoader.heldViewWidth = pageLoader.viewWidth
				sourceComponent: Component {
					SettingsForm {
						y: -pageView.scroll
						width: pageLoader.pageWidth
						height: Math.max(pageView.height, implicitHeight)
						host: settings
						narrow: pageLoader.narrow
						sections: settings.shownSections(pageLoader.index, pageLoader.filter)
						filter: pageLoader.filter
						windowX: pageLoader.windowX
						viewWidth: pageLoader.viewWidth
						viewTop: pageView.scroll
						viewHeight: pageView.height
						fadeHeight: settings.fadeHeight
						scrollMaximum: pageView.maximum
					}
				}
			}
		}
		TopSnap {
			id: pageSnap
			value: pageView.scroll
			maximum: pageView.maximum
			bands: settings.pageForm?.snapBands ?? []
			singleStep: settings.scrollStep
			pageStep: pageView.height
			held: pageScrollBar.held || pageTouch.busy
			// A settle while a remembered scroll waits for its page is left out: the page is still too short.
			onScrollRequested: (value) => {
				if (!(pageSnap.settling && settings.wantedPageScroll >= 0))
					pageView.scrollTo(value)
			}
		}
		TouchFlick {
			id: pageTouch
			position: pageView.scroll
			maximum: pageView.maximum
			onMoved: (value) => pageView.scrollTo(value)
		}
	}
	// ScrollStrip: the page's scroll bar on the right band, centred between the page and the window's edge, its
	// knob's face resting the end gap inside the page at both ends (as the albums' bar); hidden when the page fits.
	// With the tab list on its own it scrolls the list (follow_current_page).
	TrackScrollBar {
		id: pageScrollBar
		objectName: "pageScrollBar"
		// Android has no scroll bars (the page strip is the app frame's, ScrollBarAlwaysOff); a finger scrolls.
		visible: Theme.scrollBars
			&& (settings.listAlone ? settings.tabsOverflow : pageView.visible && pageView.maximum > 0)
		readonly property real endReach: settings.barMetrics.endGap - settings.barMetrics.knobFaceInset
		width: settings.barMetrics.width
		x: settings.width - controls.pythonRound(settings.stripWidth / 2 + width / 2)
		y: settings.page.y + endReach
		height: Math.max(1, settings.page.height - 2 * endReach)
		windowX: x
		value: Math.round(settings.listAlone ? settings.tabScroll : pageView.scroll)
		maximum: settings.listAlone ? settings.tabScrollMaximum : pageView.maximum
		pageStep: Math.round(settings.listAlone ? settings.tabViewHeight : pageView.height)
		grooveTop: settings.barMetrics.grooveEnd
		grooveBottom: settings.barMetrics.grooveEnd
		grooveSide: settings.barMetrics.grooveSide
		fillsSurface: false
		surface: Theme.background
		accent: Theme.accent
		railAccent: Theme.backgroundAccent
		onMoved: (value) => settings.listAlone ? settings.scrollTabsTo(value) : pageView.scrollTo(value)
	}

	// The combos' list, over everything.
	property var dropdownRow: null
	DropdownPopup {
		id: settingsPopup
		parent: settings.contentItem
		anchors.fill: parent
		z: 1
		onChosen: (index) => {
			if (settings.dropdownRow !== null && settings.dropdownRow.key !== "")
				settings.setValue(settings.dropdownRow, settingsPopup.dropdown.options[index].value)
		}
	}
	function openDropdown(dropdown, row) {
		settings.dropdownRow = row
		settingsPopup.dropdown = dropdown
		// show: the opening click, the drop and the keyboard focus, so Escape closes the list, not the settings.
		settingsPopup.show()
	}

	// ---- The rows' values: read once as the window opens, saved as they change ----
	// Every row's key with its saved value (or none) as the window opened, for Cancel; and the values shown.
	property var originals: ({})
	property var values: ({})
	readonly property var settingRows: {
		const rows = []
		for (const tab of settings.tabs)
			for (const section of tab.sections)
				for (const row of section.rows)
					if (row.key !== undefined && row.key !== "")
						rows.push(row)
		return rows
	}
	// QSettings hands back what it read from its file as text; the row's default tells the type.
	function typed(row, saved) {
		if (saved === undefined || saved === null)
			return row.fallback
		if (typeof row.fallback === "boolean")
			return saved === true || saved === "true"
		if (typeof row.fallback === "number") {
			const number = Number(saved)
			return Number.isFinite(number) ? number : row.fallback
		}
		return String(saved)
	}
	// open_quick_start: the setup's choice for the colours shown now, the dynamic theme's brightness or the fixed theme
	// of the background's lightness.
	readonly property real darkLightness: 0.5
	readonly property var dynamicChoices: ["any", "dark", "light"]
	function firstRunChoice() {
		if (settings.value(settings.dynamicThemeRow)) {
			const mode = String(settings.value(settings.rowOf("artwork_theme_mode")))
			return settings.dynamicChoices.includes(mode) ? mode : settings.dynamicChoices[0]
		}
		return Theme.background.hslLightness < settings.darkLightness ? "fixed_dark" : "fixed_light"
	}
	// After the setup is accepted: its choices show in the rows (the library too), and Cancel still puts back what
	// was saved when this window opened.
	function reloadValues() {
		const values = {}
		for (const row of settings.settingRows)
			values[row.key] = settings.typed(row, appSettings.contains(row.key) ? appSettings.value(row.key) : undefined)
		settings.values = values
		settings.dynamicBrightness = settings.value(settings.dynamicThemeRow)
			? settings.value(settings.rowOf("artwork_theme_mode")) : "any"
		if (appSettings.libraryRoot !== settings.libraryFolder) {
			settings.libraryFolder = appSettings.libraryRoot
			settings.libraryPreviewed(appSettings.libraryRoot, appSettings.lastFolder)
		}
	}
	function loadValues() {
		const originals = {}
		const values = {}
		for (const row of settings.settingRows) {
			const present = appSettings.contains(row.key)
			const saved = present ? appSettings.value(row.key) : undefined
			originals[row.key] = {present: present, value: saved}
			values[row.key] = settings.typed(row, saved)
		}
		settings.originals = originals
		settings.values = values
		settings.persistThemes()
	}
	function value(row) {
		return settings.values[row.key] ?? row.fallback
	}
	function setValue(row, value) {
		// The stats' period is no setting: it only picks what the Stats tab shows.
		if (row.optionsId === "statsPeriods") {
			settings.statsPeriod = value
			return
		}
		if (!settings.chooseThemeSetting(row, value))
			settings.storeValue(row, value)
	}
	function storeValue(row, value) {
		const values = Object.assign({}, settings.values)
		values[row.key] = value
		settings.values = values
		appSettings.setValue(row.key, value)
	}
	// A colour's default is the fixed theme's of the brightness shown (brightness_color).
	function swatchDefault(row) {
		return Theme.fixedThemes[settings.fixedBrightness()][row.key] ?? row.fallback
	}
	function isDefault(row) {
		if (row.kind === "swatch")
			return settings.swatchDefault(row) === undefined
				|| Qt.colorEqual(settings.swatchValue(row), settings.swatchDefault(row))
		return settings.value(row) === row.fallback
	}
	// update_dependencies: what turns a row's control off (SettingsCatalog's enabledWhen), and
	// update_reset_buttons: a reset button shows while its row is enabled and its value is not the default.
	readonly property var dynamicThemeRow: ({key: "artwork_theme_enabled", fallback: true})
	readonly property var thicknessRow: ({key: "ui_thickness", fallback: 100})
	function rowEnabled(row) {
		switch (row.enabledWhen) {
		case "notDynamic": return !settings.value(settings.dynamicThemeRow)
		case "thick": return settings.value(settings.thicknessRow) > 0
		}
		return (row.kind !== "button" && row.kind !== "note") || settings.actionEnabled(row.action ?? "")
	}
	// The rows' tooltips (ThemeSettingsDialog's setToolTip calls, as they stand once update_dependencies has run): a
	// check box's label has its box's; "" for none.
	readonly property var rowTips: ({
		firstTimeSetup: "Run first time setup.",
		ui_scale: "Make everything larger or smaller. Works on top of your display scale, and applies after a restart.",
		system_window_frame: "Use your system's title bar and border instead of Album Drive's own.",
		continuous_playback: "At the end of an album, jump to the next one in the folder.",
		artwork_theme_enabled: "Match app colors to the playing album.",
		selected_color_theme: "Use a saved theme when dynamic colors are off or artwork is unavailable.",
		corner_roundness: "0%: square corners. 100%: fully rounded.",
		ui_thickness: "Set button depth. 0 px makes buttons flat and silent.",
		ui_font: "Choose the interface font.",
		main_font_size: "Control all text sizes while keeping their default proportions.",
		case_speed: "Speed up or slow down opening and closing albums. 200% is instant.",
		button_size: "Standard button height in pixels. Also sizes dropdowns, tabs, and checkboxes.",
		button_font_scale: "Resize button, dropdown, and tab text.",
		handwriting_font_scale: "Resize titles on covers without artwork.",
		audio_output_device: "Choose speakers or headphones for all audio.",
		hover_rotation: "Set how far albums tilt on hover.",
		i_like_cleaning: "Keep albums tilted until you tidy up.",
		listening_stats_enabled: "Count plays for Stats and the yearly recap."
	})
	// add_numeric: the other text scales.
	readonly property string fontScaleTip: "Adjust the default proportion relative to the main text size. 100% keeps the default size ratio."
	function rowTip(row) {
		if (row.kind === "text")
			return row.textId === "library" ? settings.libraryFolder : ""
		if (row.kind === "button" || row.kind === "note")
			return settings.rowTips[row.action] ?? ""
		const key = row.key ?? ""
		// update_dependencies: swatches set by the dynamic theme say so; the selected text's says what it colours.
		if (row.kind === "swatch") {
			if (!settings.rowEnabled(row))
				return "Set by dynamic theming"
			return key === "theme_selected_text_color" ? "Text on selected rows and menu items."
				: "Choose " + String(row.label).toLowerCase()
		}
		// show_dynamic_brightness and update_dependencies.
		if (key === "artwork_theme_mode")
			return settings.value(settings.dynamicThemeRow) ? "Choose light, dark, or any album colors."
				: "Choose the light or dark theme."
		if (key === "button_sound_volume")
			return settings.rowEnabled(row) ? "" : "Flat buttons are silent."
		if (settings.rowTips[key] !== undefined)
			return settings.rowTips[key]
		return key.endsWith("_font_scale") ? settings.fontScaleTip : ""
	}
	// SettingResetButton
	function resetTip(row, label) { return "Reset " + String(label).toLowerCase() + " to default" }
	function resetShown(row) {
		const enabled = row.resetWhen === "dynamic" ? settings.value(settings.dynamicThemeRow) : settings.rowEnabled(row)
		return row.resettable === true && enabled && !settings.isDefault(row)
	}
	function reset(row) {
		settings.setValue(row, row.kind === "swatch" ? settings.swatchDefault(row) : row.fallback)
	}
	// NumericSlider and ScaleSlider: the slider's whole steps and where the value is among them.
	function sliderSteps(row) {
		const value = settings.value(row)
		if (row.stops !== undefined) {
			let nearest = 0
			for (let index = 1; index < row.stops.length; ++index)
				if (Math.abs(row.stops[index] - value) < Math.abs(row.stops[nearest] - value))
					nearest = index
			return {minimum: 0, maximum: row.stops.length - 1, position: nearest, singleStep: 1}
		}
		const factor = Catalog.sliderFactor(row)
		const minimum = controls.pythonRound(row.low * factor)
		const maximum = controls.pythonRound(row.high * factor)
		// NumericSlider: setSingleStep(max(1, round(step * factor))).
		return {minimum: minimum, maximum: maximum,
			position: Math.max(minimum, Math.min(maximum, controls.pythonRound(value * factor))),
			singleStep: Math.max(1, controls.pythonRound(row.step * factor))}
	}
	function setSliderPosition(row, position) {
		if (row.stops !== undefined) {
			settings.setValue(row, row.stops[position])
			return
		}
		const value = position / Catalog.sliderFactor(row)
		settings.setValue(row, row.fractional ? value : Math.trunc(value))
	}
	// put back every setting as it was saved when the window opened
	function restoreOriginals() {
		for (const key in settings.originals) {
			const original = settings.originals[key]
			if (original.present)
				appSettings.setValue(key, original.value)
			else
				appSettings.remove(key)
		}
		if (settings.persistedThemes.present)
			appSettings.setValue("saved_color_themes", settings.persistedThemes.value)
		else
			appSettings.remove("saved_color_themes")
	}

	// The texts the rows show.
	// labelWidth: the narrow layout's label width (0 when wide); the library's root then goes on a line of its own,
	// its middle elided to fit (prepare_pages).
	function rowText(id, labelWidth) {
		switch (id) {
		case "library": {
			const path = folderListing.shownPath(settings.libraryFolder)
			return (labelWidth ?? 0) > 0
				? "Currently:\n" + controls.middleElidedText(path, Theme.fontFamily, Theme.mainFontSize, labelWidth, Theme.interfaceBold)
				: "Currently: " + path
		}
		// update_scale_restart and update_frame_restart.
		case "scaleRestart": return settings.scalePending
			? "Album Drive restarts to use " + Catalog.formatG(settings.values["ui_scale"]) + "×."
			: "Scale changes apply after a restart."
		case "frameRestart": return settings.framePending ? "Album Drive restarts to switch the window border."
			: "Window border changes apply after a restart."
		case "version": return settings.updateNote !== "" ? settings.updateNote : "Version " + appUpdates.version
		// stats_summary with nothing tracked yet.
		case "stats": return settings.statsSummary.plays > 0 ? ListeningText.totalText(settings.statsSummary)
			: "Nothing yet."
		}
		return ""
	}
	// ---- The Stats tab (add_stats, fill_stats_periods, show_stats, clear_stats) ----
	// Read when the page opens and after Clear, as the Python dialog reads them (not on every play).
	property int statsRead: 0
	// The chosen period (a year, or "all"); undefined: the newest year with plays, else all time.
	property var statsPeriod: undefined
	readonly property var statsYears: (settings.statsRead, listeningStats.years())
	readonly property var statsPeriodOptions: [{label: "All time", value: "all"}].concat(
		settings.statsYears.map(year => ({label: String(year), value: year})))
	readonly property var shownStatsPeriod: settings.statsPeriod !== undefined ? settings.statsPeriod
		: settings.statsYears.length > 0 ? settings.statsYears[0] : "all"
	readonly property var statsSummary: (settings.statsRead,
		listeningStats.summary(settings.shownStatsPeriod === "all" ? null : settings.shownStatsPeriod))
	// The first press of Clear asks for a second.
	property bool clearArmed: false
	function clearStats() {
		if (!settings.clearArmed) {
			settings.clearArmed = true
			return
		}
		settings.clearArmed = false
		listeningStats.clear()
		settings.statsPeriod = undefined
		settings.statsRead++
	}

	// The UI scale this run started at (ui_scale.active_ui_scale).
	readonly property real activeUiScale: uiScale.active
	readonly property bool scalePending: Number(settings.values["ui_scale"] ?? 1) !== settings.activeUiScale
	readonly property bool framePending: (settings.values["system_window_frame"] ?? false) !== appSettings.systemWindowFrame

	function comboOptions(id) {
		switch (id) {
		// update_brightness_options: "Best fit" only while the dynamic theme is on.
		case "brightness": return (settings.value(settings.dynamicThemeRow) ? [{label: "Best fit", value: "any"}] : [])
			.concat([{label: "Dark", value: "dark"}, {label: "Light", value: "light"}])
		// saved_color_themes: the defaults, then the user's own.
		case "savedThemes": return Theme.savedThemes.map(theme => ({label: theme.name, value: theme.id}))
		case "fonts": {
			// The bundled fonts, then the system's (each family once).
			const options = [{label: "Album Round (default)", value: Theme.defaultFontId}]
			const listed = new Set([Theme.defaultFontFamily])
			for (const font of bundledFonts)
				if (!listed.has(font.family)) {
					options.push({label: font.family, value: font.id})
					listed.add(font.family)
				}
			for (const family of appSettings.fontFamilies())
				if (!listed.has(family))
					options.push({label: family, value: Theme.systemFontPrefix + family})
			return options
		}
		case "audioOutputs": {
			// refresh_audio_devices: the system's default first; a saved device that is gone shows as unavailable.
			const options = [{label: "OS default", value: ""}]
			for (const output of appSettings.audioOutputs())
				options.push({label: output.label, value: output.id})
			const saved = settings.values["audio_output_device"] ?? ""
			if (!options.some(option => option.value === saved))
				options.push({label: "Unavailable device (using OS default)", value: saved})
			return options
		}
		case "statsPeriods": return settings.statsPeriodOptions
		}
		return []
	}
	// A swatch's colour: the saved one, else the light default's (the rewrite's default theme).
	function swatchValue(row) {
		const saved = settings.values[row.key]
		return saved !== undefined && saved !== "" ? saved : Theme.fixedThemes.light[row.key] ?? row.fallback
	}
	// What it shows: its colour, or while the dynamic theme sets the colours (and the swatch is off), the window's
	// own (update_dynamic_swatches' previewSwatchColor).
	function swatchColor(row) {
		return settings.value(settings.dynamicThemeRow) && row.colorId !== undefined ? Theme[row.colorId]
			: settings.swatchValue(row)
	}
	// choose_color and choose_marker_color: the colour picker over the settings, titled with the row's label, from
	// the swatch's colour.
	property ColorPicker colorPicker: null
	function chooseColor(row) {
		if (settings.colorPicker !== null)
			return
		settings.colorPicker = colorPickerComponent.createObject(null, {
			appFrame: settings.appFrame,
			transientParent: settings.Window.window,
			title: row.label,
			initialColor: settings.swatchValue(row),
			row: row
		})
		settings.colorPicker.show()
	}
	Component {
		id: colorPickerComponent
		ColorPicker {
			property var row
			onPicked: (color) => settings.setSettingColor(row, color)
			onAccepted: settings.forgetColorPicker()
			onRejected: settings.forgetColorPicker()
		}
	}
	// Closing at quit can reject the picker again after it is forgotten: nothing is left to forget then.
	function forgetColorPicker() {
		if (settings.colorPicker === null)
			return
		settings.colorPicker.destroy()
		settings.colorPicker = null
	}
	// set_setting_color: a theme colour turns the dynamic theme off; a default theme (or no saved theme) is never
	// edited, a copy of it is (modify_default_theme), and a saved theme of the user's own takes the change (save's
	// selected['colors']). The marker's text colour is only kept.
	function setSettingColor(row, color) {
		const name = settings.colorName(color)
		if (!Object.values(Theme.colorKeys).includes(row.key)) {
			settings.setValue(row, name)
			return
		}
		const dynamic = settings.value(settings.dynamicThemeRow)
		if (name === settings.colorName(settings.swatchValue(row)) && !dynamic)
			return
		settings.chooseThemeSetting(settings.dynamicThemeRow, false)
		const chosen = settings.value(settings.rowOf("selected_color_theme"))
		if (chosen === "" || chosen.startsWith(Theme.defaultThemePrefix))
			settings.modifyDefaultTheme()
		settings.storeValue(row, name)
		settings.updateChosenTheme()
	}
	// QColor.name(): #rrggbb.
	function colorName(color) {
		return String(Qt.color(color)).slice(0, settings.colorNameLength).toLowerCase()
	}
	readonly property int colorNameLength: 7
	// The swatches' colours by key (the theme's colours as Python's buttons hold them).
	function swatchColors() {
		const colors = {}
		for (const role in Theme.colorKeys)
			colors[Theme.colorKeys[role]] = settings.colorName(settings.swatchValue(settings.rowOf(Theme.colorKeys[role])))
		return colors
	}
	// The user's own saved themes (the defaults are not stored), and keeping them.
	function storedThemes() {
		return Theme.savedThemes.filter(theme => !theme.id.startsWith(Theme.defaultThemePrefix))
			.map(theme => ({id: theme.id, name: theme.name, colors: Object.assign({}, theme.colors)}))
	}
	function writeThemes(themes) {
		appSettings.setValue("saved_color_themes", JSON.stringify(themes))
	}
	function newThemeId() {
		let id = ""
		while (id.length < settings.themeIdLength)
			id += Math.floor(Math.random() * settings.hexadecimal).toString(settings.hexadecimal)
		return id
	}
	// modify_default_theme: "Default <brightness> (modified)", with the colours shown before the change, chosen.
	function modifyDefaultTheme() {
		const brightness = settings.fixedBrightness()
		const defaultTheme = Theme.savedThemes.find(theme => theme.id === Theme.defaultThemePrefix + brightness)
		const themes = settings.storedThemes()
		const id = settings.newThemeId()
		themes.push({id: id, name: settings.uniqueThemeName(defaultTheme.name + " (modified)"),
			colors: settings.swatchColors()})
		settings.writeThemes(themes)
		settings.storeValue(settings.rowOf("selected_color_theme"), id)
	}
	// save: the chosen saved theme of the user's own takes the swatches' colours.
	function updateChosenTheme() {
		const chosen = settings.value(settings.rowOf("selected_color_theme"))
		const themes = settings.storedThemes()
		const theme = themes.find(saved => saved.id === chosen)
		if (theme === undefined)
			return
		theme.colors = settings.swatchColors()
		settings.writeThemes(themes)
	}
	// ---- The theme rows (theme_settings: update_brightness_options, show_default_theme, select_saved_theme,
	// select_fixed_brightness, save_current_theme) ----
	function rowOf(key) {
		return settings.settingRows.find(row => row.key === key)
	}
	// colors_brightness: dark when the background swatch is under half lightness.
	function colorsBrightness() {
		return Qt.color(settings.swatchValue(settings.rowOf(Theme.colorKeys.background))).hslLightness < 0.5 ? "dark"
			: "light"
	}
	// The brightness the fixed theme takes (fixed_brightness, else the colours'), off the dynamic theme.
	function fixedBrightness() {
		const mode = settings.value(settings.rowOf("artwork_theme_mode"))
		return !settings.value(settings.dynamicThemeRow) && mode !== "any" ? mode : settings.colorsBrightness()
	}
	// What a combo shows: off the dynamic theme the brightness is light or dark (the colours' while it is "any"),
	// and the saved themes show the default of that brightness while no saved theme is chosen.
	function comboValue(row) {
		if (row.optionsId === "statsPeriods")
			return settings.shownStatsPeriod
		if (row.key === "artwork_theme_mode" && !settings.value(settings.dynamicThemeRow)
				&& settings.value(row) === "any")
			return settings.colorsBrightness()
		if (row.key === "selected_color_theme") {
			const chosen = settings.value(row)
			return Theme.savedThemes.some(theme => theme.id === chosen) ? chosen
				: Theme.defaultThemePrefix + settings.fixedBrightness()
		}
		return settings.value(row)
	}
	function setColors(colors) {
		for (const role in Theme.colorKeys)
			settings.setValue(settings.rowOf(Theme.colorKeys[role]), colors[Theme.colorKeys[role]])
	}
	// The brightness the dynamic theme goes back to when it is turned on again (dynamic_brightness).
	property string dynamicBrightness: "any"
	// Hidden by OK, Cancel, Escape or the app closing: the place is kept for the next time (rememberPlace).
	onVisibleChanged: {
		if (settings.visible)
			settings.dynamicBrightness = settings.value(settings.dynamicThemeRow)
				? settings.value(settings.rowOf("artwork_theme_mode")) : "any"
		else if (settings.placeOpened) {
			settings.placeOpened = false
			settings.rememberPlace()
		}
	}
	// A choice in the theme rows, as the Python settings make it; false for any other row.
	function chooseThemeSetting(row, value) {
		const modeRow = settings.rowOf("artwork_theme_mode")
		if (row.key === "artwork_theme_enabled") {
			if (value === settings.value(row))
				return true
			if (!value)
				settings.dynamicBrightness = settings.value(modeRow)
			const shown = value ? settings.dynamicBrightness
				: settings.value(modeRow) === "any" ? settings.colorsBrightness() : settings.value(modeRow)
			settings.storeValue(row, value)
			settings.storeValue(modeRow, shown)
			return true
		}
		if (row.key === "artwork_theme_mode" && !settings.value(settings.dynamicThemeRow)) {
			// select_fixed_brightness: the default theme of that brightness, no saved theme chosen.
			if (value === settings.comboValue(row))
				return true
			settings.storeValue(row, value)
			settings.storeValue(settings.rowOf("selected_color_theme"), "")
			settings.setColors(Theme.fixedThemes[value])
			return true
		}
		if (row.key === "selected_color_theme") {
			const theme = Theme.savedThemes.find(saved => saved.id === value)
			if (theme === undefined)
				return false
			settings.setColors(theme.colors)
			settings.storeValue(settings.rowOf("artwork_theme_enabled"), false)
			settings.storeValue(modeRow, settings.colorsBrightness())
			settings.storeValue(row, value)
			return true
		}
		return false
	}
	// current_theme_saved: the colours shown now are a saved theme's.
	readonly property bool themeSaved: Theme.savedThemes.some(theme => Object.keys(Theme.colorKeys).every(role =>
		Qt.colorEqual(theme.colors[Theme.colorKeys[role]], Theme[role])))
	function actionText(row) {
		if (row.action === "saveTheme")
			return settings.themeSaved ? "Theme saved" : "Save"
		if (row.action === "clearStats")
			return settings.clearArmed ? "Click again to clear" : "Clear"
		if (row.action === "checkForUpdates" && settings.availableUpdate !== null)
			return "Install " + settings.availableUpdate.version
		return undefined
	}
	// theme_name_suggestion and unique_theme_name.
	function themeNameSuggestion() {
		return playback.album.title !== undefined ? playback.album.title : "Custom colors"
	}
	function uniqueThemeName(name) {
		const names = new Set(Theme.savedThemes.map(theme => theme.name))
		let candidate = name
		for (let suffix = 2; names.has(candidate); ++suffix)
			candidate = name + " (" + suffix + ")"
		return candidate
	}
	// save_current_theme (capture_color_theme): the colours shown now under a new name, kept at once (as Python
	// writes its theme files at once, whether the settings are then kept or not).
	readonly property int themeIdLength: 32
	readonly property int hexadecimal: 16
	function saveCurrentTheme() {
		const colors = {}
		for (const role in Theme.colorKeys)
			colors[Theme.colorKeys[role]] = String(Theme[role])
		const stored = settings.storedThemes()
		stored.push({id: settings.newThemeId(), name: settings.uniqueThemeName(settings.themeNameSuggestion()),
			colors: colors})
		settings.writeThemes(stored)
		settings.persistThemes()
	}
	// persisted_presets: the saved themes as last written for good (on opening, and by Save, which writes every
	// theme the settings hold then); Cancel goes back to them.
	property var persistedThemes: ({present: false, value: undefined})
	function persistThemes() {
		settings.persistedThemes = {present: appSettings.contains("saved_color_themes"),
			value: appSettings.value("saved_color_themes")}
	}
	function actionEnabled(action) {
		switch (action) {
		case "saveTheme": return !settings.themeSaved
		case "restartForScale": return settings.scalePending
		case "restartForFrame": return settings.framePending
		// The recap opens once there is something to show (show_recap).
		case "showRecap": return settings.statsSummary.plays > 0
		case "checkForUpdates": return !settings.updateBusy
		}
		return true
	}
	// add_update_check: the Updates row's note (the version, then what the check found) and its button (Install, once
	// there is a release to install).
	property string updateNote: ""
	property bool updateBusy: false
	property var availableUpdate: null
	function checkForUpdates() {
		settings.updateBusy = true
		if (settings.availableUpdate !== null) {
			settings.updateNote = "Downloading…"
			appUpdates.install(settings.availableUpdate)
		} else {
			settings.updateNote = "Checking…"
			appUpdates.check()
		}
	}
	Connections {
		target: appUpdates
		// show_update.
		function onFound(release) {
			settings.updateBusy = false
			if (release === null || !release.newer)
				settings.updateNote = "Version " + appUpdates.version + " is the latest."
			else if (appUpdates.canInstall) {
				settings.availableUpdate = release
				settings.updateNote = "Version " + release.version + " is available."
			} else
				settings.updateNote = "Version " + release.version + " is on GitHub. Pull it to update this source copy."
		}
		function onFailed(message) {
			settings.updateBusy = false
			settings.updateNote = "Could not update: " + message
		}
		function onProgress(percent) {
			settings.updateNote = "Downloading… " + percent + "%"
		}
		// finish_update: the app restarts into the new version; on Android the installer has it, and asks.
		function onInstalled() {
			if (Qt.platform.os === "android") {
				settings.updateBusy = false
				settings.updateNote = "Finish the update in the installer."
				return
			}
			settings.restartRequested = true
			settings.accept()
		}
	}
	// restart_for_scale: OK keeps every setting (they are saved as they change); the app restarts once the page has
	// closed (the holder sees restartRequested).
	property bool restartRequested: false
	function restartForScale() {
		settings.restartRequested = true
		settings.accept()
	}
	function runAction(action, row) {
		if (action === "chooseLibrary")
			settings.chooseLibrary()
		else if (action === "saveTheme")
			settings.saveCurrentTheme()
		else if (action === "restoreTab")
			settings.restoreTabDefaults(row.tab)
		else if (action === "restartForScale" || action === "restartForFrame")
			settings.restartForScale()
		else if (action === "clearStats")
			settings.clearStats()
		else if (action === "checkForUpdates")
			settings.checkForUpdates()
		else if (action === "firstTimeSetup")
			settings.firstRunRequested(settings.firstRunChoice())
		else if (action === "showRecap") {
			if (settings.statsSummary.plays > 0)
				settings.recapRequested(settings.statsSummary)
		}
		else
			console.log("settings: " + action + " is not ported yet")
	}

	// restore_defaults, for one tab (the user's design): its rows back to their defaults. The album size is left as
	// it is (the user's choice), and text scales without a row here are not touched (their rows are not ported).
	// The theme's colours go back to the system's fixed theme (restore_defaults: FIXED_THEMES[system_theme_choice()]);
	// with no system colour scheme, to the colours the rewrite shows when none are saved (Default light, Theme's
	// savedColors), where Python goes back to COLOR_SETTINGS' greys.
	function restoreTabDefaults(tabIndex) {
		let themeColorsShown = false
		const themeColorKeys = Object.values(Theme.colorKeys)
		for (const section of settings.tabs[tabIndex]?.sections ?? [])
			for (const row of section.rows) {
				if (row.kind === "swatch" && themeColorKeys.includes(row.key))
					themeColorsShown = true
				else if (row.resettable && (row.fallback !== undefined || settings.swatchDefault(row) !== undefined))
					settings.reset(row)
				// restore_defaults: show_default_theme, no saved theme chosen.
				else if (row.key === "selected_color_theme")
					settings.storeValue(row, "")
			}
		if (themeColorsShown)
			settings.setColors(Theme.fixedThemes[Theme.systemTheme() || settings.unsavedColorsBrightness])
	}
	readonly property string unsavedColorsBrightness: "light"

	Item {
		id: actionViewport
		x: settings.actionViewportLeft
		y: settings.actionsTop
		width: settings.actionViewportWidth
		height: settings.buttonHeight
		clip: actionPager.paging
	RaisedButton {
		id: backButton
		objectName: "back"
		visible: settings.backShown
		x: settings.actionX(0) - actionViewport.x
		width: settings.backWidth
		onActiveFocusChanged: if (activeFocus) settings.revealAction(0)
		height: settings.buttonHeight
		text: "Back"
		textSize: settings.buttonTextSize
		windowX: actionViewport.x + x
		viewWidth: settings.width
		onClicked: settings.showList()
	}
	RaisedButton {
		id: cancelButton
		objectName: "cancel"
		visible: settings.cancelShown
		readonly property int fittedSize: controls.fittedButtonTextSize(text, Theme.fontFamily, Theme.buttonFontSize,
			shapes.faceRect, false, Theme.interfaceBold)
		x: settings.actionX(settings.backShown ? 1 : 0) - actionViewport.x
		width: settings.cancelWidth
		onActiveFocusChanged: if (activeFocus) settings.revealAction(settings.backShown ? 1 : 0)
		height: settings.buttonHeight
		text: "Cancel"
		textSize: settings.buttonTextSize
		windowX: actionViewport.x + x
		viewWidth: settings.width
		onClicked: settings.reject()
	}
	RaisedButton {
		id: okButton
		objectName: "ok"
		readonly property int fittedSize: controls.fittedButtonTextSize(text, Theme.fontFamily, Theme.buttonFontSize,
			shapes.faceRect, false, Theme.interfaceBold)
		x: settings.actionX(settings.actionExtents.length - 1) - actionViewport.x
		width: settings.okWidth
		onActiveFocusChanged: if (activeFocus) settings.revealAction(settings.actionExtents.length - 1)
		height: settings.buttonHeight
		text: "OK"
		textSize: settings.buttonTextSize
		highlighted: true
		windowX: actionViewport.x + x
		viewWidth: settings.width
		onClicked: settings.accept()
	}
	}
	// OverflowControls' arrows: no focus, not lifted, the row's height, at its left (after the count label's room) and
	// right ends.
	TabScrollButton {
		objectName: "scrollControlsLeft"
		direction: -1
		takesFocus: false
		x: settings.contentLeft + settings.actionLeft
		y: settings.actionsTop
		width: settings.actionArrowWidth
		height: settings.buttonHeight
		shown: actionPager.leftArrow > 0
		accessibleName: "Scroll controls left"
		windowX: x
		viewWidth: settings.width
		onClicked: settings.scrollActions(-1)
	}
	TabScrollButton {
		objectName: "scrollControlsRight"
		direction: 1
		takesFocus: false
		x: settings.width - settings.contentRight - width
		y: settings.actionsTop
		width: settings.actionArrowWidth
		height: settings.buttonHeight
		shown: actionPager.rightArrow > 0
		accessibleName: "Scroll controls right"
		windowX: x
		viewWidth: settings.width
		onClicked: settings.scrollActions(1)
	}

	// choose_library: the folder picker, from the shown library (or the music folder).
	property FolderPicker picker: null
	function chooseLibrary() {
		if (settings.picker !== null)
			return
		settings.picker = pickerComponent.createObject(null, {
			appFrame: settings.appFrame,
			transientParent: settings.Window.window,
			startFolder: folderListing.pickerStart(settings.libraryFolder)
		})
		settings.picker.show()
	}
	Component {
		id: pickerComponent
		FolderPicker {
			onChosen: (folder) => {
				settings.libraryFolder = folder
				settings.libraryPreviewed(folder, folder)
			}
			onAccepted: settings.forgetPicker()
			onRejected: settings.forgetPicker()
		}
	}
	// Quitting with the picker open closes its window twice (two closing events, each a rejected), so it may already
	// be forgotten.
	function forgetPicker() {
		if (settings.picker === null)
			return
		settings.picker.destroy()
		settings.picker = null
	}
}
