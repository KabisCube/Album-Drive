import QtQuick
import QtQuick.Shapes

// The right-click menu (themes.ThemedMenu): a raised panel in the background colour a little darker, holding a
// search bar at its top (user's design: it searches only the part of the window the menu was opened on), on the
// album grid the album size and under it a "Sort order" row that opens its options in a panel at the side, each
// with a check box, the chosen one ticked (user's design: Python has them on the title bar, the sort order as a
// dropdown), and the
// menu's items below them, the hovered one underlined in the accent colour. Typing filters at once; Enter, Escape or
// a press outside closes the menu and the filter stays. A press outside goes no further. It fills its window, so
// the panel can be drawn over everything and the outside presses caught.
Item {
	id: menu
	visible: false
	anchors.fill: parent
	z: 1000000

	// themes: CONTROL_HEADROOM, BUTTON_SHADOW; ThemedMenu's style: the items 6 px inside the panel's face, each
	// item padded 8 px up and down and 14 px across (its text inset by that), in the button text font.
	readonly property int controlHeadroom: 12
	readonly property int buttonShadow: 9
	readonly property int faceInset: 6
	readonly property int itemPaddingY: 8
	readonly property int itemPaddingX: 14
	readonly property int textSize: Theme.buttonFontSize
	readonly property var metrics: controls.fontMetrics(Theme.fontFamily, menu.textSize, Theme.interfaceBold)
	readonly property int itemHeight: menu.metrics.height + 2 * menu.itemPaddingY
	// QMenu's item width past the text and its padding (Python's "Open in file manager" item is 212 px wide at 17 px,
	// measured with reference-app/dump_menu.py).
	readonly property int itemExtraWidth: 212 - 2 * menu.itemPaddingX
		- controls.textAdvance("Open in file manager", Theme.defaultFontFamily, 17)
	// The panel's colour (ThemedMenu.paintEvent: the background 110% darker) and its body's (paint_control).
	readonly property int panelDarkerPercent: 110
	readonly property int bodyDarkerPercent: 125
	// paint_underline: three pixels thick, its ends rounded faster than a groove (UNDERLINE_ROUNDNESS_SCALE).
	readonly property int underlineThickness: 3
	readonly property real underlineRoundness: 40 / 32
	readonly property int underlineBottomGap: 3
	// The search bar's gap to the items below it: the controls' gap (user's design).
	readonly property int searchGap: 8

	// What the menu searches: {text, apply(text)}; and its items: [{text, action(), enabled}].
	property var scope: null
	property var items: []
	// Whether the sort order and the album size show (the album grid's menu).
	property bool albumControls: false
	property int activeIndex: -1
	property point anchor: Qt.point(0, 0)

	// Every menu is at least as wide as Python's folder menu, so the search field has room in a menu with few items.
	readonly property int contentWidth: {
		let widest = controls.textAdvance(folderListing.fileManagerLabel(), Theme.fontFamily, menu.textSize, Theme.interfaceBold)
		for (const item of menu.items)
			widest = Math.max(widest, controls.textAdvance(item.text, Theme.fontFamily, menu.textSize, Theme.interfaceBold))
		let room = widest + 2 * menu.itemPaddingX + menu.itemExtraWidth
		// The sort order's row: its text, the arrow past it, and the padding at both ends.
		if (menu.albumControls)
			room = Math.max(room, 2 * menu.itemPaddingX + controls.textAdvance(menu.sortTitle, Theme.fontFamily,
				menu.textSize, Theme.interfaceBold) + menu.sortArrowGap + menu.sortArrowSize)
		return room
	}
	readonly property var searchSizes: (controls.revision, controls.searchBar())
	// The sort order's row: a menu row with the folder list's arrow (transport_icon 'play', 16 px, in a 32-unit
	// square) at its right end, the controls' gap from the text at least.
	readonly property string sortTitle: "Sort order"
	readonly property int sortArrowSize: 16
	readonly property int sortArrowUnits: 32
	readonly property int sortArrowGap: menu.searchGap
	readonly property var sortArrowPieces: controls.icon("play")
	// The sort options' check boxes (ChunkyCheckBox): the face as tall as the box (36 at the button scale, or the
	// font's height and 6), and the option's text past the box's room (42 at the scale), as the check box puts its
	// own text.
	readonly property int checkBoxBase: 36
	readonly property int checkTextRoom: 6
	readonly property int checkBoxRoom: 42
	readonly property int checkFaceHeight: Math.max(Theme.scaledButton(menu.checkBoxBase),
		controls.fontMetrics(Theme.fontFamily, Theme.mainFontSize, Theme.interfaceBold).height + menu.checkTextRoom)
	readonly property int optionTextLeft: Theme.scaledButton(menu.checkBoxRoom)
	// From the content's top: the search bar's face, then (on the album grid) the size slider's knob, the controls'
	// gap between them, and the sort order's row (user's order) the same gap below the knob; the items follow the
	// sort order's row at once, as rows of one menu, or the search bar's face the gap below.
	readonly property int zoomTop: menu.searchSizes.faceHeight + menu.searchGap
	readonly property int sortRowTop: menu.zoomTop + zoomSlider.handleHeight + menu.searchGap
	readonly property int optionPitch: menu.checkFaceHeight + menu.searchGap
	readonly property int itemsTop: menu.albumControls ? menu.sortRowTop + menu.itemHeight
		: menu.searchSizes.faceHeight + (menu.items.length > 0 ? menu.searchGap : 0)
	readonly property int contentHeight: menu.itemsTop + menu.items.length * menu.itemHeight
	// The panel's widget: the content inside the face, the face a headroom inside the widget's sides and top and a
	// shadow inside its paint rect (button_paint_rect).
	readonly property real panelWidth: menu.contentWidth + 2 * (menu.faceInset + menu.controlHeadroom)
	readonly property real panelHeight: menu.contentHeight + 2 * menu.faceInset + menu.controlHeadroom
		+ 2 * menu.buttonShadow
	// The on-screen keyboard's top in the menu. Qt's documentation puts Qt.inputMethod.keyboardRectangle in window
	// coordinates, but on Android they come in the screen's pixels, not the window's units (logged on the Pixel 7 in
	// portrait: y 1292 and height 972 while the window is 814 tall at 2.625 pixels a unit; the 136 px status bar above
	// the window, 1292 and 972 make the screen's 2400), so there it is divided by the pixel ratio first. The menu fills
	// its window, so its window place stays put. While the keyboard shows, the menu keeps above it, the controls' gap
	// clear of it: the search bar and the rows it filters are never typed into behind it (user-requested).
	// For Drive.qml: a keyboard's top in the window (NaN: the real keyboard's), as there is none on the desktop.
	property real forcedKeyboardTop: NaN
	readonly property bool keyboardShown: !isNaN(menu.forcedKeyboardTop)
		|| (Qt.inputMethod.visible && Qt.inputMethod.keyboardRectangle.height > 0)
	readonly property real keyboardPixelRatio: Qt.platform.os === "android" ? Screen.devicePixelRatio : 1
	// Android's own slide of the window for a focused field (adjustPan) is turned off once the keyboard shows over the
	// menu: slid up as well, the window put the app under the status bar. Qt picks the mode afresh each time it shows
	// the keyboard (QtInputDelegate.updateSoftInputMode: pan when the field is below its guess of the keyboard's top),
	// so this comes after its pick, and the other fields still get Qt's (KeyboardPan). Qt measures the keyboard by
	// the part of the window left showing, which no longer shrinks once nothing slides (logged: 126 px tall, the
	// navigation bar's band), so the menu keeps the keyboard as Qt measured it before (y 1292, 972 tall on the Pixel 7,
	// the same in every try) until the keyboard or the menu goes.
	readonly property bool keyboardOverMenu: menu.visible && menu.keyboardShown
	readonly property bool keyboardHeld: Qt.platform.os === "android"
	property rect heldKeyboard: Qt.rect(0, 0, 0, 0)
	onKeyboardOverMenuChanged: {
		if (!menu.keyboardOverMenu || !menu.keyboardHeld)
			return
		menu.heldKeyboard = Qt.inputMethod.keyboardRectangle
		keyboardPan.setWindowPans(false)
	}
	readonly property rect keyboardRect: menu.keyboardOverMenu && menu.keyboardHeld ? menu.heldKeyboard
		: Qt.inputMethod.keyboardRectangle
	readonly property real keyboardWindowTop: !isNaN(menu.forcedKeyboardTop) ? menu.forcedKeyboardTop
		: menu.keyboardRect.y / menu.keyboardPixelRatio
	readonly property real keyboardTop: menu.keyboardWindowTop - menu.mapToItem(null, 0, 0).y
	readonly property real roomBottom: menu.keyboardShown
		? Math.max(0, Math.min(menu.height, menu.keyboardTop - menu.searchGap)) : menu.height
	// What shows of it: no taller than its room (the rows below the search bar then scroll, MenuScroll).
	readonly property real shownPanelHeight: Math.min(menu.panelHeight, menu.roomBottom)
	// QMenu.popup: its top left at the point, or left of it and above it where the window has no room.
	readonly property real panelX: Math.max(0, menu.anchor.x + menu.panelWidth <= menu.width ? menu.anchor.x
		: menu.anchor.x - menu.panelWidth)
	// Its bottom never past the room (a press under the keyboard puts it just above the keyboard).
	readonly property real panelY: Math.max(0, Math.min(menu.roomBottom - menu.shownPanelHeight,
		menu.anchor.y + menu.shownPanelHeight <= menu.roomBottom ? menu.anchor.y : menu.anchor.y - menu.shownPanelHeight))

	// Android's search (the user's design, 2026-12-26): once the search takes the focus (the keyboard coming up), the
	// panel goes and the search bar glides to the top of the window, its face as wide as the part of the window it
	// searches (scope.area(), in the window's content), and the window's content moves up (contentShift, which Main applies and this menu takes back off
	// itself) until that part's bottom meets the keyboard, but never so far that its top passes under the bar: what
	// a list shows first after filtering (its top) stays in sight even where the keyboard leaves little room
	// (a phone in landscape). Desktop probes get it with --touch-layout.
	readonly property bool liftsSearch: Qt.platform.os === "android" || touchLayoutForced
	property bool searchLifted: false
	property real liftMix: menu.searchLifted ? 1 : 0
	Behavior on liftMix {
		NumberAnimation { duration: searchBar.unrollMs; easing.type: Easing.OutCubic }
	}
	readonly property rect searchArea: {
		menu.width; menu.height; menu.searchLifted
		return menu.scope !== null && menu.scope.area !== undefined ? menu.scope.area() : Qt.rect(0, 0, menu.width, menu.height)
	}
	// The lifted bar's face: the controls' gap below the window's top.
	readonly property real liftedFaceTop: menu.searchGap
	readonly property real liftedFaceBottom: menu.liftedFaceTop + menu.searchSizes.faceHeight
	readonly property real liftedShift: Math.max(0, Math.min(
		menu.searchArea.y + menu.searchArea.height - menu.roomBottom,
		menu.searchArea.y - menu.liftedFaceBottom - menu.searchGap))
	// A press beside the lifted search closes it and goes on to what is under it (a track, an album, a folder): the
	// content stays where it is until that finger lifts, so the press lands where it was aimed, then glides back.
	property real heldShift: 0
	property real contentShift: menu.visible && menu.searchLifted ? menu.liftedShift
		: TouchPress.fingerDown ? menu.heldShift : 0
	Connections {
		target: TouchPress
		function onFingerDownChanged() {
			if (!TouchPress.fingerDown)
				menu.heldShift = 0
		}
	}
	Behavior on contentShift {
		NumberAnimation { duration: searchBar.unrollMs; easing.type: Easing.OutCubic }
	}
	transform: Translate { y: menu.contentShift }
	// How much of the searched part's top the lifted bar covers, with the controls' gap below it (the album grid's
	// first row, which starts at the window's top): its holder keeps its first row out from under the bar.
	readonly property real liftedCover: menu.liftMix * Math.max(0,
		menu.liftedFaceBottom + menu.searchGap - (menu.searchArea.y - menu.contentShift))

	signal closed()
	// For Drive.qml.
	property alias searchText: searchBar.text
	readonly property alias panelItem: panel
	readonly property alias searchBarItem: searchBar
	// For the window: whether the size slider is held (change_album_size).
	readonly property bool zoomDragging: zoomSlider.dragging

	// The sort modes in the Python app's order (PlayerWindow's sort_albums items), and the album_scale range.
	readonly property var sortOptions: [{label: "Alphabetical", mode: "alphabetical"}, {label: "Oldest", mode: "oldest"},
		{label: "Newest", mode: "newest"}, {label: "Custom", mode: "custom"}]
	// QSlider's height, as the header's size slider had.
	readonly property int sliderHeight: 48
	readonly property int smallestScale: 50
	readonly property int largestScale: 150
	// Tab and Backtab stay in the menu while it is open (as in the settings), and the page that held them before
	// gets them back.
	property Item trapBefore: null

	// The sort options' panel at the side: open while the pointer is on the sort order's row or the panel, until it
	// goes to another of the menu's rows, or by key from the row (Left or Escape in it goes back to the row).
	property bool sortMenuOpen: false
	property int sortHoverIndex: -1
	// Its content: the options' rows, each a check box's face apart, the text past the box, the items' padding after.
	readonly property int sortMenuContentWidth: {
		let widest = 0
		for (const option of menu.sortOptions)
			widest = Math.max(widest, controls.textAdvance(option.label, Theme.fontFamily, menu.textSize, Theme.interfaceBold))
		return menu.optionTextLeft + widest + menu.itemPaddingX
	}
	readonly property int sortMenuContentHeight: menu.sortOptions.length * menu.optionPitch - menu.searchGap
	function openSortMenu(byKeys) {
		menu.sortMenuOpen = true
		menu.activeIndex = -1
		if (!byKeys)
			return
		const chosen = Math.max(0, menu.sortOptions.findIndex(option => option.mode === appSettings.albumSort))
		KeyboardFocus.byKeys = true
		sortOptionRows.itemAt(chosen).box.forceActiveFocus(Qt.TabFocusReason)
	}
	// Closing it from inside gives the focus back to the sort order's row.
	function closeSortMenu() {
		if (!menu.sortMenuOpen)
			return
		let focusInside = false
		for (let index = 0; index < sortOptionRows.count; ++index)
			focusInside = focusInside || sortOptionRows.itemAt(index).box.activeFocus
		menu.sortMenuOpen = false
		menu.sortHoverIndex = -1
		if (focusInside)
			sortRow.forceActiveFocus(Qt.TabFocusReason)
	}
	// Choosing an option sorts the albums and closes the menu, as a menu's item does.
	function chooseSort(mode) {
		appSettings.albumSort = mode
		menu.close()
	}

	// Opens at point (in the window) on the scope, with the items.
	function openAt(point, scope, items, albumControls) {
		menu.anchor = point
		menu.scope = scope
		menu.items = items
		menu.albumControls = albumControls === true
		menu.trapBefore = KeyboardFocus.trap
		KeyboardFocus.trap = panel
		menu.activeIndex = -1
		menu.sortMenuOpen = false
		menu.sortHoverIndex = -1
		menu.searchLifted = false
		searchBar.text = scope !== null ? scope.text : ""
		rowsScroll.scrollTo(0)
		sortScroll.scrollTo(0)
		menu.visible = true
		// On Android a focused field brings up the keyboard over the menu; there the search takes the focus once
		// tapped.
		if (Qt.platform.os !== "android") {
			searchBar.field.forceActiveFocus()
			searchBar.field.selectAll()
		}
	}
	// Android's Back closes the menu, as it closes Python's QMenu popup.
	Shortcut {
		sequences: ["Back"]
		enabled: menu.visible
		onActivated: menu.close()
	}
	function close() {
		if (!menu.visible)
			return
		// Held only for the finger whose press closed it, and dropped when that finger lifts (it came back with the
		// next press otherwise: the user's report).
		menu.heldShift = TouchPress.fingerDown ? menu.contentShift : 0
		menu.visible = false
		menu.searchLifted = false
		menu.sortMenuOpen = false
		menu.sortHoverIndex = -1
		searchBar.field.focus = false
		sortRow.focus = false
		for (let index = 0; index < sortOptionRows.count; ++index)
			sortOptionRows.itemAt(index).box.focus = false
		zoomSlider.focus = false
		KeyboardFocus.trap = menu.trapBefore
		menu.trapBefore = null
		menu.closed()
	}
	function trigger(index) {
		const item = menu.items[index]
		menu.close()
		if (item !== undefined && item.enabled !== false)
			item.action()
	}
	// The arrows (the user's design, 2026-12-19): Up and Down go through the menu's rows in order, the search bar,
	// the album size slider and the sort order's row (the album menu's), then the items, round from the last to the
	// first as QMenu goes round its items. On an item the search bar keeps the focus, so typing still searches; the
	// item is the active one (underlined), which Enter triggers.
	function rowKeys() {
		const keys = ["search"]
		if (menu.albumControls)
			keys.push("zoom", "sort")
		for (let index = 0; index < menu.items.length; ++index)
			keys.push(index)
		return keys
	}
	function currentRowKey() {
		if (zoomSlider.activeFocus)
			return "zoom"
		if (sortRow.activeFocus)
			return "sort"
		return menu.activeIndex >= 0 ? menu.activeIndex : "search"
	}
	function moveActive(step) {
		const keys = menu.rowKeys()
		const current = keys.indexOf(menu.currentRowKey())
		const next = keys[(Math.max(0, current) + step + keys.length) % keys.length]
		KeyboardFocus.byKeys = true
		menu.activeIndex = typeof next === "number" ? next : -1
		const shown = next === "zoom" ? zoomSlider : next === "sort" ? sortRow
			: typeof next === "number" ? itemRows.itemAt(next) : null
		if (shown !== null)
			rowsScroll.reveal(shown.y, shown.y + shown.height)
		if (next === "zoom")
			zoomSlider.forceActiveFocus(Qt.TabFocusReason)
		else if (next === "sort")
			sortRow.forceActiveFocus(Qt.TabFocusReason)
		else
			searchBar.field.forceActiveFocus(Qt.TabFocusReason)
	}
	function stepRowsByArrow(event) {
		if (event.key !== Qt.Key_Up && event.key !== Qt.Key_Down)
			return
		event.accepted = true
		menu.moveActive(event.key === Qt.Key_Up ? -1 : 1)
	}

	MouseArea {
		anchors.fill: parent
		acceptedButtons: Qt.AllButtons
		onPressed: (mouse) => {
			// Beside the lifted search the press goes on to what is under it (the results).
			if (menu.searchLifted)
				mouse.accepted = false
			menu.close()
		}
	}

	Item {
		id: panel
		x: menu.panelX
		y: menu.panelY
		width: menu.panelWidth
		height: menu.shownPanelHeight
		// Its place read first, so the lean follows the panel moving (mapToItem alone does not ask again).
		readonly property var shapes: (controls.revision, panel.x, controls.button(panel.mapToItem(null, 0, 0).x, panel.width, panel.height,
			Window.width, false, false, 0))
		readonly property rect face: panel.shapes.faceRect
		readonly property color fill: controls.darker(Theme.background, menu.panelDarkerPercent)
		readonly property real contentLeft: panel.face.x + menu.faceInset
		readonly property real contentTop: panel.face.y + menu.faceInset

		// The panel takes its own presses, so they don't close it.
		MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; enabled: !menu.searchLifted }

		// The panel itself fades as the search lifts out of it.
		readonly property real partsOpacity: 1 - menu.liftMix
		FilledPath { pathData: panel.shapes.shadow; fill: controls.shadowColor(Theme.background); opacity: panel.partsOpacity }
		FilledPath { pathData: panel.shapes.body; fill: controls.darker(panel.fill, menu.bodyDarkerPercent); opacity: panel.partsOpacity }
		FilledPath { pathData: panel.shapes.face; fill: panel.fill; opacity: panel.partsOpacity }

		SearchBar {
			id: searchBar
			alwaysOpen: true
			readonly property real restingFaceTop: menu.buttonShadow + menu.controlHeadroom
			// In the panel, or lifted (in the panel's coordinates): its face over the searched part's width.
			readonly property real restingX: panel.contentLeft - menu.controlHeadroom
			readonly property real restingY: panel.contentTop - searchBar.restingFaceTop
			readonly property real restingWidth: menu.contentWidth + 2 * menu.controlHeadroom
			readonly property real liftedX: menu.searchArea.x - menu.controlHeadroom - panel.x
			readonly property real liftedY: menu.liftedFaceTop - searchBar.face.y - panel.y
			readonly property real liftedWidth: menu.searchArea.width + 2 * menu.controlHeadroom
			x: searchBar.restingX + (searchBar.liftedX - searchBar.restingX) * menu.liftMix
			y: searchBar.restingY + (searchBar.liftedY - searchBar.restingY) * menu.liftMix
			width: searchBar.restingWidth + (searchBar.liftedWidth - searchBar.restingWidth) * menu.liftMix
			height: implicitHeight
			windowX: (panel.x, searchBar.x, panel.mapToItem(null, 0, 0).x + searchBar.x)
			viewWidth: panel.Window.width
			onShownTextChanged: {
				if (!menu.visible)
					return
				if (menu.scope !== null)
					menu.scope.apply(searchBar.shownText)
			}
			// It lifts as soon as it takes the focus, as the keyboard comes up, so the eye finds it once (the user's
			// request: lifting on the first letter moved it after it had been found).
			Connections {
				target: searchBar.field
				function onActiveFocusChanged() {
					if (searchBar.field.activeFocus && menu.visible && menu.liftsSearch && !menu.searchLifted) {
						menu.closeSortMenu()
						menu.activeIndex = -1
						menu.searchLifted = true
					}
				}
			}
			// Lifted, the items are gone: Enter keeps the filter and closes.
			onAccepted: menu.activeIndex >= 0 && !menu.searchLifted ? menu.trigger(menu.activeIndex) : menu.close()
			onEscaped: menu.close()
			onStepped: (step) => menu.moveActive(step)
			HoverHandler { onHoveredChanged: if (hovered) menu.closeSortMenu() }
		}

		// The rows below the search bar: the album size, the sort order and the items, scrolled where the window is
		// too short for them all.
		MenuScroll {
			id: rowsScroll
			objectName: "menuRows"
			opacity: panel.partsOpacity
			visible: !menu.searchLifted || menu.liftMix < 1
			enabled: !menu.searchLifted
			readonly property real faceBottom: panel.face.y + panel.face.height - menu.faceInset
			originY: panel.contentTop + menu.searchSizes.faceHeight
			y: rowsScroll.originY
			width: panel.width
			height: Math.max(0, rowsScroll.faceBottom - rowsScroll.originY)
			contentHeight: panel.contentTop + menu.contentHeight - rowsScroll.originY
			color: panel.fill

			// The album size: the scale icon, then the slider, its groove ending where the faces above end.
			AlbumScaleIcon {
				id: zoomIcon
				visible: menu.albumControls
				x: panel.contentLeft
				y: panel.contentTop + menu.zoomTop + Math.floor((zoomSlider.handleHeight - height) / 2)
			}
			VolumeSlider {
				id: zoomSlider
				objectName: "menuZoom"
				visible: menu.albumControls
				readonly property int iconStep: Math.round(zoomIcon.inkRight + menu.searchGap - zoomSlider.headroom)
				x: panel.contentLeft + iconStep
				y: panel.contentTop + menu.zoomTop - Math.floor((height - zoomSlider.handleHeight) / 2)
				width: menu.contentWidth - iconStep + zoomSlider.headroom
				height: menu.sliderHeight
				windowX: panel.mapToItem(null, 0, 0).x + x
				viewWidth: panel.Window.width
				minimum: menu.smallestScale
				maximum: menu.largestScale
				value: appSettings.albumScale
				onMoved: (value) => appSettings.albumScale = value
				// Space, Return or Enter to change it with the arrows (the user's design); Up and Down step the rows.
				editToChange: true
				navigate: (event) => menu.stepRowsByArrow(event)
				// Keys' Escape handler runs before the slider's own keys: while it is being changed, Escape is passed on
				// to end the change (VolumeSlider), and only otherwise closes the menu.
				Keys.onEscapePressed: (event) => {
					if (zoomSlider.editing)
						event.accepted = false
					else
						menu.close()
				}
				HoverHandler { onHoveredChanged: if (hovered) menu.closeSortMenu() }
			}
			// The album size's tooltips (AlbumSizeIcon, change_album_size), moved here with the slider.
			ToolTipArea {
				target: zoomIcon
				text: "Change album size"
			}
			ToolTipArea {
				target: zoomSlider
				text: "Album size: " + zoomSlider.value + "%"
			}

			// The sort order's row: its text, and the arrow at its right end; underlined as the menu's active row while its
			// options show, or as a control holding the keyboard focus. Right, Return, Enter or Space opens the options
			// with the chosen one's box holding the focus.
			Item {
				id: sortRow
				objectName: "sortRow"
				visible: menu.albumControls
				activeFocusOnTab: menu.albumControls
				x: panel.contentLeft
				y: panel.contentTop + menu.sortRowTop
				width: menu.contentWidth
				height: menu.itemHeight
				readonly property int textRoom: sortRow.width - 2 * menu.itemPaddingX - menu.sortArrowGap - menu.sortArrowSize
				Keys.onPressed: (event) => {
					if (event.key === Qt.Key_Right || event.key === Qt.Key_Return || event.key === Qt.Key_Enter
							|| event.key === Qt.Key_Space) {
						menu.openSortMenu(true)
						event.accepted = true
					} else if (event.key === Qt.Key_Escape) {
						menu.close()
						event.accepted = true
					} else {
						menu.stepRowsByArrow(event)
					}
				}
				Text {
					id: sortRowText
					x: menu.itemPaddingX
					y: Math.floor((sortRow.height - menu.metrics.height) / 2) + menu.metrics.ascent - baselineOffset
					width: sortRow.textRoom
					elide: Text.ElideRight
					text: menu.sortTitle
					color: Theme.text
					font.family: Theme.fontFamily
					font.pixelSize: menu.textSize
					font.bold: Theme.interfaceBold
				}
				// The underline, as the items' active one.
				Rectangle {
					visible: menu.sortMenuOpen || KeyboardFocus.shows(sortRow)
					readonly property int rectBottom: sortRow.height - 1
					readonly property int rectCenter: Math.floor(rectBottom / 2)
					readonly property real lineY: Math.min(rectBottom - menu.underlineBottomGap,
						rectCenter + menu.metrics.height / 2 + 1)
					x: menu.itemPaddingX
					y: controls.pythonRound(lineY - menu.underlineThickness / 2)
					width: Math.min(sortRow.textRoom, controls.textAdvance(menu.sortTitle, Theme.fontFamily, menu.textSize, Theme.interfaceBold))
					height: menu.underlineThickness
					radius: (controls.revision, controls.grooveRadius(width, height, menu.underlineRoundness))
					color: Theme.accent
				}
				// The arrow, centred on the row's middle at its right end inside the padding.
				Item {
					x: sortRow.width - menu.itemPaddingX - menu.sortArrowSize
					y: Math.round((sortRow.height - menu.sortArrowSize) / 2)
					width: menu.sortArrowSize
					height: menu.sortArrowSize
					Item {
						width: menu.sortArrowUnits
						height: menu.sortArrowUnits
						transform: Scale {
							xScale: menu.sortArrowSize / menu.sortArrowUnits
							yScale: menu.sortArrowSize / menu.sortArrowUnits
						}
						Repeater {
							model: menu.sortArrowPieces
							delegate: Shape {
								id: arrowPiece
								required property var modelData
								preferredRendererType: Shape.CurveRenderer
								ShapePath {
									fillColor: arrowPiece.modelData.filled ? Theme.text : "transparent"
									fillRule: arrowPiece.modelData.fillRule
									strokeColor: arrowPiece.modelData.strokeWidth > 0 ? Theme.text : "transparent"
									strokeWidth: arrowPiece.modelData.strokeWidth
									capStyle: ShapePath.RoundCap
									joinStyle: ShapePath.RoundJoin
									PathSvg { path: arrowPiece.modelData.svg }
								}
							}
						}
					}
				}
				MouseArea {
					anchors.fill: parent
					hoverEnabled: true
					onEntered: menu.openSortMenu(false)
					onPressed: KeyboardFocus.press(sortRow)
					onClicked: menu.openSortMenu(false)
				}
			}
			Repeater {
				id: itemRows
				model: menu.items
				delegate: Item {
					id: row
					required property var modelData
					required property int index
					readonly property bool enabledItem: row.modelData.enabled !== false
					x: panel.contentLeft
					y: panel.contentTop + menu.itemsTop + row.index * menu.itemHeight
					width: menu.contentWidth
					height: menu.itemHeight
					// ThemedMenu.paintEvent: the text in the item's rect less its padding across, its line centred.
					readonly property int textLeft: menu.itemPaddingX
					readonly property int textRoom: row.width - 2 * menu.itemPaddingX
					Text {
						x: row.textLeft
						y: Math.floor((row.height - menu.metrics.height) / 2) + menu.metrics.ascent - baselineOffset
						width: row.textRoom
						elide: Text.ElideRight
						text: row.modelData.text
						color: row.enabledItem ? Theme.text : controls.darker(Theme.text, 120)
						font.family: Theme.fontFamily
						font.pixelSize: menu.textSize
						font.bold: Theme.interfaceBold
					}
					// The active item's underline: as wide as its text, at most min(the rect's bottom - 3, its middle
					// + half a line + 1).
					Rectangle {
						visible: menu.activeIndex === row.index && row.enabledItem
						readonly property int rectBottom: row.height - 1
						readonly property int rectCenter: Math.floor(rectBottom / 2)
						readonly property real lineY: Math.min(rectBottom - menu.underlineBottomGap,
							rectCenter + menu.metrics.height / 2 + 1)
						x: row.textLeft
						y: controls.pythonRound(lineY - menu.underlineThickness / 2)
						width: Math.min(row.textRoom, controls.textAdvance(row.modelData.text, Theme.fontFamily, menu.textSize, Theme.interfaceBold))
						height: menu.underlineThickness
						radius: (controls.revision, controls.grooveRadius(width, height, menu.underlineRoundness))
						color: Theme.accent
					}
					MouseArea {
						anchors.fill: parent
						hoverEnabled: true
						onEntered: { menu.closeSortMenu(); menu.activeIndex = row.index }
						onExited: if (menu.activeIndex === row.index) menu.activeIndex = -1
						onClicked: menu.trigger(row.index)
					}
				}
			}
		}
		// The sort options' panel, a raised panel like the menu's beside it: its face the controls' gap past the
		// menu's face, on the right where the window has room, else on the left; its first option level with the
		// sort order's row's text, moved up where the window has no room below.
		Item {
			id: sortPanel
			objectName: "sortPanel"
			visible: menu.albumControls && menu.sortMenuOpen
			// Over the menu's own rows and controls where it overlaps them (a narrow window).
			z: 1
			readonly property real faceWidth: menu.sortMenuContentWidth + 2 * menu.faceInset
			readonly property real restingFaceLeft: menu.controlHeadroom
			readonly property real menuFaceRight: menu.controlHeadroom + menu.contentWidth + 2 * menu.faceInset
			readonly property real rightX: sortPanel.menuFaceRight + menu.sortArrowGap - sortPanel.restingFaceLeft
			readonly property real leftX: sortPanel.restingFaceLeft - menu.sortArrowGap - sortPanel.faceWidth
				- sortPanel.restingFaceLeft
			readonly property bool roomRight: panel.x + sortPanel.rightX + sortPanel.width <= menu.width
			// The first option's text on the sort order's text's line: each line centred in its row (the menu's row,
			// the option's check box face), so the two baselines sit those centring gaps below the row tops.
			readonly property real levelY: sortRow.y - rowsScroll.position + Math.floor((menu.itemHeight - menu.metrics.height) / 2)
				- (sortPanel.face.y + menu.faceInset + Math.floor((menu.checkFaceHeight - menu.metrics.height) / 2))
			x: sortPanel.roomRight ? sortPanel.rightX : Math.max(-panel.x, sortPanel.leftX)
			y: Math.max(-panel.y, Math.min(sortPanel.levelY, menu.roomBottom - panel.y - sortPanel.height))
			width: menu.sortMenuContentWidth + 2 * (menu.faceInset + menu.controlHeadroom)
			// No taller than the menu's room, as the menu: its options then scroll.
			height: Math.min(menu.roomBottom,
				menu.sortMenuContentHeight + 2 * menu.faceInset + menu.controlHeadroom + 2 * menu.buttonShadow)
			readonly property var shapes: (controls.revision, panel.x, sortPanel.x, controls.button(sortPanel.mapToItem(null, 0, 0).x,
				sortPanel.width, sortPanel.height, Window.width, false, false, 0))
			readonly property rect face: sortPanel.shapes.faceRect
			readonly property real contentLeft: sortPanel.face.x + menu.faceInset
			readonly property real contentTop: sortPanel.face.y + menu.faceInset

			// The panel takes its own presses and keeps its options showing.
			MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; hoverEnabled: true }

			FilledPath { pathData: sortPanel.shapes.shadow; fill: controls.shadowColor(Theme.background) }
			FilledPath { pathData: sortPanel.shapes.body; fill: controls.darker(panel.fill, menu.bodyDarkerPercent) }
			FilledPath { pathData: sortPanel.shapes.face; fill: panel.fill }

			// The options, on the face; scrolled where the window is too short for them all.
			MenuScroll {
				id: sortScroll
				objectName: "sortRows"
				originY: sortPanel.face.y
				y: sortScroll.originY
				width: sortPanel.width
				height: sortPanel.face.height
				contentHeight: menu.sortMenuContentHeight + 2 * menu.faceInset
				color: panel.fill

				// Each option with its check box, the chosen one ticked; a press on the box or the option's text, or Space
				// or Return on the box, chooses it. Up and Down go between the boxes.
				Repeater {
					id: sortOptionRows
					model: menu.albumControls ? menu.sortOptions : []
					delegate: Item {
						id: option
						required property var modelData
						required property int index
						objectName: "sortOption-" + option.modelData.mode
						readonly property bool chosen: appSettings.albumSort === option.modelData.mode
						property alias box: optionBox
						x: sortPanel.contentLeft - menu.controlHeadroom
						y: sortPanel.contentTop + option.index * menu.optionPitch - menu.controlHeadroom
						width: menu.sortMenuContentWidth + 2 * menu.controlHeadroom
						height: optionBox.height
						function choose() { menu.chooseSort(option.modelData.mode) }
						function step(offset) {
							const next = sortOptionRows.itemAt((option.index + offset + sortOptionRows.count) % sortOptionRows.count)
							KeyboardFocus.byKeys = true
							next.box.forceActiveFocus(Qt.TabFocusReason)
							sortScroll.reveal(next.y, next.y + next.height)
						}
						MouseArea {
							anchors.fill: parent
							hoverEnabled: true
							onEntered: menu.sortHoverIndex = option.index
							onExited: if (menu.sortHoverIndex === option.index) menu.sortHoverIndex = -1
							onPressed: KeyboardFocus.press(optionBox)
							onClicked: option.choose()
						}
						ChunkyCheckBox {
							id: optionBox
							objectName: "sortBox-" + option.modelData.mode
							width: implicitWidth
							height: menu.checkFaceHeight + menu.controlHeadroom + menu.buttonShadow
							checked: option.chosen
							windowX: sortPanel.mapToItem(null, 0, 0).x + option.x
							viewWidth: sortPanel.Window.width
							onToggled: option.choose()
							Keys.onUpPressed: option.step(-1)
							Keys.onDownPressed: option.step(1)
							Keys.onLeftPressed: menu.closeSortMenu()
							Keys.onEscapePressed: menu.closeSortMenu()
							Keys.onReturnPressed: option.choose()
							Keys.onEnterPressed: option.choose()
						}
						Text {
							id: optionText
							x: menu.controlHeadroom + menu.optionTextLeft
							y: menu.controlHeadroom + Math.floor((menu.checkFaceHeight - menu.metrics.height) / 2)
								+ menu.metrics.ascent - baselineOffset
							width: Math.max(0, menu.sortMenuContentWidth - menu.optionTextLeft)
							elide: Text.ElideRight
							text: option.modelData.label
							color: Theme.text
							font.family: Theme.fontFamily
							font.pixelSize: menu.textSize
							font.bold: Theme.interfaceBold
						}
						// The hovered option's underline, as the menu's active item's, under its text.
						Rectangle {
							visible: menu.sortHoverIndex === option.index
							readonly property real lineBottom: optionText.y + optionText.baselineOffset + menu.metrics.descent
							x: optionText.x
							y: controls.pythonRound(lineBottom + 1 - menu.underlineThickness / 2)
							width: Math.min(optionText.width, controls.textAdvance(option.modelData.label, Theme.fontFamily,
								menu.textSize, Theme.interfaceBold))
							height: menu.underlineThickness
							radius: (controls.revision, controls.grooveRadius(width, height, menu.underlineRoundness))
							color: Theme.accent
						}
					}
				}
			}
		}
	}
}
