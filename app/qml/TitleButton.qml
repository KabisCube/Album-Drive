import QtQuick
import QtQuick.Shapes

// window_frame.TitleButton: one of the app frame's window buttons (minimize, maximize or restore, close), a raised
// face that leans like the other controls and casts a shadow as deep as it stands; pressed, it sits down flat. The
// close button's face is in the highlight colour.
Item {
	id: button
	required property string iconName
	property bool highlighted: false
	// Set by the holder: where the button's left edge is in the window, and the window's width.
	required property real windowX
	required property real viewWidth
	signal clicked()

	// window_frame.TITLE_BUTTON_SIZE: the face (30 x 18) with room for its depth on both sides, as tall as the bar.
	width: 38
	height: 32
	// paint_control's body shade.
	readonly property int bodyDarkerPercent: 125
	// title_icon draws in a 32-unit square here (controls.titleIcon).
	readonly property real iconUnits: 32

	readonly property bool down: mouse.pressed && mouse.containsMouse
	readonly property color faceColor: button.highlighted ? Theme.highlight : Theme.accent
	// TitleBar.refresh: the icon in the accent colour on the close button, the background accent on the others.
	readonly property color iconColor: button.highlighted ? Theme.accent : Theme.backgroundAccent
	readonly property var shapes: (controls.revision, controls.titleButton(button.windowX, button.width, button.height, button.viewWidth,
		button.down))

	FilledPath { pathData: button.shapes.shadow; fill: controls.shadowColor(Theme.background) }
	FilledPath { pathData: button.shapes.body; fill: controls.darker(button.faceColor, button.bodyDarkerPercent) }
	FilledPath { pathData: button.shapes.face; fill: button.faceColor }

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
			model: (controls.revision, controls.titleIcon(button.iconName))
			delegate: Shape {
				id: piece
				required property var modelData
				preferredRendererType: Shape.CurveRenderer
				ShapePath {
					fillColor: "transparent"
					strokeColor: button.iconColor
					strokeWidth: piece.modelData.strokeWidth
					capStyle: ShapePath.RoundCap
					joinStyle: ShapePath.RoundJoin
					PathSvg { path: piece.modelData.svg }
				}
			}
		}
	}

	MouseArea {
		id: mouse
		anchors.fill: parent
		// window_frame's title buttons click on a press.
		onPressed: Sounds.button()
		onClicked: button.clicked()
	}
}
