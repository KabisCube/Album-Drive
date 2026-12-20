import QtQuick

// metadata_editor.TagValueDialog: a tag's name and its value as JSON (a text, or a list of texts, as TagLib holds a
// tag's values), an error line, and Cancel and Use value. Use value checks the text first (accept); a tag whose values
// differ between the tracks, left as it was, changes nothing. The name's placeholder and the value's hint name TagLib's
// tags instead of mutagen's native frames, which this tab no longer shows.
FramedWindow {
	id: dialog
	// The tag's name as it opens (empty: a new tag), its value's text, and whether its values differ between tracks.
	property string key: ""
	property string valueText: "\"\""
	property bool mixed: false
	// The editor's session, which checks the value.
	required property var session
	signal used(string oldKey, string newKey, string text)

	title: dialog.key !== "" ? "Edit metadata tag" : "Add metadata tag"
	// ScreenFit(self, 620, 440).
	fitWidth: 620
	fitHeight: 440
	modality: Qt.WindowModal
	Shortcut {
		sequences: [StandardKey.Cancel, "Back"]
		onActivated: dialog.reject()
	}

	// The layout's margins and spacing, measured from the Python app (reference-app/editor-probe: content 19 px in
	// from the window's edge, 6 px between rows); a ThemedButton's height; the line edit's.
	readonly property real layoutMargin: 11
	readonly property real spacing: 6
	readonly property real buttonHeight: Theme.scaledButton(Theme.buttonFaceBase) + Theme.controlHeadroom + 2 * Theme.buttonShadow
	readonly property real fieldHeight: 44
	readonly property int buttonTextSize: Math.min(cancelButton.fittedSize, useButton.fittedSize)

	readonly property real left: dialog.contentLeft + dialog.layoutMargin
	readonly property real innerWidth: Math.max(0, dialog.width - dialog.left - dialog.contentRight - dialog.layoutMargin)
	readonly property real top: dialog.contentTop + dialog.layoutMargin
	readonly property real bottom: dialog.height - dialog.contentBottom - dialog.layoutMargin
	readonly property var metrics: controls.fontMetrics(Theme.fontFamily, Theme.mainFontSize, Theme.interfaceBold)
	function labelHeight(text) {
		return controls.wrappedTextHeight(text, Theme.fontFamily, Theme.mainFontSize, dialog.innerWidth, Theme.interfaceBold)
	}

	property string error: ""
	property bool valueModified: false
	function use() {
		if (keyField.text.trim() === "") {
			dialog.error = "Enter a tag name."
			return
		}
		const problem = dialog.session.tagValueError(valueArea.text)
		if (problem !== "") {
			dialog.error = problem
			return
		}
		if (dialog.mixed && keyField.text === dialog.key && !dialog.valueModified) {
			dialog.reject()
			return
		}
		dialog.used(dialog.key, keyField.text, valueArea.text)
		dialog.accept()
	}

	Text {
		id: nameLabel
		x: dialog.left
		y: dialog.top
		width: dialog.innerWidth
		height: dialog.labelHeight(text)
		verticalAlignment: Text.AlignVCenter
		text: "Tag name"
		color: Theme.text
		font.family: Theme.fontFamily
		font.pixelSize: Theme.mainFontSize
		font.bold: Theme.interfaceBold
	}
	ThemedField {
		id: keyField
		objectName: "tagName"
		x: dialog.left
		y: nameLabel.y + nameLabel.height + dialog.spacing
		width: dialog.innerWidth
		height: dialog.fieldHeight
		text: dialog.key
		placeholderText: "Tag name, such as TITLE or a custom name"
	}
	Text {
		id: valueHint
		x: dialog.left
		y: keyField.y + keyField.height + dialog.spacing
		width: dialog.innerWidth
		height: dialog.labelHeight(text)
		verticalAlignment: Text.AlignVCenter
		wrapMode: Text.WordWrap
		text: "Value (JSON): a text, or a list of texts."
		color: Theme.text
		font.family: Theme.fontFamily
		font.pixelSize: Theme.mainFontSize
		font.bold: Theme.interfaceBold
	}
	readonly property real actionsTop: dialog.bottom - dialog.buttonHeight
	// The error line: an empty word-wrapped label is a line of the font high.
	readonly property real errorHeight: dialog.error === "" ? dialog.metrics.height : dialog.labelHeight(dialog.error)
	Text {
		id: errorLine
		objectName: "error"
		x: dialog.left
		y: dialog.actionsTop - dialog.spacing - dialog.errorHeight
		width: dialog.innerWidth
		height: dialog.errorHeight
		verticalAlignment: Text.AlignVCenter
		wrapMode: Text.WordWrap
		textFormat: Text.PlainText
		text: dialog.error
		color: Theme.text
		font.family: Theme.fontFamily
		font.pixelSize: Theme.mainFontSize
		font.bold: Theme.interfaceBold
	}
	ThemedTextArea {
		id: valueArea
		objectName: "tagValue"
		x: dialog.left
		y: valueHint.y + valueHint.height + dialog.spacing
		width: dialog.innerWidth
		height: Math.max(0, errorLine.y - dialog.spacing - y)
		windowX: x
		text: dialog.valueText
		onTextEdited: dialog.valueModified = true
	}

	// QHBoxLayout with equal stretch.
	function cellLeft(index) {
		const share = (dialog.innerWidth - dialog.spacing) / 2
		return Math.round(index * (share + dialog.spacing))
	}
	function cellWidth(index) {
		const share = (dialog.innerWidth - dialog.spacing) / 2
		return Math.round(index * (share + dialog.spacing) + share) - dialog.cellLeft(index)
	}
	RaisedButton {
		id: cancelButton
		objectName: "cancel"
		readonly property int fittedSize: controls.fittedButtonTextSize(text, Theme.fontFamily, Theme.buttonFontSize,
			shapes.faceRect, false, Theme.interfaceBold)
		x: dialog.left + dialog.cellLeft(0)
		y: dialog.actionsTop
		width: dialog.cellWidth(0)
		height: dialog.buttonHeight
		text: "Cancel"
		textSize: dialog.buttonTextSize
		windowX: x
		viewWidth: dialog.width
		onClicked: dialog.reject()
	}
	RaisedButton {
		id: useButton
		objectName: "use"
		readonly property int fittedSize: controls.fittedButtonTextSize(text, Theme.fontFamily, Theme.buttonFontSize,
			shapes.faceRect, false, Theme.interfaceBold)
		x: dialog.left + dialog.cellLeft(1)
		y: dialog.actionsTop
		width: dialog.cellWidth(1)
		height: dialog.buttonHeight
		text: "Use value"
		textSize: dialog.buttonTextSize
		highlighted: true
		windowX: x
		viewWidth: dialog.width
		onClicked: dialog.use()
	}
	// For Drive.qml.
	property alias keyText: keyField.text
	property alias value: valueArea.text
}
