import QtQuick

Rectangle {
	id: root
	color: "#2e2426"

	readonly property color textColor: "#f2e8dc"
	readonly property color buttonColor: "#4a3a3d"
	readonly property int gap: 12

	component PlayerButton: Rectangle {
		id: button
		property string label
		signal clicked
		width: 110
		height: 40
		radius: 6
		color: area.pressed ? Qt.darker(root.buttonColor) : root.buttonColor
		Text { anchors.centerIn: parent; text: button.label; color: root.textColor; font.pixelSize: 16 }
		MouseArea { id: area; anchors.fill: parent; onClicked: button.clicked() }
	}

	Column {
		anchors.fill: parent
		anchors.margins: 24
		spacing: root.gap

		Text { text: player.title; color: root.textColor; font.pixelSize: 24; width: parent.width; elide: Text.ElideRight }
		Text {
			text: player.artist + "  ·  track " + (player.trackIndex + 1) + " of " + player.trackCount
				+ "  ·  " + (player.playing ? "playing" : "paused") + "  ·  " + Math.round(player.position / 1000) + " s"
			color: root.textColor
			font.pixelSize: 16
		}
		Row {
			spacing: root.gap
			PlayerButton { label: "Previous"; onClicked: player.previous() }
			PlayerButton { label: player.playing ? "Pause" : "Play"; onClicked: player.playing ? player.pause() : player.play() }
			PlayerButton { label: "Next"; onClicked: player.next() }
		}
		Text {
			text: "Media key and overlay presses (newest first):"
			color: root.textColor
			font.pixelSize: 16
			topPadding: root.gap
		}
		Repeater {
			model: player.events
			Text { text: modelData; color: root.textColor; font.pixelSize: 14 }
		}
	}
}
