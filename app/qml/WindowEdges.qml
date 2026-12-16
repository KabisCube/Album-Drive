import QtQuick

// The app frame's window buttons and resize grips (window_frame.TitleBar's buttons and ResizeGrip), over everything
// else in the window. The buttons keep to the top right of the title bar; the grips line the window's edges while it
// can be resized and is not maximized.
Item {
	id: edges
	required property WindowFrame frame
	// TitleBar(with_size_buttons=False): a dialog's bar has only the close button.
	property bool closeOnly: false
	readonly property bool maximized: edges.Window.window !== null && edges.Window.window.visibility === Window.Maximized

	// window_frame: FRAME_BAND (the buttons' gap to the window's right edge), TITLE_BUTTON_SPACING and RESIZE_GRIP.
	readonly property real frameBand: 8
	readonly property real buttonSpacing: 2
	readonly property real grip: 6

	Row {
		id: buttons
		x: edges.width - edges.frameBand - width
		y: 0
		spacing: edges.buttonSpacing
		TitleButton {
			visible: !edges.closeOnly
			iconName: "minimize"
			windowX: buttons.x + x
			viewWidth: edges.width
			onClicked: edges.Window.window.showMinimized()
		}
		TitleButton {
			visible: !edges.closeOnly
			iconName: edges.maximized ? "restore" : "maximize"
			windowX: buttons.x + x
			viewWidth: edges.width
			onClicked: edges.frame.toggleMaximized()
		}
		TitleButton {
			iconName: "close"
			highlighted: true
			windowX: buttons.x + x
			viewWidth: edges.width
			onClicked: edges.Window.window.close()
		}
	}

	// window_frame.GRIP_EDGES and GRIP_CURSORS, placed as WindowFrame.place does.
	Repeater {
		model: [
			{edges: Qt.LeftEdge, cursor: Qt.SizeHorCursor, x: 0, y: edges.grip, w: edges.grip, h: edges.height - 2 * edges.grip},
			{edges: Qt.RightEdge, cursor: Qt.SizeHorCursor, x: edges.width - edges.grip, y: edges.grip, w: edges.grip, h: edges.height - 2 * edges.grip},
			{edges: Qt.TopEdge, cursor: Qt.SizeVerCursor, x: edges.grip, y: 0, w: edges.width - 2 * edges.grip, h: edges.grip},
			{edges: Qt.BottomEdge, cursor: Qt.SizeVerCursor, x: edges.grip, y: edges.height - edges.grip, w: edges.width - 2 * edges.grip, h: edges.grip},
			{edges: Qt.TopEdge | Qt.LeftEdge, cursor: Qt.SizeFDiagCursor, x: 0, y: 0, w: edges.grip, h: edges.grip},
			{edges: Qt.TopEdge | Qt.RightEdge, cursor: Qt.SizeBDiagCursor, x: edges.width - edges.grip, y: 0, w: edges.grip, h: edges.grip},
			{edges: Qt.BottomEdge | Qt.LeftEdge, cursor: Qt.SizeBDiagCursor, x: 0, y: edges.height - edges.grip, w: edges.grip, h: edges.grip},
			{edges: Qt.BottomEdge | Qt.RightEdge, cursor: Qt.SizeFDiagCursor, x: edges.width - edges.grip, y: edges.height - edges.grip, w: edges.grip, h: edges.grip}
		]
		delegate: MouseArea {
			required property var modelData
			visible: !edges.maximized
			x: modelData.x
			y: modelData.y
			width: modelData.w
			height: modelData.h
			cursorShape: modelData.cursor
			onPressed: edges.Window.window.startSystemResize(modelData.edges)
		}
	}
}
