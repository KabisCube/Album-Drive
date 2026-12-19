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

	// set_groove_height: the groove is as tall as the skip buttons' faces (set by the holder); the handle is that
	// plus room for the knob's headroom and shadow.
	property real grooveHeight: 32
	readonly property real handleExtraWidth: 28
	readonly property real handleExtraHeight: 16
	// The handle's "margin: -14px 0 -2px 0": its top this far above the groove's.
	readonly property real handleAboveGroove: 14
	readonly property real handleWidth: timeline.grooveHeight + timeline.handleExtraWidth
	readonly property real handleHeight: timeline.grooveHeight + timeline.handleExtraHeight
	// themes.CONTROL_HEADROOM, on both sides of the knob's face and above it.
	readonly property real headroom: 12
	readonly property real millisecondsPerSecond: 1000
	readonly property int secondsPerMinute: 60
	readonly property int secondsPerHour: 3600

	property bool held: false
	property int heldValue: 0

	// The keyboard (the user's design, 2026-12-19; Python's timeline takes the focus, and its arrows only move the
	// knob shown): a stop of the focus chain while there is a track. The arrows move the focus on to the next control
	// (KeyboardFocus.toward) until Space, Return or Enter start an edit; then Left and Right (and Down and Up) move the
	// knob seekStepMs, Page Up and Page Down seekPageMs, Home and End to the ends, and Escape, Space, Return or Enter
	// seek there and go back. The bar keeps Space and Escape from the window's shortcuts (play and pause, back) for
	// that. Leaving it (Tab, a press elsewhere) seeks too.
	activeFocusOnTab: timeline.maximum > 0 || timeline.activeFocus
	readonly property int seekStepMs: 5000
	readonly property int seekPageMs: 30000
	property bool editing: false
	function finishEdit() {
		timeline.editing = false
		timeline.seekRequested(timeline.heldValue)
		timeline.held = false
	}
	function isEditKey(event) {
		return event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter
			|| (timeline.editing && event.key === Qt.Key_Escape)
	}
	onActiveFocusChanged: if (!timeline.activeFocus && timeline.editing) timeline.finishEdit()
	Keys.onShortcutOverride: (event) => {
		if (timeline.isEditKey(event))
			event.accepted = true
	}
	Keys.onPressed: (event) => {
		KeyboardFocus.handleTab(timeline, event)
		if (event.accepted)
			return
		if (timeline.isEditKey(event)) {
			event.accepted = true
			if (event.isAutoRepeat)
				return
			if (timeline.editing) {
				timeline.finishEdit()
			} else {
				timeline.heldValue = timeline.value
				timeline.held = true
				timeline.editing = true
			}
			return
		}
		if (!timeline.editing) {
			KeyboardFocus.toward(timeline, event)
			return
		}
		let wanted = timeline.heldValue
		switch (event.key) {
		case Qt.Key_Left: case Qt.Key_Down: wanted -= timeline.seekStepMs; break
		case Qt.Key_Right: case Qt.Key_Up: wanted += timeline.seekStepMs; break
		case Qt.Key_PageDown: wanted -= timeline.seekPageMs; break
		case Qt.Key_PageUp: wanted += timeline.seekPageMs; break
		case Qt.Key_Home: wanted = timeline.minimum; break
		case Qt.Key_End: wanted = timeline.maximum; break
		default: return
		}
		event.accepted = true
		timeline.heldValue = Math.max(timeline.minimum, Math.min(timeline.maximum, wanted))
	}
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
	readonly property real grooveRadius: (controls.revision, controls.cornerRadius(timeline.grooveHeight / 2, timeline.groove.width,
		timeline.groove.height))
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
		Theme.timelineFontSize, timeline.width / 2, timeline.height / 2, Theme.interfaceBold)

	// seek_to_point
	function valueAt(pointX) {
		const position = Math.max(0, Math.min(timeline.span, controls.pythonRound(pointX - timeline.handleWidth / 2)))
		return controls.sliderValue(timeline.minimum, timeline.maximum, position, timeline.span)
	}

	// The groove and its filled part, each the groove's rounded shape on its side of the fill's end.
	SplitGroove {
		area: timeline.groove
		radius: timeline.grooveRadius
		splitX: timeline.fillRight
		filledColor: timeline.filledColor
		railColor: timeline.unfilledColor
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
		id: knob
		x: timeline.handleX
		y: timeline.groove.y - timeline.handleAboveGroove
		width: timeline.handleWidth
		height: timeline.handleHeight
		windowX: timeline.windowX + timeline.handleX
		viewWidth: timeline.viewWidth
		color: Theme.accent
	}

	// The keyboard focus: across the middle half of the knob's face, near its bottom (as the volume's); across the
	// whole face while editing.
	readonly property real knobUnderlineShare: timeline.editing ? 1 : 0.5
	readonly property real faceBottomGap: 2
	FocusUnderline {
		visible: KeyboardFocus.shows(timeline)
		readonly property rect face: knob.shapes.faceRect
		start: knob.x + face.x + face.width * (1 - timeline.knobUnderlineShare) / 2
		span: face.width * timeline.knobUnderlineShare
		lineBottom: Infinity
		floor: knob.y + face.y + face.height - timeline.faceBottomGap
		color: Theme.backgroundAccent
	}

	MouseArea {
		anchors.fill: parent
		onPressed: (mouse) => {
			// A press takes over from an edit, and gives the bar the focus without showing it.
			timeline.editing = false
			KeyboardFocus.press(timeline)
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
