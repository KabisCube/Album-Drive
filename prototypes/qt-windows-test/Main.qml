import QtQuick

// A window in Album Drive's own frame: a band in the theme's background around every edge, widening into the title
// bar at the top, with the window buttons on the right and a control resting in the bar (the app puts its search
// and view controls there). The content holds a small player whose state the taskbar thumbnail buttons mirror.
Item {
	id: root

	// Theme (the dark theme from the animation test's scene)
	readonly property color frameColor: "#2e2426"
	readonly property color accentColor: "#815948"
	readonly property color highlightColor: "#d77341"
	readonly property color contentColor: "#1c1617"
	readonly property color textColor: "#bfa799"

	// Frame layout (src/window_frame.py)
	readonly property int frameBand: 8                       // FRAME_BAND
	readonly property int frameRounding: 8                   // FRAME_ROUNDING
	readonly property int titleBarHeight: 2 * 5 + 18 + 4     // TITLE_BAR_HEIGHT: padding, button face, surface depth
	readonly property int titleTextIndent: 12                // TITLE_TEXT_INDENT
	readonly property int titleButtonSpacing: 2              // TITLE_BUTTON_SPACING

	// Player
	readonly property int trackCount: 3
	property int track: 0
	property bool playing: false
	readonly property bool maximized: Window.window ? Window.window.visibility === Window.Maximized : false

	function updateTaskbar() {
		if (taskbar)
			taskbar.update(root.playing, root.track > 0, true, root.track < root.trackCount - 1)
	}
	onPlayingChanged: updateTaskbar()
	onTrackChanged: updateTaskbar()
	Component.onCompleted: {
		if (nativeFrame)
			nativeFrame.titleBar = titleBar
		updateTaskbar()
	}

	Connections {
		target: taskbar
		function onPreviousClicked() { root.track = Math.max(0, root.track - 1) }
		function onPlayClicked() { root.playing = !root.playing }
		function onNextClicked() { root.track = Math.min(root.trackCount - 1, root.track + 1) }
	}

	Rectangle {
		objectName: "frame"
		anchors.fill: parent
		color: root.frameColor
	}

	Rectangle {
		id: content
		objectName: "content"
		x: root.frameBand
		y: root.titleBarHeight
		width: parent.width - 2 * root.frameBand
		height: parent.height - root.titleBarHeight - root.frameBand
		radius: root.frameRounding
		color: root.contentColor

		Column {
			anchors.centerIn: parent
			spacing: 16
			Text {
				anchors.horizontalCenter: parent.horizontalCenter
				text: "Track " + (root.track + 1) + " of " + root.trackCount + (root.playing ? " - playing" : " - paused")
				color: root.textColor
				font.pixelSize: 18
			}
			Row {
				anchors.horizontalCenter: parent.horizontalCenter
				spacing: 12
				TitleButton {
					objectName: "previousButton"
					label: "Previous"
					implicitWidth: 90
					implicitHeight: 34
					faceColor: root.accentColor
					enabled: root.track > 0
					onClicked: root.track = root.track - 1
				}
				TitleButton {
					objectName: "playButton"
					label: root.playing ? "Pause" : "Play"
					implicitWidth: 90
					implicitHeight: 34
					faceColor: root.highlightColor
					onClicked: root.playing = !root.playing
				}
				TitleButton {
					objectName: "nextButton"
					label: "Next"
					implicitWidth: 90
					implicitHeight: 34
					faceColor: root.accentColor
					enabled: root.track < root.trackCount - 1
					onClicked: root.track = root.track + 1
				}
			}
			Text {
				anchors.horizontalCenter: parent.horizontalCenter
				text: "Drag the title bar or the edges, snap to the screen sides,\ndouble-click the title bar, and use the taskbar thumbnail buttons."
				horizontalAlignment: Text.AlignHCenter
				color: root.textColor
				opacity: 0.7
				font.pixelSize: 13
			}
		}
	}

	Item {
		id: titleBar
		objectName: "titleBar"
		width: parent.width
		height: root.titleBarHeight

		Text {
			objectName: "titleText"
			x: root.titleTextIndent
			anchors.verticalCenter: parent.verticalCenter
			text: "Album Drive - Windows frame test - " + rendererName
			color: root.textColor
			font.pixelSize: 13
		}

		// A control resting in the bar: a press on it goes to it rather than moving the window.
		Rectangle {
			id: titleControl
			objectName: "titleControl"
			anchors.centerIn: parent
			width: 160
			height: 20
			radius: 10
			color: titleControlArea.pressed ? root.highlightColor : root.accentColor
			Text {
				anchors.centerIn: parent
				text: "control in the title bar"
				color: root.frameColor
				font.pixelSize: 11
			}
			MouseArea {
				id: titleControlArea
				anchors.fill: parent
			}
		}

		Row {
			anchors.right: parent.right
			anchors.rightMargin: root.frameBand
			y: 5
			spacing: root.titleButtonSpacing
			TitleButton {
				objectName: "minimizeButton"
				label: "_"
				faceColor: root.accentColor
				onClicked: Window.window.showMinimized()
			}
			TitleButton {
				objectName: "maximizeButton"
				label: root.maximized ? "[ ]" : "[]"
				faceColor: root.accentColor
				onClicked: root.maximized ? Window.window.showNormal() : Window.window.showMaximized()
			}
			TitleButton {
				objectName: "closeButton"
				label: "X"
				faceColor: root.highlightColor
				onClicked: Window.window.close()
			}
		}
	}
}
