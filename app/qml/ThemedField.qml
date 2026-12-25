import QtQuick

// A QLineEdit as the app's style sheet draws it (BASE_STYLE with chunky_style's colours): a borderless field in the
// background FIELD_SHADE darker, its corners rounded 6 px, its text in the main font padded 11 px in from its edges
// (and QLineEdit's own 2 px margin across), with a placeholder while it is empty.
Rectangle {
	id: field
	property alias text: input.text
	property string placeholderText: ""
	property alias readOnly: input.readOnly
	signal accepted()
	// Only the user's typing (QLineEdit.textEdited), not text set from outside.
	signal textEdited()

	// themes.FIELD_SHADE; QLineEdit { padding: 11px; border-radius: 6px }; QLineEditPrivate's horizontal margin.
	readonly property int fieldDarkerPercent: 115
	readonly property real padding: 11
	readonly property real lineEditMargin: 2
	// QLineEdit.paintEvent: the line (a QFontMetrics height) starts in the padded rect less QLineEditPrivate's 1 px
	// vertical margin, half the room left above it, rounded down.
	readonly property real lineEditVerticalMargin: 1
	readonly property var metrics: controls.fontMetrics(Theme.fontFamily, Theme.mainFontSize, Theme.interfaceBold)
	readonly property real textTop: field.padding + field.lineEditVerticalMargin + Math.floor((field.height
		- 2 * field.padding - 2 * field.lineEditVerticalMargin - field.metrics.height + 1) / 2)
	// text_style: QLineEdit { placeholder-text-color: disabled_text_color(textColor) }, the text 120 % darker (the
	// metadata editor's "Mixed values" placeholder measures so).
	readonly property int placeholderDarkerPercent: 120

	color: controls.darker(Theme.background, field.fieldDarkerPercent)
	radius: 6

	function focusField() { input.forceActiveFocus() }

	TextInput {
		id: input
		x: field.padding + field.lineEditMargin
		width: Math.max(0, field.width - 2 * x)
		y: field.textTop
		clip: true
		color: Theme.text
		// themes: QLineEdit { selection-background-color: SELECTIONBG; selection-color: TEXT }.
		selectionColor: Theme.highlight
		selectedTextColor: Theme.text
		selectByMouse: true
		// On Android a touch is a tap (the field takes the focus and the keyboard shows) only once it ends without
		// moving, so a swipe over the field scrolls the page instead (touch_input.TouchGestures).
		activeFocusOnPress: Qt.platform.os !== "android"
		TapHandler {
			enabled: Qt.platform.os === "android"
			acceptedDevices: PointerDevice.TouchScreen
			onTapped: {
				input.forceActiveFocus()
				Qt.inputMethod.show()
			}
		}
		font.family: Theme.fontFamily
		font.pixelSize: Theme.mainFontSize
		font.bold: Theme.interfaceBold
		onAccepted: field.accepted()
		// QLineEdit's focus: Tab moves on from it (it takes no Tab of its own).
		activeFocusOnTab: true
		Keys.onTabPressed: (event) => KeyboardFocus.handleTab(input, event)
		Keys.onBacktabPressed: (event) => KeyboardFocus.handleTab(input, event)
		onTextEdited: field.textEdited()
		Text {
			visible: input.text === ""
			text: field.placeholderText
			color: controls.darker(Theme.text, field.placeholderDarkerPercent)
			font: input.font
			elide: Text.ElideRight
			width: input.width
		}
	}
}
