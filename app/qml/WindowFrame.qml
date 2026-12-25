import QtQuick

// window_frame.FrameBackdrop: the app's own window frame, drawn under everything in the window. Its face, in the
// theme background, covers the window but for the content opening, whose edges show the frame's body leaning toward
// the window's middle. The holder says where the opening is; the title bar above it and anything merged into the
// frame (the logo) move the window when dragged and maximize it on a double click.
Item {
	id: frame
	// window_frame.FRAME_ROUNDING: the opening's corners (corner_radius(8)).
	readonly property real frameRounding: 8
	// paint_control's body shade.
	readonly property int bodyDarkerPercent: 125

	// The opening (window coordinates): its top below the title bar, right of titleLeft; to the left of titleLeft
	// it starts at besideTop; it ends at footerTop and runs from leftColumnRight to rightColumnLeft (NaN for the
	// frame bands at the window's bottom and sides).
	property real titleHeight
	property real titleLeft
	property real besideTop
	property real footerTop: NaN
	property real leftColumnRight: NaN
	property real rightColumnLeft: NaN
	// FrameBackdrop.paintEvent: a dialog without a dark base has its frame in the panel shade (PANEL_SHADE) instead
	// of the background; the body is the face's colour darker.
	property color faceColor: Theme.background
	// TitleBar.mouseDoubleClickEvent: only a window with a maximize button maximizes on a double click.
	property bool canMaximize: true

	// The opening's corners, and the window's own: rounded alike by the Corner roundness (read here so both follow
	// it changing), and square while the window fills the screen. The window's corners are a change from the Python
	// app, whose frame is square.
	readonly property real openingRadius: {
		controls.cornerRoundness
		return (controls.revision, controls.cornerRadius(frame.frameRounding, frame.width, frame.height))
	}
	// Android's windows fill the screen and are not moved, resized or maximized by hand: no buttons, grips or title
	// bar drags there, and square corners.
	readonly property bool movesWindow: Qt.platform.os !== "android" && !touchLayoutForced
	readonly property bool fillsScreen: !frame.movesWindow || (frame.Window.window !== null
		&& (frame.Window.window.visibility === Window.Maximized || frame.Window.window.visibility === Window.FullScreen))
	readonly property real outerRadius: frame.fillsScreen ? 0 : frame.openingRadius
	// The holder's base under the opening stays this far inside the window's outline, with corners rounded to match:
	// where the face's rounded corners are partly see-through (antialiased), a base reaching them darkened the pixels.
	// The opening is at least a frame band (8) inside the outline, so the base still covers it.
	readonly property real baseInset: 4
	readonly property real baseRadius: Math.max(0, frame.outerRadius - frame.baseInset)
	readonly property var shapes: (controls.revision, controls.windowFrame(frame.width, frame.height, frame.titleHeight, frame.titleLeft,
		frame.besideTop, frame.footerTop, controls.surfaceDepth(), frame.openingRadius, frame.leftColumnRight,
		frame.rightColumnLeft, frame.outerRadius))

	// The opening's outline, to cut what is laid in it to its corners (OpeningCut); its svg is empty while there is none.
	readonly property var openingShape: frame.shapes.opening
	readonly property bool hasOpening: (frame.shapes.opening?.svg ?? "") !== ""

	FilledPath { pathData: frame.shapes.body; fill: controls.darker(frame.faceColor, frame.bodyDarkerPercent) }
	FilledPath { pathData: frame.shapes.face; fill: frame.faceColor }

	function toggleMaximized() {
		const window = frame.Window.window
		if (window.visibility === Window.Maximized)
			window.showNormal()
		else
			window.showMaximized()
	}

	// TitleBar.mousePressEvent and mouseDoubleClickEvent: the title bar moves the window; anything on it takes its
	// own presses first, since it is drawn above this.
	MouseArea {
		x: frame.titleLeft
		width: frame.width - frame.titleLeft
		height: frame.titleHeight
		enabled: frame.movesWindow
		onPressed: frame.Window.window.startSystemMove()
		onDoubleClicked: {
			if (frame.canMaximize)
				frame.toggleMaximized()
		}
	}
}
