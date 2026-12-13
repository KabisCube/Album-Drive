import QtQuick

// main.TimelineSlider: the seek bar. A rounded groove in the rail colour, filled in the accent colour up to the
// knob's middle, the time played written across it (in the rail colour over the filled part and the accent colour
// over the rest), and a raised knob. Pressing anywhere jumps there; the track is moved on press and on release, and
// while the knob is held the bar shows where it is instead of the playing position.
Item {
	id: timeline
	// Set by the holder: the bar's left edge in the window and the window's width, for the knob's lean.
	required property real windowX
	required property real viewWidth
	property int minimum: 0
	property int maximum: 0
	property int value: 0
	signal seekRequested(int value)

	// set_groove_height: the groove is as tall as the skip buttons' faces (TRANSPORT_SKIP_HEIGHT); the handle is
	// that plus room for the knob's headroom and shadow.
	readonly property real grooveHeight: 32
	readonly property real handleExtraWidth: 28
	readonly property real handleExtraHeight: 16
	readonly property real handleWidth: timeline.grooveHeight + timeline.handleExtraWidth
	readonly property real handleHeight: timeline.grooveHeight + timeline.handleExtraHeight
	// themes.CONTROL_HEADROOM, on both sides of the knob's face and above it.
	readonly property real headroom: 12
	readonly property real millisecondsPerSecond: 1000
	readonly property int secondsPerMinute: 60
	readonly property int secondsPerHour: 3600

	property bool held: false
	property int heldValue: 0
	readonly property int shownValue: timeline.held ? timeline.heldValue : timeline.value
	readonly property int span: Math.max(1, timeline.width - timeline.handleWidth)
	readonly property int handleX: controls.sliderPosition(timeline.minimum, timeline.maximum, timeline.shownValue,
		timeline.width - timeline.handleWidth)
	// QRect.center() of the handle: whole pixels, rounding down.
	readonly property int handleCenter: timeline.handleX + Math.floor((timeline.handleWidth - 1) / 2)

	// paintEvent: the groove is inset so the knob's face lines up with its ends.
	readonly property real knobWidth: Math.max(1, Math.min(timeline.handleWidth - 2 * timeline.headroom,
		timeline.handleHeight - timeline.headroom))
	readonly property real grooveInset: (timeline.handleWidth - timeline.knobWidth) / 2
	readonly property rect groove: Qt.rect(timeline.grooveInset, (timeline.height - timeline.grooveHeight) / 2,
		Math.max(1, timeline.width - 2 * timeline.grooveInset), timeline.grooveHeight)
	readonly property real grooveRadius: controls.cornerRadius(timeline.grooveHeight / 2, timeline.groove.width,
		timeline.groove.height)
	readonly property real fillRight: timeline.handleCenter

	// color_rules.timeline_colors with the theme's rail colour.
	readonly property color unfilledColor: Theme.backgroundAccent
	readonly property color filledColor: Theme.accent

	// main.time_text
	function timeText(milliseconds) {
		const seconds = Math.max(0, Math.floor(milliseconds / timeline.millisecondsPerSecond))
		const hours = Math.floor(seconds / timeline.secondsPerHour)
		const minutes = Math.floor(seconds % timeline.secondsPerHour / timeline.secondsPerMinute)
		const rest = seconds % timeline.secondsPerMinute
		const twoDigits = (number) => (number < 10 ? "0" : "") + number
		return hours > 0 ? hours + ":" + twoDigits(minutes) + ":" + twoDigits(rest) : minutes + ":" + twoDigits(rest)
	}
	readonly property var timePath: controls.textPath(timeline.timeText(timeline.shownValue), Theme.fontFamily,
		Theme.timelineFontSize, timeline.width / 2, timeline.height / 2)

	// seek_to_point
	function valueAt(pointX) {
		const position = Math.max(0, Math.min(timeline.span, controls.pythonRound(pointX - timeline.handleWidth / 2)))
		return controls.sliderValue(timeline.minimum, timeline.maximum, position, timeline.span)
	}

	// The groove and its filled part, clipped to the groove's rounded shape.
	Rectangle {
		x: timeline.groove.x
		y: timeline.groove.y
		width: timeline.groove.width
		height: timeline.groove.height
		radius: timeline.grooveRadius
		color: timeline.unfilledColor
	}
	Item {
		x: timeline.groove.x
		y: timeline.groove.y
		width: Math.max(0, timeline.fillRight - timeline.groove.x)
		height: timeline.groove.height
		clip: true
		Rectangle {
			width: timeline.groove.width
			height: timeline.groove.height
			radius: timeline.grooveRadius
			color: timeline.filledColor
		}
	}

	// The time: over the filled part in the rail colour, over the rest in the accent colour.
	Item {
		x: timeline.groove.x
		y: timeline.groove.y
		width: Math.max(0, timeline.fillRight - timeline.groove.x)
		height: timeline.groove.height
		clip: true
		FilledPath {
			x: -timeline.groove.x
			y: -timeline.groove.y
			pathData: timeline.timePath
			fill: timeline.unfilledColor
		}
	}
	Item {
		x: timeline.fillRight
		y: timeline.groove.y
		width: Math.max(0, timeline.groove.x + timeline.groove.width - timeline.fillRight)
		height: timeline.groove.height
		clip: true
		FilledPath {
			x: -timeline.fillRight
			y: -timeline.groove.y
			pathData: timeline.timePath
			fill: timeline.filledColor
		}
	}

	RaisedKnob {
		x: timeline.handleX
		y: 0
		width: timeline.handleWidth
		height: timeline.handleHeight
		windowX: timeline.windowX + timeline.handleX
		viewWidth: timeline.viewWidth
		color: Theme.accent
	}

	MouseArea {
		anchors.fill: parent
		onPressed: (mouse) => {
			timeline.heldValue = timeline.valueAt(mouse.x)
			timeline.held = true
			timeline.seekRequested(timeline.heldValue)
		}
		onPositionChanged: (mouse) => {
			if (timeline.held)
				timeline.heldValue = timeline.valueAt(mouse.x)
		}
		onReleased: (mouse) => {
			timeline.heldValue = timeline.valueAt(mouse.x)
			timeline.seekRequested(timeline.heldValue)
			timeline.held = false
		}
		onCanceled: timeline.held = false
	}
}
