import QtQuick

// A dialog with the app's own frame (window_frame.use_app_frame on a QDialog): a window of its own whose frame has a
// title bar with only the close button and the window's title in it, and resize grips. With the system's frame the
// system draws the frame instead. Its content goes inside; the holder places it from contentLeft, contentTop and
// contentRight, and from contentBottom when the frame has no footer.
Window {
	id: dialog
	required property bool appFrame
	// themes.has_dark_base: the settings window's content sits on the darker panel base and its frame is in the
	// background; another dialog's frame is in the panel shade (FrameBackdrop.paintEvent) around content on the
	// background.
	property bool darkBase: false
	// The content's background and the title's colour, which a dialog's own style sheet can change (the recap's
	// pages: `#recap { background }` and `QLabel { color }`, which reaches the title bar's label too).
	property color baseColor: dialog.darkBase ? Theme.panel : Theme.background
	property color titleColor: Theme.text
	// The frame's opening (WindowFrame): a footer the frame grows up around (set_footer), and the columns merged
	// into its left and right bands (merge_side, merge_right).
	property alias footerTop: frame.footerTop
	property alias leftColumnRight: frame.leftColumnRight
	property alias rightColumnLeft: frame.rightColumnLeft
	// The opening's top: below the title bar, or lower when the dialog puts more on the frame above it (the metadata
	// editor's heading, as the settings window's title band).
	property real openingTop: dialog.titleBarHeight
	default property alias content: body.data
	// QDialog.accept and reject; closing the window rejects it.
	signal accepted()
	signal rejected()

	// window_frame: FRAME_BAND, TITLE_BAR_HEIGHT, TITLE_CONTENT_OVERLAP and TITLE_TEXT_INDENT.
	readonly property real frameBand: 8
	readonly property real titleBarHeight: 32
	readonly property real titleContentOverlap: 8
	readonly property real titleTextIndent: 12
	// WindowFrame.set_content_top: the frame's margins around the window's own layout (none with the system's
	// frame); with a footer there is none below it.
	readonly property real contentLeft: dialog.appFrame ? dialog.frameBand : 0
	readonly property real contentRight: dialog.contentLeft
	readonly property real contentTop: dialog.appFrame ? dialog.titleBarHeight - dialog.titleContentOverlap : 0
	readonly property real contentBottom: dialog.appFrame && isNaN(dialog.footerTop) ? dialog.frameBand : 0

	flags: dialog.appFrame ? Qt.Dialog | Qt.FramelessWindowHint : Qt.Dialog

	// responsive.ScreenFit: a dialog opens at its preferred size (fitWidth, fitHeight) within the screen's available
	// room; on Android, a screen narrower than NARROW_WIDTH either way round is filled (setGeometry of the available
	// room, which is what maximized is).
	property real fitWidth: 0
	property real fitHeight: 0
	readonly property real narrowWidth: 640
	readonly property size screenRoom: windowPlace.availableSize(dialog.transientParent)
	readonly property bool fillsScreen: Qt.platform.os === "android"
		&& Math.min(dialog.screenRoom.width, dialog.screenRoom.height) < dialog.narrowWidth
	width: Math.min(dialog.fitWidth, dialog.screenRoom.width)
	height: Math.min(dialog.fitHeight, dialog.screenRoom.height)
	onVisibleChanged: {
		if (dialog.visible && dialog.fillsScreen)
			dialog.showMaximized()
	}
	// With the app's frame the window is see-through, so its rounded corners show the desktop past them.
	color: "transparent"

	// A dialog that ends in its own time (the recap fades its music out first, RecapDialog.done): accept, reject and
	// closing the window only ask (finishAsked), and finishNow ends it.
	property bool holdsFinish: false
	signal finishAsked(bool accepted)
	property bool finishing: false
	function finish(accepted) {
		if (dialog.holdsFinish)
			dialog.finishAsked(accepted)
		else
			dialog.finishNow(accepted)
	}
	function finishNow(accepted) {
		dialog.finishing = true
		dialog.close()
		dialog.finishing = false
		if (accepted)
			dialog.accepted()
		else
			dialog.rejected()
	}
	function accept() { dialog.finish(true) }
	function reject() { dialog.finish(false) }
	onClosing: (close) => {
		if (dialog.finishing)
			return
		if (dialog.holdsFinish) {
			close.accepted = false
			dialog.finishAsked(false)
			return
		}
		dialog.rejected()
	}

	// Holds the keyboard focus while no control has it, so Tab goes to KeyboardFocus (as the main window's).
	Item {
		id: keyCatcher
		focus: true
		Keys.onPressed: (event) => KeyboardFocus.handleTab(keyCatcher, event)
	}
	onActiveFocusItemChanged: {
		if (dialog.activeFocusItem === null || dialog.activeFocusItem === dialog.contentItem)
			Qt.callLater(() => {
				if (dialog.activeFocusItem === null || dialog.activeFocusItem === dialog.contentItem)
					keyCatcher.forceActiveFocus(Qt.OtherFocusReason)
			})
	}

	Rectangle {
		anchors.fill: parent
		anchors.margins: dialog.appFrame ? frame.baseInset : 0
		color: dialog.baseColor
		radius: dialog.appFrame ? frame.baseRadius : 0
	}
	WindowFrame {
		id: frame
		anchors.fill: parent
		visible: dialog.appFrame
		titleHeight: dialog.openingTop
		titleLeft: 0
		// FrameBackdrop.paintEvent: nothing is merged into a dialog's title bar.
		besideTop: Math.max(dialog.frameBand, dialog.openingTop)
		faceColor: dialog.darkBase ? Theme.background : Theme.panel
		canMaximize: false
	}
	// TitleBar's title label: the window's title in the main font, left in the bar past its margin; QPainter's
	// drawText centres a line of the font's height (QFontMetrics, a pixel less than Text's own line) on the bar.
	Text {
		visible: dialog.appFrame
		x: dialog.titleTextIndent
		y: (dialog.titleBarHeight - controls.fontMetrics(Theme.fontFamily, Theme.mainFontSize, Theme.interfaceBold).height) / 2
		text: dialog.title
		color: dialog.titleColor
		font.family: Theme.fontFamily
		font.pixelSize: Theme.mainFontSize
		font.bold: Theme.interfaceBold
	}
	Item {
		id: body
		anchors.fill: parent
	}
	WindowEdges {
		anchors.fill: parent
		visible: dialog.appFrame && frame.movesWindow
		frame: frame
		closeOnly: true
	}

	RaisedToolTip {}
}
