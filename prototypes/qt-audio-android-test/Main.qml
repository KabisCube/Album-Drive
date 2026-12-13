import QtQuick

// A plain control surface for listening by hand: what is playing, where, on which backend, and the buttons.
Rectangle {
	id: root
	color: "#2e2426"
	readonly property color textColor: "#eee4c4"
	readonly property int textSize: 18
	readonly property int gap: 16
	readonly property int buttonWidth: 120
	readonly property int buttonHeight: 64
	readonly property int millisecondsPerSecond: 1000
	readonly property real middleShare: 0.5
	readonly property int beforeEndMs: 10000

	function seconds(milliseconds) { return (milliseconds / root.millisecondsPerSecond).toFixed(1) }

	Column {
		anchors.centerIn: parent
		spacing: root.gap

		Text { color: root.textColor; font.pixelSize: root.textSize; text: player.title || "nothing loaded" }
		Text { color: root.textColor; font.pixelSize: root.textSize; text: root.seconds(player.positionMs) + " / " + root.seconds(player.durationMs) + " s" }
		Text { color: root.textColor; font.pixelSize: root.textSize; text: player.backend }

		Row {
			spacing: root.gap
			Repeater {
				model: [
					{label: "Previous", act: () => player.previous()},
					{label: "", act: () => player.togglePlay()},
					{label: "Next", act: () => player.next()},
					{label: "Middle", act: () => player.seekToShare(root.middleShare)},
					{label: "End - 10 s", act: () => player.seekBeforeEnd(root.beforeEndMs)},
				]
				delegate: Rectangle {
					required property var modelData
					width: root.buttonWidth
					height: root.buttonHeight
					color: "#4a3c3f"
					Text {
						anchors.centerIn: parent
						color: root.textColor
						font.pixelSize: root.textSize
						text: parent.modelData.label || (player.playing ? "Pause" : "Play")
					}
					MouseArea { anchors.fill: parent; onClicked: parent.modelData.act() }
				}
			}
		}
	}
}
