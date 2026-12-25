import QtQuick

// A dialog shown in the main window instead of a window of its own (the user's design: the settings replace the
// main interface while they are open, so there is only ever one window). It covers the whole window: its own frame
// in the app's frame style, the title written as the logo is and where the logo is, and the content inside. The
// holder keeps the window's own buttons and resize grips above it. With the system's frame there is no frame or
// title, only the content on the base. The same holder interface as FramedWindow: contentLeft, contentTop,
// contentRight and contentBottom, the frame's footer and merged columns, accept and reject.
Item {
	id: page
	required property bool appFrame
	property string title: ""
	// themes.has_dark_base: the content on the darker panel base, the frame in the background (as FramedWindow).
	property bool darkBase: false
	// The frame's opening (WindowFrame): a footer the frame grows up around, and the columns merged into its left
	// and right bands.
	property alias footerTop: frame.footerTop
	property alias leftColumnRight: frame.leftColumnRight
	property alias rightColumnLeft: frame.rightColumnLeft
	default property alias content: body.data
	// Kept for the holder: the narrowest the content lays out in.
	property real minimumWidth: 0
	signal accepted()
	signal rejected()
	// The window's frames, for timing checks (Drive.qml).
	signal frameSwapped()
	// FramedWindow's contentItem: popups and pictures take the page.
	readonly property Item contentItem: page

	// The title as the logo is drawn (set by the holder from its logo): the lettering's box and its middle across it.
	property rect letteringRect: Qt.rect(0, 0, 0, 0)
	property real letteringCenter: 0
	// Where the title's first letter starts in the window (the holder's logo's first letter), or NaN to centre it.
	property real letteringLeft: NaN
	// Where its baseline is in the window (the holder's logo's), or NaN to centre it down.
	property real letteringBaseline: NaN
	// The frame's opening, to cut the page laid in it to its rounded corners (OpeningCut).
	readonly property var openingShape: frame.openingShape
	readonly property bool cutsToOpening: page.appFrame && frame.hasOpening
	// The title bar: as tall as the holder's title band beside its logo, so the title fits above the opening.
	property real titleBarHeight: 32

	// window_frame: FRAME_BAND and TITLE_CONTENT_OVERLAP.
	readonly property real frameBand: 8
	readonly property real titleContentOverlap: 8
	readonly property real contentLeft: page.appFrame ? page.frameBand : 0
	readonly property real contentRight: page.contentLeft
	readonly property real contentTop: page.appFrame ? page.titleBarHeight - page.titleContentOverlap : 0
	readonly property real contentBottom: page.appFrame && isNaN(page.footerTop) ? page.frameBand : 0

	function accept() {
		page.visible = false
		page.accepted()
	}
	function reject() {
		page.visible = false
		page.rejected()
	}

	// Keyboard focus stays inside the page while it shows (KeyboardFocus.trap), as it stayed inside Python's dialog;
	// the page holds it until Tab gives it to a control.
	function claimFocus() {
		if (page.visible) {
			KeyboardFocus.trap = page
			page.forceActiveFocus(Qt.OtherFocusReason)
		} else if (KeyboardFocus.trap === page) {
			KeyboardFocus.trap = null
		}
	}
	onVisibleChanged: page.claimFocus()
	Component.onCompleted: page.claimFocus()
	Component.onDestruction: if (KeyboardFocus.trap === page) KeyboardFocus.trap = null
	// Escape and Android's Back, when nothing inside the page used them (QDialog.keyPressEvent); the holder decides.
	signal escaped(bool back)
	Keys.onPressed: (event) => {
		KeyboardFocus.handleTab(page, event)
		if (event.key === Qt.Key_Escape || event.key === Qt.Key_Back) {
			event.accepted = true
			page.escaped(event.key === Qt.Key_Back)
		}
	}

	Connections {
		target: page.Window.window
		function onFrameSwapped() { page.frameSwapped() }
	}

	// Nothing under the page takes presses or the wheel while it shows.
	MouseArea {
		anchors.fill: parent
		acceptedButtons: Qt.AllButtons
		onWheel: (wheel) => { wheel.accepted = true }
	}
	Rectangle {
		anchors.fill: parent
		anchors.margins: page.appFrame ? frame.baseInset : 0
		color: page.darkBase ? Theme.panel : Theme.background
		radius: page.appFrame ? frame.baseRadius : 0
	}
	WindowFrame {
		id: frame
		anchors.fill: parent
		visible: page.appFrame
		titleHeight: page.titleBarHeight
		titleLeft: 0
		besideTop: page.titleBarHeight
		faceColor: page.darkBase ? Theme.background : Theme.panel
	}
	Logo {
		visible: page.appFrame
		name: page.title
		x: page.letteringRect.x
		y: page.letteringRect.y
		width: page.letteringRect.width
		height: page.letteringRect.height
		letteringCenter: page.letteringCenter
		letteringLeft: page.letteringLeft - page.letteringRect.x
		baselineY: page.letteringBaseline - page.letteringRect.y
		// The title's letters may reach below the app's name's (its descenders): it is not cut to the logo's rect.
		clipped: false
	}
	Item {
		id: body
		anchors.fill: parent
	}
}
