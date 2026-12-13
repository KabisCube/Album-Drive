import QtQuick

// Something that changes every frame, so frames keep coming and a broken renderer shows.
Rectangle {
	id: root
	color: "#2e2426"
	readonly property int squareSize: 120
	readonly property int turnMilliseconds: 2000
	readonly property int fullTurnDegrees: 360

	Rectangle {
		anchors.centerIn: parent
		width: root.squareSize
		height: root.squareSize
		color: "#eee4c4"
		RotationAnimation on rotation {
			from: 0
			to: root.fullTurnDegrees
			duration: root.turnMilliseconds
			loops: Animation.Infinite
		}
	}
}
