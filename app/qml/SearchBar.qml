import QtQuick
import QtQuick.Shapes

// The search bar (folder_search.FolderSearchBar): a raised search button that unrolls rightward into a search field,
// its icon then a "collapse" arrow that rolls it up again; a clear icon at its right end once there is text. Rolling
// it up clears the text. As wide as it is when open; only the unrolled part takes the pointer. alwaysOpen: the
// right-click menu's bar (user's design), open from the start with the magnifier as its icon; Enter, Escape (or
// Back) and the up and down arrows are told to its holder.
Item {
	id: bar
	// Set by the holder: where its left edge is in the window, and the window's width.
	required property real windowX
	required property real viewWidth
	property alias text: input.text
	// What the field shows, with a phone keyboard's word still being typed (its preedit, which input.text only takes
	// once the word is done), so a search follows each letter.
	readonly property string shownText: input.displayText
	property bool alwaysOpen: false
	signal accepted()
	signal escaped()
	signal stepped(int step)
	readonly property bool expanded: bar.open
	// For Drive.qml.
	readonly property alias field: input

	readonly property var sizes: (controls.revision, controls.searchBar())
	implicitHeight: bar.sizes.height
	// FolderSearchBar: the unroll takes 280 ms, OutCubic; the field shows past 55% of it if there is room for it
	// (24 px), the icon turns to the collapse arrow past half of it, and the clear icon fades in over 30% more.
	readonly property int unrollMs: 280
	readonly property real fieldShownFrom: 0.55
	readonly property real fieldLeastWidth: 24
	readonly property real collapseIconFrom: 0.5
	readonly property real clearFadeSpan: 0.3
	// apply_text_color: the placeholder in the ink at this opacity.
	readonly property real placeholderOpacity: 0.6
	// themes: the field's font is the main text font (QLineEdit's in the app's style sheet).
	readonly property int fieldFontSize: Theme.mainFontSize

	property bool open: bar.alwaysOpen
	property real progress: bar.open ? 1 : 0
	Behavior on progress {
		enabled: bar.animates
		NumberAnimation {
			id: unroll
			duration: bar.unrollMs
			easing.type: Easing.OutCubic
			onRunningChanged: if (!running) bar.finish()
		}
	}
	// set_expanded with animate=False turns this off for a moment.
	property bool animates: true
	// The part a press started on: "icon", "clear", "field" or "".
	property string pressedPart: ""

	readonly property real outerWidth: bar.sizes.collapsedWidth + (bar.width - bar.sizes.collapsedWidth) * bar.progress
	readonly property var parts: (controls.revision, controls.searchBarParts(bar.windowX, bar.outerWidth, bar.height, bar.viewWidth,
		bar.pressedPart === "icon" || bar.pressedPart === "clear", Theme.fontFamily, bar.fieldFontSize,
		Theme.interfaceBold))
	readonly property rect face: bar.parts.faceRect
	readonly property bool fieldShown: bar.progress > bar.fieldShownFrom && bar.parts.innerWidth > bar.fieldLeastWidth
	readonly property color fill: Theme.accent
	readonly property color ink: Theme.backgroundAccent
	readonly property int bodyDarkerPercent: 125

	// set_expanded
	function setExpanded(expanded, animate) {
		// An always open bar (the right-click menus') never rolls up.
		if (expanded === bar.open || (!expanded && bar.alwaysOpen))
			return
		if (!expanded) {
			bar.keyboardShown = false
			input.text = ""
			input.focus = false
		}
		bar.animates = animate !== false && bar.visible
		bar.open = expanded
		bar.animates = true
		if (!unroll.running)
			bar.finish()
	}
	function toggle() { bar.setExpanded(!bar.open) }
	// finish: once open, the field takes the keys; phones only show their keyboard for a tap in the field, so ask
	// for it.
	function finish() {
		if (bar.open && bar.progress === 1) {
			input.forceActiveFocus()
			Qt.inputMethod.show()
		}
	}
	// keyboard_visibility_changed: Android's Back hides the keyboard without telling the app; with nothing typed,
	// that Back closes the search.
	property bool keyboardShown: false
	Connections {
		target: Qt.inputMethod
		function onVisibleChanged() {
			const visible = Qt.inputMethod.visible
			if (visible && bar.open)
				bar.keyboardShown = true
			else if (!visible && bar.keyboardShown) {
				bar.keyboardShown = false
				if (bar.open && input.text === "" && !bar.alwaysOpen)
					bar.setExpanded(false)
			}
		}
	}

	FilledPath { pathData: bar.parts.shadow; fill: controls.shadowColor(Theme.background) }
	FilledPath { pathData: bar.parts.body; fill: controls.darker(bar.fill, bar.bodyDarkerPercent) }
	FilledPath { pathData: bar.parts.face; fill: bar.fill }

	// main.transport_icon drawings, in a 32-unit square scaled to the icon's rect.
	component Icon: Item {
		id: icon
		required property string name
		required property rect box
		readonly property real iconUnits: 32
		x: icon.box.x
		y: icon.box.y
		width: icon.iconUnits
		height: icon.iconUnits
		transform: Scale { xScale: icon.box.width / icon.iconUnits; yScale: icon.box.height / icon.iconUnits }
		Repeater {
			model: controls.icon(icon.name)
			delegate: Shape {
				id: piece
				required property var modelData
				preferredRendererType: Shape.CurveRenderer
				ShapePath {
					fillColor: piece.modelData.filled ? bar.ink : "transparent"
					fillRule: piece.modelData.fillRule
					strokeColor: piece.modelData.strokeWidth > 0 ? bar.ink : "transparent"
					strokeWidth: piece.modelData.strokeWidth
					capStyle: ShapePath.RoundCap
					joinStyle: ShapePath.RoundJoin
					PathSvg { path: piece.modelData.svg }
				}
			}
		}
	}
	// Once open, the button only closes the bar, so it shows that instead of the magnifier.
	Icon { name: !bar.alwaysOpen && bar.progress > bar.collapseIconFrom ? "collapse" : "search"; box: bar.parts.iconRect }
	Icon {
		visible: bar.progress > bar.fieldShownFrom && input.text !== ""
		opacity: Math.min(1, (bar.progress - bar.fieldShownFrom) / bar.clearFadeSpan)
		name: "clear"
		box: bar.parts.clearRect
	}

	// mousePressEvent and mouseReleaseEvent: only the face takes the pointer. A press on the icon (or anywhere on the
	// closed button) or on the clear icon pushes the face down until the release, which acts if it is still there.
	MouseArea {
		x: bar.face.x
		y: bar.face.y
		width: bar.face.width
		height: bar.face.height
		cursorShape: Qt.PointingHandCursor
		function inCell(cell, mouse) {
			const point = mapToItem(bar, mouse.x, mouse.y)
			return point.x >= cell.x && point.x < cell.x + cell.width && point.y >= cell.y && point.y < cell.y + cell.height
		}
		onPressed: (mouse) => {
			bar.pressedPart = inCell(bar.parts.iconCell, mouse) || !bar.open ? "icon"
				: input.text !== "" && inCell(bar.parts.clearCell, mouse) ? "clear" : "field"
			if (bar.pressedPart === "field")
				input.forceActiveFocus()
			else
				Sounds.button()
		}
		onReleased: (mouse) => {
			const part = bar.pressedPart
			bar.pressedPart = ""
			if (part === "icon" && bar.alwaysOpen)
				input.forceActiveFocus()
			else if (part === "icon" && (inCell(bar.parts.iconCell, mouse) || !bar.open))
				bar.toggle()
			else if (part === "clear" && inCell(bar.parts.clearCell, mouse)) {
				input.text = ""
				input.forceActiveFocus()
			}
		}
		onCanceled: bar.pressedPart = ""
	}

	// The field (a frameless QLineEdit in the ink, its placeholder fainter), over the face between the squares.
	Item {
		id: fieldBox
		visible: bar.fieldShown
		x: bar.parts.fieldRect.x
		y: bar.parts.fieldRect.y
		width: bar.parts.fieldRect.width
		height: bar.parts.fieldRect.height
		// QLineEditPrivate's margins across (2) and up and down (1).
		readonly property int horizontalMargin: 2
		readonly property int lineTop: Math.floor((fieldBox.height - bar.parts.lineHeight + 1) / 2)
		readonly property real textBaseline: fieldBox.lineTop + bar.parts.lineAscent
		clip: true
		TextInput {
			id: input
			x: fieldBox.horizontalMargin
			y: fieldBox.textBaseline - baselineOffset
			width: Math.max(0, fieldBox.width - 2 * fieldBox.horizontalMargin)
			color: bar.ink
			// themes: QLineEdit { selection-background-color: SELECTIONBG; selection-color: TEXT }.
			selectionColor: Theme.highlight
			selectedTextColor: Theme.text
			selectByMouse: true
			font.family: Theme.fontFamily
			font.pixelSize: bar.fieldFontSize
			font.bold: Theme.interfaceBold
			Accessible.name: "Search folders"
			// QLineEdit's focus: Tab moves on from it (it takes no Tab of its own).
			activeFocusOnTab: bar.expanded
			Keys.onTabPressed: (event) => KeyboardFocus.handleTab(input, event)
			Keys.onBacktabPressed: (event) => KeyboardFocus.handleTab(input, event)
			// eventFilter: Escape rolls the bar up.
			Keys.onEscapePressed: bar.alwaysOpen ? bar.escaped() : bar.setExpanded(false)
			Keys.onBackPressed: (event) => { if (bar.alwaysOpen) bar.escaped(); else event.accepted = false }
			Keys.onUpPressed: bar.stepped(-1)
			Keys.onDownPressed: bar.stepped(1)
			onAccepted: bar.accepted()
		}
		Text {
			visible: input.text === "" && input.preeditText === ""
			x: fieldBox.horizontalMargin + bar.parts.placeholderIndent
			y: fieldBox.textBaseline - baselineOffset
			width: Math.max(0, input.width - bar.parts.placeholderIndent)
			elide: Text.ElideRight
			text: "Search"
			color: Qt.rgba(bar.ink.r, bar.ink.g, bar.ink.b, bar.placeholderOpacity)
			font: input.font
		}
	}
}
