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

	readonly property string currentText: dropdown.options[dropdown.currentIndex]?.label ?? ""

	// ThemedComboBox.minimumSizeHint: as wide as the widest option and the chevron's room, never under the minimum,
	// with the headroom on both sides; the title bar's content row is this tall.
	readonly property int minimumTextWidth: 160
	readonly property int chevronRoom: 56
	readonly property int headroomSides: 2
	readonly property int controlHeadroom: 12
	readonly property int widestOption: {
		let widest = 0
		for (const option of dropdown.options)
			widest = Math.max(widest, controls.textAdvance(option.label, Theme.fontFamily, Theme.buttonFontSize))
		return widest
	}
	width: Math.round(Math.max(dropdown.minimumTextWidth, dropdown.widestOption + dropdown.chevronRoom))
		+ dropdown.headroomSides * dropdown.controlHeadroom
	height: 62

	// paint_control: the body is the face colour darker by this.
	readonly property int bodyDarkerPercent: 125
	// paintEvent's chevron: this far in from the face's right, its arms this wide and tall, drawn with this pen.
	readonly property real chevronInset: 16
	readonly property real chevronHalfWidth: 4
	readonly property real chevronHalfHeight: 2
	readonly property real chevronPen: 3

	readonly property var shapes: controls.button(dropdown.windowX, dropdown.width, dropdown.height, dropdown.viewWidth,
		false, false, 0)
	readonly property rect face: dropdown.shapes.faceRect
	// ButtonTextSizing: the button text size, shrunk until the text fits its room; the holder sets the size the
	// text buttons share.
	readonly property int fittedTextSize: controls.fittedButtonTextSize(dropdown.currentText, Theme.fontFamily,
		Theme.buttonFontSize, dropdown.face, true)
	property int textSize: dropdown.fittedTextSize
	readonly property var text: controls.buttonText(dropdown.currentText, Theme.fontFamily, dropdown.textSize,
		dropdown.face, true)
	readonly property color inkColor: Theme.backgroundAccent

	FilledPath { pathData: dropdown.shapes.shadow; fill: controls.shadowColor(Theme.background) }
	FilledPath { pathData: dropdown.shapes.body; fill: controls.darker(Theme.accent, dropdown.bodyDarkerPercent) }
	FilledPath { pathData: dropdown.shapes.face; fill: Theme.accent }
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

	MouseArea {
		anchors.fill: parent
		enabled: dropdown.interactive
		onPressed: dropdown.popupRequested()
	}
}
