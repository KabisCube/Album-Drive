import QtQuick

// A raised button like window_frame.TitleButton: a face over a darker body, pressed flat when held.
Item {
	id: button
	property string label: ""
	property color faceColor: "#815948"
	property color textColor: "#2e2426"
	readonly property int depth: 4         // window_frame.TITLE_BUTTON_MAX_DEPTH
	readonly property int rounding: 8      // window_frame.TITLE_BUTTON_ROUNDING
	signal clicked()

	implicitWidth: 38
	implicitHeight: 22
	opacity: button.enabled ? 1 : 0.4
	// Faded as one picture: faded part by part, the body would show through the face.
	layer.enabled: !button.enabled

	Rectangle {
		width: parent.width
		height: parent.height - button.depth
		y: button.depth
		radius: button.rounding
		color: Qt.darker(button.faceColor, 1.25)
	}
	Rectangle {
		width: parent.width
		height: parent.height - button.depth
		y: mouseArea.pressed ? button.depth : 0
		radius: button.rounding
		color: button.faceColor
		Text {
			anchors.centerIn: parent
			text: button.label
			color: button.textColor
			font.pixelSize: 12
			font.bold: true
		}
	}
	MouseArea {
		id: mouseArea
		anchors.fill: parent
		onClicked: button.clicked()
	}
}
