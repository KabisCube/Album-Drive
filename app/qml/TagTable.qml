import QtQuick

// The metadata editor's tag table (a QTableWidget of Tag and Value as the app's style sheet draws it): a header in the
// field shade, rows on the background 110 % darker with grid lines between the cells, the Tag column as wide as its
// widest text (ResizeToContents) and Value taking the rest, its lower corners rounded. A click selects a row, a
// double click edits it (activated). The rows scroll a row at a time with the app's scroll bar when they do not fit.
Item {
	id: table
	// [{key, summary, editable}].
	property var rows: []
	required property real windowX
	property string currentKey: ""
	signal activated(string key)

	// The style sheet: QTableWidget { background: #1c2128 } (the background 110 % darker), QHeaderView::section
	// { background: #262e38 } (FIELD_SHADE darker), border-radius 8 px. Measured from the Python app
	// (reference-app/editor-probe): the header is 43 high, each row 30, the grid lines are the base 120 % darker,
	// and a cell's text starts 10 px in (QTableWidget::item's 7 px padding and the item text margin).
	readonly property int baseDarkerPercent: 110
	readonly property int headerDarkerPercent: 115
	readonly property int gridDarkerPercent: 120
	readonly property real cornerRadius: 8
	readonly property real headerHeight: 43
	readonly property real rowHeight: 30
	readonly property real cellTextInset: 10
	readonly property real gridLine: 1
	// QTableWidget::item:selected { background: accent_shade(accent, 0.32) }: the accent mixed into #16191e.
	readonly property real selectionShade: 0.32
	readonly property color selectionBase: "#16191e"
	readonly property color selectionColor: Qt.rgba(
		(Math.round(Theme.accent.r * 255 * table.selectionShade + table.selectionBase.r * 255 * (1 - table.selectionShade))) / 255,
		(Math.round(Theme.accent.g * 255 * table.selectionShade + table.selectionBase.g * 255 * (1 - table.selectionShade))) / 255,
		(Math.round(Theme.accent.b * 255 * table.selectionShade + table.selectionBase.b * 255 * (1 - table.selectionShade))) / 255, 1)
	// The table's own scroll bar (SCROLLBAR_STYLE) and wheel steps.
	readonly property real scrollBarWidth: 60
	readonly property int grooveEnd: 12
	readonly property int grooveSide: 6

	readonly property color base: controls.darker(Theme.background, table.baseDarkerPercent)
	readonly property real keyColumnWidth: {
		let widest = controls.textAdvance("Tag", Theme.fontFamily, Theme.mainFontSize, Theme.interfaceBold)
		for (const row of table.rows)
			widest = Math.max(widest, controls.textAdvance(row.key, Theme.fontFamily, Theme.mainFontSize, Theme.interfaceBold))
		return widest + 2 * table.cellTextInset
	}
	readonly property real bodyHeight: Math.max(0, table.height - table.headerHeight)
	readonly property int fittingRows: Math.max(1, Math.floor(table.bodyHeight / table.rowHeight))
	readonly property int maximum: Math.max(0, table.rows.length - table.fittingRows)
	// Android has no scroll bars on its lists (ScrollShadowInstaller: ScrollBarAlwaysOff).
	readonly property bool needsBar: !table.touchScrolls && table.rows.length * table.rowHeight > table.bodyHeight
	readonly property real viewWidth: table.needsBar ? Math.max(0, table.width - table.scrollBarWidth) : table.width
	property int topRow: 0
	function scrollTo(row) {
		table.topRow = Math.max(0, Math.min(table.maximum, row))
		if (table.touchScrolls)
			table.pixelScroll = Math.min(table.topRow * table.rowHeight, table.pixelMaximum)
	}
	onMaximumChanged: table.scrollTo(table.topRow)
	// On Android a finger scrolls the table by the pixel (touch_input.TouchGestures, ScrollPerPixel); the top row is
	// then the one at the table's top edge.
	readonly property bool touchScrolls: Qt.platform.os === "android"
	property real pixelScroll: 0
	readonly property real pixelMaximum: Math.max(0, table.rows.length * table.rowHeight - table.bodyHeight)
	onPixelMaximumChanged: if (table.pixelScroll > table.pixelMaximum) table.scrollPixelsTo(table.pixelMaximum)
	function scrollPixelsTo(pixel) {
		table.pixelScroll = Math.max(0, Math.min(table.pixelMaximum, pixel))
		table.topRow = Math.min(table.maximum, Math.floor(table.pixelScroll / table.rowHeight))
	}
	onRowsChanged: {
		if (!table.rows.some((row) => row.key === table.currentKey))
			table.currentKey = ""
	}

	Rectangle {
		anchors.fill: parent
		color: table.base
		radius: table.cornerRadius
	}
	Rectangle {
		width: table.width
		height: table.headerHeight
		color: controls.darker(Theme.background, table.headerDarkerPercent)
		Repeater {
			model: [{text: "Tag", x: 0, width: table.keyColumnWidth},
				{text: "Value", x: table.keyColumnWidth, width: table.viewWidth - table.keyColumnWidth}]
			delegate: Text {
				required property var modelData
				x: modelData.x
				width: modelData.width
				height: table.headerHeight
				horizontalAlignment: Text.AlignHCenter
				verticalAlignment: Text.AlignVCenter
				text: modelData.text
				color: Theme.text
				font.family: Theme.fontFamily
				font.pixelSize: Theme.mainFontSize
				font.bold: Theme.interfaceBold
			}
		}
	}
	Item {
		id: body
		y: table.headerHeight
		width: table.viewWidth
		height: table.bodyHeight
		clip: true
		Column {
			y: -(table.touchScrolls ? table.pixelScroll : table.topRow * table.rowHeight)
			Repeater {
				model: table.rows
				delegate: Item {
					id: row
					required property var modelData
					required property int index
					objectName: "tagRow-" + row.index
					readonly property bool selected: row.modelData.key === table.currentKey
					width: body.width
					height: table.rowHeight
					Rectangle {
						anchors.fill: parent
						visible: row.selected
						color: table.selectionColor
					}
					Repeater {
						model: [{text: row.modelData.key, x: 0, width: table.keyColumnWidth},
							{text: row.modelData.summary, x: table.keyColumnWidth,
								width: body.width - table.keyColumnWidth}]
						delegate: Item {
							required property var modelData
							x: modelData.x
							width: modelData.width
							height: table.rowHeight
							Text {
								x: table.cellTextInset
								width: Math.max(0, parent.width - 2 * table.cellTextInset)
								height: parent.height - table.gridLine
								verticalAlignment: Text.AlignVCenter
								elide: Text.ElideRight
								text: parent.modelData.text
								color: Theme.text
								font.family: Theme.fontFamily
								font.pixelSize: Theme.mainFontSize
								font.bold: Theme.interfaceBold
							}
							// The grid: a line at each cell's right and bottom edge.
							Rectangle {
								x: parent.width - table.gridLine
								width: table.gridLine
								height: parent.height
								color: controls.darker(table.base, table.gridDarkerPercent)
							}
							Rectangle {
								y: parent.height - table.gridLine
								width: parent.width
								height: table.gridLine
								color: controls.darker(table.base, table.gridDarkerPercent)
							}
						}
					}
					MouseArea {
						anchors.fill: parent
						onClicked: table.currentKey = row.modelData.key
						onDoubleClicked: {
							table.currentKey = row.modelData.key
							table.activated(row.modelData.key)
						}
					}
				}
			}
		}
		WheelSteps {
			value: table.topRow
			maximum: table.maximum
			pageStep: table.fittingRows
			onScrollRequested: (value) => table.scrollTo(value)
		}
		TouchFlick {
			position: table.pixelScroll
			maximum: table.pixelMaximum
			onMoved: (value) => table.scrollPixelsTo(value)
		}
	}
	TrackScrollBar {
		visible: table.needsBar
		x: table.viewWidth
		y: table.headerHeight
		width: table.scrollBarWidth
		height: table.bodyHeight
		windowX: table.windowX + x
		value: table.topRow
		maximum: table.maximum
		pageStep: table.fittingRows
		grooveTop: table.grooveEnd
		grooveBottom: table.grooveEnd
		grooveSide: table.grooveSide
		surface: table.base
		accent: Theme.accent
		railAccent: Theme.backgroundAccent
		onMoved: (value) => table.scrollTo(value)
	}
}
