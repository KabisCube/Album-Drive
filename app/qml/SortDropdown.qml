import QtQuick
import QtQuick.Shapes

// themes.ThemedComboBox, as the album header's sort choice: a raised face in the accent colour with the chosen
// option's text and a chevron in the button text colour. It never sits down when pressed; a press asks for its list
// (showPopup), which the window shows over everything (DropdownPopup).
Item {
	id: dropdown
	required property var options
	property int currentIndex: 0
	// Set by the holder: where the dropdown's left edge is in the window, and the window's width.
	required property real windowX
	required property real viewWidth
	// False lets presses through to what is behind (WA_TransparentForMouseEvents), without changing the look.
	property bool interactive: true
	signal popupRequested()
	// A key chose another option (QComboBox.keyPressEvent): the holder makes it current, as the list's choice.
	signal stepped(int index)

	// QComboBox's keys: Home and Page Up choose the first option, End and Page Down the last; Space, F4 and Alt+Down
	// open the list, and Return and Enter too. The arrows move the focus on to the next control (KeyboardFocus.toward,
	// the user's design, 2026-12-19: QComboBox's Up and Down choose the option before or after), so an option is
	// changed from the list. Tab and a press give it the focus.
	activeFocusOnTab: dropdown.interactive
	Keys.onPressed: (event) => {
		KeyboardFocus.handleTab(dropdown, event)
		if (event.accepted)
			return
		const last = dropdown.options.length - 1
		let wanted = dropdown.currentIndex
		if (event.key === Qt.Key_Space || event.key === Qt.Key_F4 || event.key === Qt.Key_Return
				|| event.key === Qt.Key_Enter || (event.key === Qt.Key_Down && (event.modifiers & Qt.AltModifier))) {
			event.accepted = true
			dropdown.popupRequested()
			return
		}
		if (KeyboardFocus.toward(dropdown, event) || KeyboardFocus.isArrow(event))
			return
		switch (event.key) {
		case Qt.Key_Home: case Qt.Key_PageUp: wanted = 0; break
		case Qt.Key_End: case Qt.Key_PageDown: wanted = last; break
		default: return
		}
		event.accepted = true
		wanted = Math.max(0, Math.min(last, wanted))
		if (wanted !== dropdown.currentIndex)
			dropdown.stepped(wanted)
	}

	readonly property string currentText: dropdown.options[dropdown.currentIndex]?.label ?? ""

	// ThemedComboBox.minimumSizeHint (Theme.comboHintWidth), and current_text_width (Theme.comboCurrentTextWidth);
	// the holder may keep it at least minimumWidth (setMinimumWidth).
	readonly property real hintWidth: Theme.comboHintWidth(dropdown.options)
	readonly property real currentTextWidth: Theme.comboCurrentTextWidth(dropdown.currentText)
	property real minimumWidth: 0
	width: Math.max(dropdown.minimumWidth, dropdown.hintWidth)
	height: 62

	// paint_control: the body is the face colour darker by this; disabled_text_color darkens a disabled face, and
	// paintEvent darkens a disabled dropdown's text and chevron the same way.
	readonly property int bodyDarkerPercent: 125
	readonly property int disabledDarkerPercent: 120
	// paintEvent's chevron: this far in from the face's right, its arms this wide and tall, drawn with this pen.
	readonly property real chevronInset: 16
	readonly property real chevronHalfWidth: 4
	readonly property real chevronHalfHeight: 2
	readonly property real chevronPen: 3

	// The deepest it gets (Python's maxThickness): the album header's holder caps it at the title bar's depth.
	property real maxDepth: Infinity
	readonly property var shapes: (controls.revision, controls.button(dropdown.windowX, dropdown.width, dropdown.height, dropdown.viewWidth,
		false, false, 0, dropdown.maxDepth))
	readonly property rect face: dropdown.shapes.faceRect
	// ButtonTextSizing: the button text size, shrunk until the text fits its room; the holder sets the size the
	// text buttons share.
	readonly property int fittedTextSize: controls.fittedButtonTextSize(dropdown.currentText, Theme.fontFamily,
		Theme.buttonFontSize, dropdown.face, true, Theme.interfaceBold)
	property int textSize: dropdown.fittedTextSize
	readonly property var text: controls.buttonText(dropdown.currentText, Theme.fontFamily, dropdown.textSize,
		dropdown.face, true, Theme.interfaceBold)
	readonly property color inkColor: dropdown.enabled ? Theme.backgroundAccent
		: controls.darker(Theme.backgroundAccent, dropdown.disabledDarkerPercent)
	readonly property color faceColor: dropdown.enabled ? Theme.accent
		: controls.darker(Theme.accent, dropdown.disabledDarkerPercent)

	FilledPath { pathData: dropdown.shapes.shadow; fill: controls.shadowColor(Theme.background) }
	FilledPath { pathData: dropdown.shapes.body; fill: controls.darker(dropdown.faceColor, dropdown.bodyDarkerPercent) }
	FilledPath { pathData: dropdown.shapes.face; fill: dropdown.faceColor }
	FilledPath { pathData: dropdown.text.path; fill: dropdown.inkColor }
	Shape {
		id: chevron
		readonly property real middleX: dropdown.face.x + dropdown.face.width - dropdown.chevronInset
		readonly property real middleY: dropdown.face.y + dropdown.face.height / 2
		preferredRendererType: Shape.CurveRenderer
		ShapePath {
			fillColor: "transparent"
			strokeColor: dropdown.inkColor
			strokeWidth: dropdown.chevronPen
			capStyle: ShapePath.RoundCap
			joinStyle: ShapePath.RoundJoin
			startX: chevron.middleX - dropdown.chevronHalfWidth
			startY: chevron.middleY - dropdown.chevronHalfHeight
			PathLine { x: chevron.middleX; y: chevron.middleY + dropdown.chevronHalfHeight }
			PathLine { x: chevron.middleX + dropdown.chevronHalfWidth; y: chevron.middleY - dropdown.chevronHalfHeight }
		}
	}

	// The keyboard focus: under the chosen option's text.
	readonly property real faceBottomGap: 2
	FocusUnderline {
		visible: KeyboardFocus.shows(dropdown)
		start: dropdown.text.inkLeft
		span: dropdown.text.inkWidth
		lineBottom: dropdown.text.lineBottom
		floor: dropdown.face.y + dropdown.face.height - dropdown.faceBottomGap
		color: dropdown.inkColor
	}

	// QComboBox opens its list on the press. On Android it opens on a tap instead, so a swipe that starts on it
	// scrolls the page (TouchFlick takes the touch past the slop, and a cancelled press is no click).
	readonly property bool opensOnTap: Qt.platform.os === "android"
	MouseArea {
		anchors.fill: parent
		enabled: dropdown.interactive
		onPressed: {
			if (dropdown.opensOnTap)
				return
			KeyboardFocus.press(dropdown)
			dropdown.popupRequested()
		}
		onClicked: {
			if (!dropdown.opensOnTap)
				return
			KeyboardFocus.press(dropdown)
			dropdown.popupRequested()
		}
	}
}
