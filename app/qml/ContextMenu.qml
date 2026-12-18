import QtQuick

// The right-click menu (themes.ThemedMenu): a raised panel in the background colour a little darker, holding a
// search bar at its top (user's design: it searches only the part of the window the menu was opened on) and the
// menu's items below it, the hovered one underlined in the accent colour. Typing filters at once; Enter, Escape or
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
	readonly property var metrics: controls.fontMetrics(Theme.fontFamily, menu.textSize)
	readonly property int itemHeight: menu.metrics.height + 2 * menu.itemPaddingY
	// QMenu's item width past the text and its padding (Python's "Open in file manager" item is 212 px wide at 17 px,
	// measured with reference-app/dump_menu.py).
	readonly property int itemExtraWidth: 212 - 2 * menu.itemPaddingX
		- controls.textAdvance("Open in file manager", Theme.fontFamily, 17)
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
	property int activeIndex: -1
	property point anchor: Qt.point(0, 0)

	// Every menu is at least as wide as Python's folder menu, so the search field has room in a menu with few items.
	readonly property int contentWidth: {
		let widest = controls.textAdvance(folderListing.fileManagerLabel(), Theme.fontFamily, menu.textSize)
		for (const item of menu.items)
			widest = Math.max(widest, controls.textAdvance(item.text, Theme.fontFamily, menu.textSize))
		return widest + 2 * menu.itemPaddingX + menu.itemExtraWidth
	}
	readonly property var searchSizes: (controls.revision, controls.searchBar())
	readonly property int itemsTop: menu.searchSizes.faceHeight + (menu.items.length > 0 ? menu.searchGap : 0)
	readonly property int contentHeight: menu.itemsTop + menu.items.length * menu.itemHeight
	// The panel's widget: the content inside the face, the face a headroom inside the widget's sides and top and a
	// shadow inside its paint rect (button_paint_rect).
	readonly property real panelWidth: menu.contentWidth + 2 * (menu.faceInset + menu.controlHeadroom)
	readonly property real panelHeight: menu.contentHeight + 2 * menu.faceInset + menu.controlHeadroom
		+ 2 * menu.buttonShadow
	// QMenu.popup: its top left at the point, or left of it and above it where the window has no room.
	readonly property real panelX: Math.max(0, menu.anchor.x + menu.panelWidth <= menu.width ? menu.anchor.x
		: menu.anchor.x - menu.panelWidth)
	readonly property real panelY: Math.max(0, menu.anchor.y + menu.panelHeight <= menu.height ? menu.anchor.y
		: menu.anchor.y - menu.panelHeight)

	signal closed()
	// For Drive.qml.
	property alias searchText: searchBar.text
	readonly property alias panelItem: panel

	// Opens at point (in the window) on the scope, with the items.
	function openAt(point, scope, items) {
		menu.anchor = point
		menu.scope = scope
		menu.items = items
		menu.activeIndex = -1
		searchBar.text = scope !== null ? scope.text : ""
		menu.visible = true
		searchBar.field.forceActiveFocus()
		searchBar.field.selectAll()
	}
	function close() {
		if (!menu.visible)
			return
		menu.visible = false
		searchBar.field.focus = false
		menu.closed()
	}
	function trigger(index) {
		const item = menu.items[index]
		menu.close()
		if (item !== undefined && item.enabled !== false)
			item.action()
	}
	function moveActive(step) {
		const count = menu.items.length
		if (count === 0)
			return
		menu.activeIndex = menu.activeIndex < 0 ? (step > 0 ? 0 : count - 1)
			: (menu.activeIndex + step + count) % count
	}

	MouseArea {
		anchors.fill: parent
		acceptedButtons: Qt.AllButtons
		onPressed: menu.close()
	}

	Item {
		id: panel
		x: menu.panelX
		y: menu.panelY
		width: menu.panelWidth
		height: menu.panelHeight
		readonly property var shapes: (controls.revision, controls.button(panel.mapToItem(null, 0, 0).x, panel.width, panel.height,
			Window.width, false, false, 0))
		readonly property rect face: panel.shapes.faceRect
		readonly property color fill: controls.darker(Theme.background, menu.panelDarkerPercent)
		readonly property real contentLeft: panel.face.x + menu.faceInset
		readonly property real contentTop: panel.face.y + menu.faceInset

		// The panel takes its own presses, so they don't close it.
		MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }

		FilledPath { pathData: panel.shapes.shadow; fill: controls.shadowColor(Theme.background) }
		FilledPath { pathData: panel.shapes.body; fill: controls.darker(panel.fill, menu.bodyDarkerPercent) }
		FilledPath { pathData: panel.shapes.face; fill: panel.fill }

		SearchBar {
			id: searchBar
			alwaysOpen: true
			readonly property real restingFaceTop: menu.buttonShadow + menu.controlHeadroom
			x: panel.contentLeft - menu.controlHeadroom
			y: panel.contentTop - searchBar.restingFaceTop
			width: menu.contentWidth + 2 * menu.controlHeadroom
			height: implicitHeight
			windowX: panel.mapToItem(null, 0, 0).x + x
			viewWidth: panel.Window.width
			onTextChanged: if (menu.visible && menu.scope !== null) menu.scope.apply(searchBar.text)
			onAccepted: menu.activeIndex >= 0 ? menu.trigger(menu.activeIndex) : menu.close()
			onEscaped: menu.close()
			onStepped: (step) => menu.moveActive(step)
		}

		Repeater {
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
					font.bold: true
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
					width: Math.min(row.textRoom, controls.textAdvance(row.modelData.text, Theme.fontFamily, menu.textSize))
					height: menu.underlineThickness
					radius: (controls.revision, controls.grooveRadius(width, height, menu.underlineRoundness))
					color: Theme.accent
				}
				MouseArea {
					anchors.fill: parent
					hoverEnabled: true
					onEntered: menu.activeIndex = row.index
					onExited: if (menu.activeIndex === row.index) menu.activeIndex = -1
					onClicked: menu.trigger(row.index)
				}
			}
		}
	}
}
