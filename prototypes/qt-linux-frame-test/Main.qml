import QtQuick

// The app's custom frame on Linux (src/window_frame.py): a frameless window, a title bar that moves it, resize grips
// along every edge and corner, and title buttons. Sizes follow window_frame.py's constants.
Window {
	id: root

	readonly property int resizeGrip: 6            // window_frame.RESIZE_GRIP
	readonly property int titlePanelPadding: 5     // window_frame.TITLE_PANEL_PADDING
	readonly property int titleButtonFaceWidth: 30  // window_frame.TITLE_BUTTON_FACE
	readonly property int titleButtonFaceHeight: 18
	readonly property int surfaceMaxDepth: 4       // themes.SURFACE_MAX_DEPTH
	readonly property int titleBarHeight: 2 * titlePanelPadding + titleButtonFaceHeight + surfaceMaxDepth  // window_frame.TITLE_BAR_HEIGHT
	readonly property int titleTextIndent: 12      // window_frame.TITLE_TEXT_INDENT
	readonly property int titleButtonSpacing: 2    // window_frame.TITLE_BUTTON_SPACING
	readonly property int titleButtonRounding: 8   // window_frame.TITLE_BUTTON_ROUNDING (the test draws plain buttons)
	readonly property int logLineLimit: 40          // lines kept on screen; every line is also printed
	readonly property int startWidth: 900
	readonly property int startHeight: 600
	readonly property int smallestWidth: 360
	readonly property int smallestHeight: 240
	readonly property bool maximized: visibility === Window.Maximized
	readonly property color frameColor: "#3a3f47"
	readonly property color panelColor: "#23262b"
	readonly property color textColor: "#e8e8e8"
	readonly property color gripColor: "#40ffa040"  // tinted so the grips can be seen while trying them

	width: startWidth
	height: startHeight
	minimumWidth: smallestWidth
	minimumHeight: smallestHeight
	visible: true
	title: "Album Drive frame test"
	color: frameColor
	// The same hints as the app's WindowFrame: Qt.Window with FramelessWindowHint.
	flags: Qt.Window | Qt.FramelessWindowHint

	onVisibilityChanged: testLog.line("visibility " + ["hidden", "auto", "windowed", "minimized", "maximized", "full screen"][visibility])
	onActiveChanged: testLog.line(active ? "window active (in front)" : "window inactive (in the background)")
	onWidthChanged: sizeReport.restart()
	onHeightChanged: sizeReport.restart()

	Timer {
		id: sizeReport
		interval: 300  // report the size once a resize has settled, not on every step
		onTriggered: testLog.line("size " + root.width + " x " + root.height + " at " + root.x + ", " + root.y)
	}

	function toggleMaximized() {
		if (root.maximized)
			root.showNormal()
		else
			root.showMaximized()
	}

	// Content: the log, which also takes the keyboard focus so Qt's media key events can be seen.
	Rectangle {
		id: content
		anchors.fill: parent
		anchors.topMargin: root.titleBarHeight
		anchors.margins: root.maximized ? 0 : root.resizeGrip
		color: root.panelColor
		focus: true

		Keys.onPressed: function(event) {
			const mediaKeys = {
				[Qt.Key_MediaTogglePlayPause]: "MediaTogglePlayPause", [Qt.Key_MediaPlay]: "MediaPlay",
				[Qt.Key_MediaPause]: "MediaPause", [Qt.Key_MediaStop]: "MediaStop",
				[Qt.Key_MediaNext]: "MediaNext", [Qt.Key_MediaPrevious]: "MediaPrevious"
			}
			if (event.key in mediaKeys)
				testLog.line("Qt key event " + mediaKeys[event.key] + (event.isAutoRepeat ? " (repeat)" : ""))
		}

		ListModel { id: logLines }
		Connections {
			target: testLog
			function onAdded(line) {
				logLines.append({ text: line })
				if (logLines.count > root.logLineLimit)
					logLines.remove(0)
				logView.positionViewAtEnd()
			}
		}
		Column {
			anchors.fill: parent
			anchors.margins: root.titleTextIndent
			spacing: root.titleButtonSpacing
			Text {
				color: root.textColor
				text: "Move mode: " + moveMode + ". Try: drag the title bar, double-click it, drag every edge and corner, "
					+ "snap to the sides and corners, Meta+arrow keys, drag a maximized window off, the title buttons. "
					+ "Media keys: press play/pause with this window in front, then with another window in front."
				wrapMode: Text.Wrap
				width: parent.width
			}
			ListView {
				id: logView
				width: parent.width
				height: parent.height - y
				clip: true
				model: logLines
				delegate: Text { color: root.textColor; text: model.text; font.family: "monospace" }
			}
		}
	}

	// Title bar: presses on it move the window; the buttons on it are controls and do not.
	Rectangle {
		id: titleBar
		x: 0
		y: 0
		width: parent.width
		height: root.titleBarHeight
		color: root.frameColor

		Text {
			anchors.verticalCenter: parent.verticalCenter
			x: root.titleTextIndent
			color: root.textColor
			text: root.title + " (" + Qt.platform.pluginName + ")"
		}

		// As window_frame.TitleBar.mousePressEvent: the move starts on the press (move=press, the app's way).
		MouseArea {
			anchors.fill: parent
			enabled: moveMode === "press"
			acceptedButtons: Qt.LeftButton
			onPressed: testLog.line("title press: startSystemMove " + (root.startSystemMove() ? "accepted" : "refused"))
			onDoubleClicked: { testLog.line("title double-click"); root.toggleMaximized() }
		}
		// The way Qt's documentation suggests: start the move once the pointer is dragged, so clicks stay clicks.
		DragHandler {
			enabled: moveMode === "drag"
			target: null
			onActiveChanged: if (active) testLog.line("title drag: startSystemMove " + (root.startSystemMove() ? "accepted" : "refused"))
		}
		TapHandler {
			enabled: moveMode === "drag"
			onDoubleTapped: { testLog.line("title double-click"); root.toggleMaximized() }
		}

		Row {
			anchors.right: parent.right
			anchors.rightMargin: root.titlePanelPadding
			anchors.verticalCenter: parent.verticalCenter
			spacing: root.titleButtonSpacing
			Repeater {
				model: [
					{ name: "minimize", label: "–" },
					{ name: "maximize", label: root.maximized ? "❐" : "□" },
					{ name: "close", label: "✕" }
				]
				delegate: Rectangle {
					required property var modelData
					width: root.titleButtonFaceWidth
					height: root.titleButtonFaceHeight
					radius: root.titleButtonRounding / 2
					color: buttonArea.pressed ? root.panelColor : Qt.lighter(root.frameColor, 1.4)
					Text { anchors.centerIn: parent; color: root.textColor; text: modelData.label }
					MouseArea {
						id: buttonArea
						anchors.fill: parent
						onClicked: {
							testLog.line("button " + modelData.name)
							if (modelData.name === "minimize")
								root.showMinimized()
							else if (modelData.name === "maximize")
								root.toggleMaximized()
							else
								root.close()
						}
					}
				}
			}
		}
	}

	// Resize grips, as window_frame.WindowFrame.place: 6 px along each edge, 6 x 6 px corners, hidden when maximized.
	Repeater {
		model: [
			{ name: "left", edges: Qt.LeftEdge, cursor: Qt.SizeHorCursor },
			{ name: "right", edges: Qt.RightEdge, cursor: Qt.SizeHorCursor },
			{ name: "top", edges: Qt.TopEdge, cursor: Qt.SizeVerCursor },
			{ name: "bottom", edges: Qt.BottomEdge, cursor: Qt.SizeVerCursor },
			{ name: "top left", edges: Qt.TopEdge | Qt.LeftEdge, cursor: Qt.SizeFDiagCursor },
			{ name: "bottom right", edges: Qt.BottomEdge | Qt.RightEdge, cursor: Qt.SizeFDiagCursor },
			{ name: "top right", edges: Qt.TopEdge | Qt.RightEdge, cursor: Qt.SizeBDiagCursor },
			{ name: "bottom left", edges: Qt.BottomEdge | Qt.LeftEdge, cursor: Qt.SizeBDiagCursor }
		]
		delegate: Rectangle {
			required property var modelData
			readonly property bool onLeft: (modelData.edges & Qt.LeftEdge) !== 0
			readonly property bool onRight: (modelData.edges & Qt.RightEdge) !== 0
			readonly property bool onTop: (modelData.edges & Qt.TopEdge) !== 0
			readonly property bool onBottom: (modelData.edges & Qt.BottomEdge) !== 0
			readonly property bool corner: (onLeft || onRight) && (onTop || onBottom)
			visible: !root.maximized
			color: root.gripColor
			x: onRight ? root.width - root.resizeGrip : (onLeft ? 0 : root.resizeGrip)
			y: onBottom ? root.height - root.resizeGrip : (onTop ? 0 : root.resizeGrip)
			width: (onLeft || onRight) ? root.resizeGrip : root.width - 2 * root.resizeGrip
			height: (onTop || onBottom) ? root.resizeGrip : root.height - 2 * root.resizeGrip
			z: corner ? 2 : 1  // above the title bar, corners above edges
			MouseArea {
				anchors.fill: parent
				cursorShape: modelData.cursor
				acceptedButtons: Qt.LeftButton
				onPressed: testLog.line("grip " + modelData.name + ": startSystemResize "
					+ (root.startSystemResize(modelData.edges) ? "accepted" : "refused"))
			}
		}
	}
}
