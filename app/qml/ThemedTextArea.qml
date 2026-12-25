import QtQuick

// A QPlainTextEdit as the app's style sheet draws it (QPlainTextEdit { border: none }): no frame and no fill of its
// own, so it shows the surface under it; its text in the main font, word-wrapped, the document's margin in from its
// edges, with a placeholder (in the text 120 % darker, text_style's placeholder-text-color) while it is empty. Text
// that does not fit scrolls with the wheel and the app's scroll bar beside it.
Item {
	id: area
	property alias text: edit.text
	property string placeholderText: ""
	property alias readOnly: edit.readOnly
	// Only the user's typing (QPlainTextEdit.textChanged, which the editor counts only while it is not loading).
	signal textEdited()
	required property real windowX

	// QTextDocument.documentMargin; text_style's placeholder colour; the scroll bar as SCROLLBAR_STYLE sets it
	// (60 wide, its groove 12 from its ends and 6 from its sides); QApplication.wheelScrollLines.
	readonly property real documentMargin: 4
	readonly property int placeholderDarkerPercent: 120
	readonly property real scrollBarWidth: 60
	readonly property int grooveEnd: 12
	readonly property int grooveSide: 6
	readonly property real lineHeight: controls.fontMetrics(Theme.fontFamily, Theme.mainFontSize, Theme.interfaceBold).height

	readonly property bool overflowing: edit.contentHeight + 2 * area.documentMargin > area.height
	// Android has no scroll bars (ScrollShadowInstaller: ScrollBarAlwaysOff); a finger scrolls the text there, and a
	// touch is a tap (the text takes the focus) only once it ends without moving (touch_input.TouchGestures).
	readonly property bool touchScrolls: Qt.platform.os === "android"
	readonly property bool barShown: area.overflowing && !area.touchScrolls
	readonly property real viewWidth: area.barShown ? Math.max(0, area.width - area.scrollBarWidth) : area.width

	function focusText() { edit.forceActiveFocus() }

	Flickable {
		id: view
		width: area.viewWidth
		height: area.height
		clip: true
		contentWidth: width
		contentHeight: edit.contentHeight + 2 * area.documentMargin
		boundsBehavior: Flickable.StopAtBounds
		interactive: false
		TextEdit {
			id: edit
			x: area.documentMargin
			y: area.documentMargin
			width: Math.max(0, view.width - 2 * area.documentMargin)
			wrapMode: TextEdit.Wrap
			color: Theme.text
			selectionColor: Theme.highlight
			selectedTextColor: Theme.text
			selectByMouse: true
			activeFocusOnPress: !area.touchScrolls
			TapHandler {
				enabled: area.touchScrolls
				acceptedDevices: PointerDevice.TouchScreen
				onTapped: {
					edit.forceActiveFocus()
					Qt.inputMethod.show()
				}
			}
			font.family: Theme.fontFamily
			font.pixelSize: Theme.mainFontSize
			font.bold: Theme.interfaceBold
			property bool settingText: false
			onTextChanged: {
				if (activeFocus)
					area.textEdited()
			}
			onCursorRectangleChanged: {
				if (cursorRectangle.y + area.documentMargin < view.contentY)
					view.contentY = cursorRectangle.y + area.documentMargin
				else if (cursorRectangle.y + cursorRectangle.height + area.documentMargin > view.contentY + view.height)
					view.contentY = cursorRectangle.y + cursorRectangle.height + area.documentMargin - view.height
			}
			Text {
				visible: edit.text === ""
				width: edit.width
				wrapMode: Text.Wrap
				text: area.placeholderText
				color: controls.darker(Theme.text, area.placeholderDarkerPercent)
				font: edit.font
			}
		}
		WheelSteps {
			value: view.contentY
			maximum: Math.max(0, view.contentHeight - view.height)
			singleStep: area.lineHeight
			pageStep: view.height
			onScrollRequested: (value) => view.contentY = Math.max(0, Math.min(maximum, value))
		}
	}
	TouchFlick {
		position: view.contentY
		maximum: Math.max(0, view.contentHeight - view.height)
		onMoved: (value) => view.contentY = value
	}
	TrackScrollBar {
		visible: area.barShown
		x: area.viewWidth
		width: area.scrollBarWidth
		height: area.height
		windowX: area.windowX + x
		value: Math.round(view.contentY)
		maximum: Math.max(0, Math.round(view.contentHeight - view.height))
		pageStep: Math.round(view.height)
		grooveTop: area.grooveEnd
		grooveBottom: area.grooveEnd
		grooveSide: area.grooveSide
		surface: Theme.background
		accent: Theme.accent
		railAccent: Theme.backgroundAccent
		onMoved: (value) => view.contentY = value
	}
}
