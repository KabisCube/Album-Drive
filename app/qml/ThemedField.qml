import QtQuick

// A QLineEdit as the app's style sheet draws it (BASE_STYLE with chunky_style's colours): a borderless field in the
// background FIELD_SHADE darker, its corners rounded 6 px, its text in the main font padded 11 px in from its edges
// (and QLineEdit's own 2 px margin across), with a placeholder while it is empty.
Rectangle {
	id: field
	property alias text: input.text
	property string placeholderText: ""
	signal accepted()

	// themes.FIELD_SHADE; QLineEdit { padding: 11px; border-radius: 6px }; QLineEditPrivate's horizontal margin.
	readonly property int fieldDarkerPercent: 115
	readonly property real padding: 11
	readonly property real lineEditMargin: 2
	// The placeholder's fade: not measured from the Python app (its picker never shows an empty field when it
	// opens); half the text colour's opacity is an assumption.
	readonly property real placeholderOpacity: 0.5

	color: controls.darker(Theme.background, field.fieldDarkerPercent)
	radius: 6

	function focusField() { input.forceActiveFocus() }

	TextInput {
		id: input
		x: field.padding + field.lineEditMargin
		width: Math.max(0, field.width - 2 * x)
		anchors.verticalCenter: parent.verticalCenter
		clip: true
		color: Theme.text
		// themes: QLineEdit { selection-background-color: SELECTIONBG; selection-color: TEXT }.
		selectionColor: Theme.highlight
		selectedTextColor: Theme.text
		selectByMouse: true
		font.family: Theme.fontFamily
		font.pixelSize: Theme.mainFontSize
		font.bold: true
		onAccepted: field.accepted()
		Text {
			visible: input.text === ""
			text: field.placeholderText
			color: Theme.text
			opacity: field.placeholderOpacity
			font: input.font
			elide: Text.ElideRight
			width: input.width
		}
	}
}
