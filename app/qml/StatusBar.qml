import QtQuick

// status_bar.FadingStatusBar: the main window's status bar. showMessage shows a line for a while (15 s unless
// told otherwise; 0 keeps it until cleared), then the line fades out over half a second and the bar hides. While
// it shows, the bar takes its height from the bottom of the window (QMainWindow's status bar under the central
// widget), so the holder lifts what is above it by `room`.
Item {
	id: bar

	property string message: ""
	readonly property bool shown: bar.message !== ""
	// The room the bar takes at the bottom of the window while it shows.
	readonly property real room: bar.shown ? bar.barHeight : 0
	// The holder bumps it once the bar has moved in the window, so the line lands on Python's device pixel.
	property int placeRevision: 0

	readonly property int defaultTimeoutMs: 15000
	readonly property int fadeMs: 500
	function showMessage(text, timeoutMs) {
		const timeout = timeoutMs ?? bar.defaultTimeoutMs
		messageTimer.stop()
		fade.stop()
		bar.opacity = 1
		bar.message = text
		if (text !== "" && timeout > 0) {
			messageTimer.interval = timeout
			messageTimer.start()
		}
	}
	function clearMessage() {
		messageTimer.stop()
		fade.stop()
		bar.message = ""
		bar.opacity = 1
	}

	// QStatusBar::reformat: a strut of the font's height (or the size grip's, Fusion's 17 px, when taller), 3 px of
	// spacing above it and the layout's 2 px margin (measured, reference-app/dump_status_bar.py: 22 px at text size 8,
	// 25 at 16, 37 at 25).
	readonly property int sizeGripHeight: 17
	readonly property int spacingAbove: 3
	readonly property int marginBelow: 2
	readonly property var textMetrics: controls.fontMetrics(Theme.fontFamily, Theme.mainFontSize, Theme.interfaceBold)
	readonly property real barHeight: Math.max(bar.textMetrics.height, bar.sizeGripHeight) + bar.spacingAbove
		+ bar.marginBelow
	// QStatusBarPrivate::messageRect: the line starts 6 px in and stops 12 px short of the right edge, centred on
	// the bar's height.
	readonly property int messageLeft: 6
	readonly property int messageRightRoom: 12

	visible: bar.shown
	height: bar.barHeight

	Timer {
		id: messageTimer
		repeat: false
		onTriggered: fade.start()
	}
	NumberAnimation {
		id: fade
		target: bar
		property: "opacity"
		from: 1
		to: 0
		duration: bar.fadeMs
		onFinished: bar.clearMessage()
	}

	Item {
		x: bar.messageLeft
		width: Math.max(0, bar.width - bar.messageLeft - bar.messageRightRoom)
		height: bar.height
		clip: true
		Text {
			id: line
			topPadding: (bar.placeRevision, Theme.paintedLineOffset(line.mapToItem(null, 0, 0).y,
				(bar.height - bar.textMetrics.height) / 2, bar.Window.window !== null ? bar.Window.window.devicePixelRatio : 1))
			text: bar.message
			textFormat: Text.PlainText
			color: Theme.text
			font.family: Theme.fontFamily
			font.pixelSize: Theme.mainFontSize
			font.bold: Theme.interfaceBold
		}
	}
}
