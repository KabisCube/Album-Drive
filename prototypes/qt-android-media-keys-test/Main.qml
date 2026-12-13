import QtQuick

// What arrived and how often, the latest log lines, and one play/pause button. The Keys handler logs every
// key Qt delivers to the window; media keys are passed on unless the test runs with keys=accept.
Rectangle {
	id: root
	color: "#2e2426"
	focus: true
	readonly property color textColor: "#eee4c4"
	readonly property color buttonColor: "#4a3c3f"
	readonly property int textSize: 18
	readonly property int logTextSize: 14
	readonly property int gap: 12
	readonly property int buttonWidth: 160
	readonly property int buttonHeight: 56

	Keys.onPressed: (event) => {
		test.qtKey(event.key, true, event.isAutoRepeat)
		event.accepted = test.acceptQtKeys
	}
	Keys.onReleased: (event) => {
		test.qtKey(event.key, false, event.isAutoRepeat)
		event.accepted = test.acceptQtKeys
	}

	Column {
		anchors.fill: parent
		anchors.margins: root.gap
		spacing: root.gap

		Row {
			spacing: root.gap
			Rectangle {
				width: root.buttonWidth
				height: root.buttonHeight
				color: root.buttonColor
				Text { anchors.centerIn: parent; color: root.textColor; font.pixelSize: root.textSize; text: test.playing ? "Pause" : "Play" }
				MouseArea { anchors.fill: parent; onClicked: test.togglePlay() }
			}
			Text {
				anchors.verticalCenter: parent.verticalCenter
				color: root.textColor
				font.pixelSize: root.textSize
				text: "Track " + test.trackNumber + (test.playing ? ", playing" : ", paused")
					+ "\nbutton events " + test.buttonEvents + ", session commands " + test.sessionCommands
					+ ", Qt key presses " + test.qtKeyEvents
			}
		}

		Text {
			width: parent.width
			color: root.textColor
			font.pixelSize: root.logTextSize
			font.family: "monospace"
			wrapMode: Text.WrapAnywhere
			text: test.recentLines.join("\n")
		}
	}
}
