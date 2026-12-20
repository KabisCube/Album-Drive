import QtQuick
import QtQuick.Shapes

// themes.ChunkyCheckBox, as the settings rows use it (organize_settings moves its text into the row's label): a raised
// box in the button colour that sits down while held, with a tick in the button icon colour when checked. A press
// anywhere on it toggles it (hitButton).
Item {
	id: box
	property bool checked: false
	// Set by the holder: where the box's left edge is in the window, and the window's width.
	required property real windowX
	required property real viewWidth
	// The state a press asks for; the holder sets checked.
	signal toggled(bool checked)
	// The box's own text, beside it (QCheckBox's text; the settings rows have none).
	property string text: ""

	// sizeHint with no text: the box's room (42 at the button scale) and the headroom on both sides; the box's
	// height (36 at the scale, or the font's height and 6) with the headroom and one shadow.
	readonly property int boxRoom: 42
	readonly property int boxHeight: 36
	readonly property int textRoom: 6
	readonly property int controlHeadroom: 12
	readonly property int buttonShadow: 9
	implicitWidth: (box.text !== "" ? controls.textAdvance(box.text, Theme.fontFamily, Theme.mainFontSize,
		Theme.interfaceBold) : 0) + Theme.scaledButton(box.boxRoom) + 2 * box.controlHeadroom
	implicitHeight: Math.max(Theme.scaledButton(box.boxHeight),
		controls.fontMetrics(Theme.fontFamily, Theme.mainFontSize, Theme.interfaceBold).height + box.textRoom)
		+ box.controlHeadroom + box.buttonShadow

	// paint_control: the body is the face colour darker by this; a disabled box (and tick) darker by this.
	readonly property int bodyDarkerPercent: 125
	readonly property int disabledDarkerPercent: 120
	readonly property real tickPen: 3

	readonly property bool down: (mouse.pressed && mouse.containsMouse) || box.keyHeld
	// QCheckBox's focus (Qt.StrongFocus): Tab and a press both give it the focus; Space toggles it.
	activeFocusOnTab: true
	property bool keyHeld: false
	onActiveFocusChanged: if (!box.activeFocus) box.keyHeld = false
	Keys.onPressed: (event) => {
		KeyboardFocus.handleTab(box, event)
		if (!event.accepted)
			KeyboardFocus.toward(box, event)
		if (event.key === Qt.Key_Space && !event.isAutoRepeat) {
			box.keyHeld = true
			event.accepted = true
			// QAbstractButton.pressed: ChunkyCheckBox clicks.
			Sounds.button()
		}
	}
	Keys.onReleased: (event) => {
		if (event.key === Qt.Key_Space && !event.isAutoRepeat && box.keyHeld) {
			box.keyHeld = false
			event.accepted = true
			box.toggled(!box.checked)
		}
	}
	readonly property var shapes: (controls.revision, controls.checkBox(box.windowX, box.height, box.viewWidth, box.down))
	readonly property color faceColor: box.enabled ? Theme.accent : controls.darker(Theme.accent, box.disabledDarkerPercent)
	readonly property color tickColor: box.enabled ? Theme.backgroundAccent
		: controls.darker(Theme.backgroundAccent, box.disabledDarkerPercent)

	FilledPath { pathData: box.shapes.shadow; fill: controls.shadowColor(Theme.background) }
	FilledPath { pathData: box.shapes.body; fill: controls.darker(box.faceColor, box.bodyDarkerPercent) }
	FilledPath { pathData: box.shapes.face; fill: box.faceColor }
	Shape {
		visible: box.checked
		preferredRendererType: Shape.CurveRenderer
		ShapePath {
			fillColor: "transparent"
			strokeColor: box.tickColor
			strokeWidth: box.tickPen * box.shapes.tickScale
			capStyle: ShapePath.RoundCap
			joinStyle: ShapePath.RoundJoin
			PathSvg { path: box.shapes.tick.svg }
		}
	}

	// The keyboard focus: as wide as the tick, at the bottom of the face (right under the tick it reads as part of it).
	readonly property real faceBottomGap: 2
	FocusUnderline {
		visible: KeyboardFocus.shows(box)
		start: box.shapes.tickRect.x
		span: box.shapes.tickRect.width
		lineBottom: Infinity
		floor: box.shapes.faceRect.y + box.shapes.faceRect.height - box.faceBottomGap
		color: box.tickColor
	}

	// paintEvent's text: in the text colour (darker when disabled), left in the rect past the box (40 at the button
	// scale and the headroom on both sides), from the headroom down to the shadow; QPainter centres a line of the
	// font's height (QFontMetrics) in it, on the device pixel Theme.paintedLineOffset finds. The holder bumps
	// placeRevision once the box has moved in the window.
	property int placeRevision: 0
	readonly property int textIndent: 40
	readonly property var textMetrics: controls.fontMetrics(Theme.fontFamily, Theme.mainFontSize, Theme.interfaceBold)
	Text {
		id: boxText
		visible: box.text !== ""
		x: Theme.scaledButton(box.textIndent) + 2 * box.controlHeadroom
		topPadding: (box.placeRevision, Theme.paintedLineOffset(boxText.mapToItem(null, 0, 0).y,
			box.controlHeadroom + (box.height - box.controlHeadroom - box.buttonShadow - box.textMetrics.height) / 2,
			box.Window.window !== null ? box.Window.window.devicePixelRatio : 1))
		width: Math.max(0, box.width - x)
		text: box.text
		textFormat: Text.PlainText
		elide: Text.ElideNone
		color: box.enabled ? Theme.text : controls.darker(Theme.text, box.disabledDarkerPercent)
		font.family: Theme.fontFamily
		font.pixelSize: Theme.mainFontSize
		font.bold: Theme.interfaceBold
	}

	MouseArea {
		id: mouse
		anchors.fill: parent
		onPressed: {
			Sounds.button()
			KeyboardFocus.press(box)
		}
		onClicked: box.toggled(!box.checked)
	}
}
