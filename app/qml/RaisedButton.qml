import QtQuick
import QtQuick.Shapes

// themes.ThemedButton in the 'chunky' theme: a raised face whose body leans away from the window's middle, its
// shadow, and a main.transport_icon drawing or its text. Pressed, the face sits down flat on its base. A disabled
// button's face is darker (paint_control); its icon keeps its colour (update_transport_icons).
Item {
	id: button
	// An icon (main.transport_icon), or else text (the button text font, shrunk to fit its room, centred).
	property string iconName: ""
	property string text: ""
	property int textSize: Theme.buttonFontSize
	// themeRole 'highlight': the face in the highlight colour and the icon in the accent colour.
	property bool highlighted: false
	// The transport buttons' shorter paint rect (button_paint_rect).
	property bool centerFlatFace: false
	// Set by the holder: where the button's left edge is in the window, and the window's width.
	required property real windowX
	required property real viewWidth
	signal clicked()

	// themes.NUMERIC_DEFAULTS['button_icon_size']; the sidebar's settings and search buttons use search_icon_size.
	property real iconSize: 28
	// main.transport_icon draws in a 32-unit square.
	readonly property real iconUnits: 32
	// paint_control: the body is the face colour darker by this; disabled_text_color darkens a disabled face.
	readonly property int bodyDarkerPercent: 125
	readonly property int disabledDarkerPercent: 120

	// QPushButton.isDown: held, with the pointer still over the button.
	readonly property bool down: mouse.pressed && mouse.containsMouse
	readonly property color faceColor: button.highlighted ? Theme.highlight : Theme.accent
	readonly property color shownFaceColor: button.enabled ? button.faceColor
		: controls.darker(button.faceColor, button.disabledDarkerPercent)
	readonly property color iconColor: button.highlighted ? Theme.accent : Theme.backgroundAccent
	readonly property var shapes: controls.button(button.windowX, button.width, button.height, button.viewWidth,
		button.down, button.centerFlatFace, button.iconSize)

	FilledPath { pathData: button.shapes.shadow; fill: controls.shadowColor(Theme.background) }
	FilledPath { pathData: button.shapes.body; fill: controls.darker(button.shownFaceColor, button.bodyDarkerPercent) }
	FilledPath { pathData: button.shapes.face; fill: button.shownFaceColor }

	Item {
		x: button.shapes.iconRect.x
		y: button.shapes.iconRect.y
		width: button.iconUnits
		height: button.iconUnits
		transform: Scale {
			xScale: button.shapes.iconRect.width / button.iconUnits
			yScale: button.shapes.iconRect.height / button.iconUnits
		}
		Repeater {
			model: button.iconName !== "" ? controls.icon(button.iconName) : []
			delegate: Shape {
				id: piece
				required property var modelData
				preferredRendererType: Shape.CurveRenderer
				ShapePath {
					fillColor: piece.modelData.filled ? button.iconColor : "transparent"
					fillRule: piece.modelData.fillRule
					strokeColor: piece.modelData.strokeWidth > 0 ? button.iconColor : "transparent"
					strokeWidth: piece.modelData.strokeWidth
					capStyle: ShapePath.RoundCap
					joinStyle: ShapePath.RoundJoin
					PathSvg { path: piece.modelData.svg }
				}
			}
		}
	}

	// ThemedButton.paintEvent's text: draw_centered_text in button_text_rect(face), in the button text colour (a
	// disabled one's darker, disabled_text_color); a highlighted button's in the accent (button_text_color with
	// highlighted), darker too when disabled.
	readonly property color textColor: button.highlighted ? Theme.accent : Theme.backgroundAccent
	FilledPath {
		pathData: button.text !== "" ? controls.buttonText(button.text, Theme.fontFamily, button.textSize,
			button.shapes.faceRect, false).path : undefined
		fill: button.enabled ? button.textColor : controls.darker(button.textColor, button.disabledDarkerPercent)
	}

	MouseArea {
		id: mouse
		anchors.fill: parent
		onClicked: button.clicked()
	}
}
