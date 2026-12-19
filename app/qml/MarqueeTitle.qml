import QtQuick

// main.MarqueeTitle: one line of text kept inside a span of its width; when the text is wider than the span it waits,
// slides left and comes round again, a second copy following the first.
Item {
	id: marquee
	property string text
	property int pixelSize
	// The span the text shows in, from the left edge; and where the line's baseline is.
	property real spanLeft: 0
	property real spanRight: marquee.width
	property real textBaseline: 0

	// MarqueeTitle.span: kept inside the item, and the whole width when the span is too narrow to read.
	readonly property real leastSpan: 8
	readonly property real clampedLeft: Math.max(0, marquee.spanLeft)
	readonly property real clampedRight: Math.min(marquee.width, marquee.spanRight)
	readonly property bool spanUsable: marquee.clampedRight - marquee.clampedLeft > marquee.leastSpan
	readonly property real shownLeft: marquee.spanUsable ? marquee.clampedLeft : 0
	readonly property real shownRight: marquee.spanUsable ? marquee.clampedRight : marquee.width

	// MarqueeTitle.advance: a pause of 1.2 s, then 20 px a second, the copies 40 px apart.
	readonly property int pauseMs: 1200
	readonly property real pixelsPerSecond: 20
	readonly property real copyGap: 40
	readonly property int millisecondsPerSecond: 1000

	readonly property real textWidth: metrics.advanceWidth
	readonly property bool overflows: marquee.textWidth > marquee.shownRight - marquee.shownLeft
	readonly property real loopLength: marquee.textWidth + marquee.copyGap
	property real offset: 0

	TextMetrics {
		id: metrics
		font: firstCopy.font
		text: marquee.text
	}

	// MarqueeTitle.restart: a new title, a new size or becoming visible starts again from the pause.
	function restart() {
		scroll.stop()
		marquee.offset = 0
		if (marquee.overflows && marquee.visible)
			scroll.start()
	}
	onTextChanged: marquee.restart()
	onOverflowsChanged: marquee.restart()
	onWidthChanged: marquee.restart()
	onVisibleChanged: marquee.restart()
	Component.onCompleted: marquee.restart()

	SequentialAnimation {
		id: scroll
		loops: Animation.Infinite
		PauseAnimation { duration: marquee.pauseMs }
		NumberAnimation {
			target: marquee
			property: "offset"
			from: 0
			to: marquee.loopLength
			duration: marquee.loopLength / marquee.pixelsPerSecond * marquee.millisecondsPerSecond
		}
		PropertyAction { target: marquee; property: "offset"; value: 0 }
	}

	Item {
		x: marquee.shownLeft
		width: marquee.shownRight - marquee.shownLeft
		height: marquee.height
		clip: true
		Text {
			id: firstCopy
			x: -marquee.offset
			y: marquee.textBaseline - firstCopy.baselineOffset
			text: marquee.text
			color: Theme.text
			font.family: Theme.fontFamily
			font.pixelSize: marquee.pixelSize
			font.bold: Theme.interfaceBold
		}
		Text {
			visible: marquee.overflows
			x: marquee.loopLength - marquee.offset
			y: firstCopy.y
			text: marquee.text
			color: Theme.text
			font: firstCopy.font
		}
	}
}
