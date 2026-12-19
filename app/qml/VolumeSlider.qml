import QtQuick

// themes.ThemeSlider, as the volume and the album size: a thin rounded groove in the rail colour, filled up to the knob's middle in the
// accent colour 5% darker, and a raised knob. Pressing anywhere jumps there and dragging follows the pointer.
// The value is a percentage; the music plays at its square (audio_levels.volume_gain).
Item {
	id: slider
	// The knob's deepest (Python's maxThickness): capped by the album header on the title bar.
	property real maxDepth: Infinity
	// Set by the holder: the slider's left edge in the window and the window's width, for the knob's lean.
	required property real windowX
	required property real viewWidth
	// The range: the volume's percentage by default; the album size slider sets its own.
	property int minimum: 0
	property int maximum: 100
	property int value: 0
	signal moved(int value)
	// QAbstractSlider.isSliderDown: held by the pointer.
	readonly property bool dragging: pointer.pressed
	// False lets presses through to what is behind (WA_TransparentForMouseEvents), without the disabled look.
	property bool interactive: true

	// QSlider's keys (QAbstractSlider.keyPressEvent): the arrows move it a single step, Page Up and Page Down a page
	// (QAbstractSlider's default page step), Home and End to the ends. A press gives it the focus too
	// (ThemeSlider.mousePressEvent: setFocus(Qt.MouseFocusReason)).
	property int singleStep: 1
	property int pageStep: 10
	activeFocusOnTab: slider.interactive
	// The edit mode (the user's design, 2026-12-19; set by the holder, the transport's volume): the arrows move the
	// focus on to the next control (KeyboardFocus.toward) until Space, Return or Enter start an edit; then they move
	// the knob, the value changing at once (the user's choice, so the volume is heard as it is set), and Escape,
	// Space, Return or Enter go back. The slider keeps Space and Escape from the window's shortcuts (play and pause,
	// back) for that.
	property bool editToChange: false
	// The arrows outside an edit, when the holder steps its own controls (the right-click menu's rows); else the
	// focus moves on to the next control that way.
	property var navigate: null
	property bool editing: false
	property int editValue: 0
	readonly property int shownValue: slider.editing ? slider.editValue : slider.value
	function finishEdit() {
		slider.editing = false
		if (slider.editValue !== slider.value)
			slider.moved(slider.editValue)
	}
	function isEditKey(event) {
		return event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter
			|| (slider.editing && event.key === Qt.Key_Escape)
	}
	onActiveFocusChanged: if (!slider.activeFocus && slider.editing) slider.finishEdit()
	Keys.onShortcutOverride: (event) => {
		if (slider.editToChange && slider.isEditKey(event))
			event.accepted = true
	}
	Keys.onPressed: (event) => {
		KeyboardFocus.handleTab(slider, event)
		if (event.accepted)
			return
		if (slider.editToChange) {
			if (slider.isEditKey(event)) {
				event.accepted = true
				if (event.isAutoRepeat)
					return
				if (slider.editing) {
					slider.finishEdit()
				} else {
					slider.editValue = slider.value
					slider.editing = true
				}
				return
			}
			if (!slider.editing) {
				if (slider.navigate !== null)
					slider.navigate(event)
				else
					KeyboardFocus.toward(slider, event)
				return
			}
		}
		let wanted = slider.shownValue
		switch (event.key) {
		case Qt.Key_Left: case Qt.Key_Down: wanted -= slider.singleStep; break
		case Qt.Key_Right: case Qt.Key_Up: wanted += slider.singleStep; break
		case Qt.Key_PageDown: wanted -= slider.pageStep; break
		case Qt.Key_PageUp: wanted += slider.pageStep; break
		case Qt.Key_Home: wanted = slider.minimum; break
		case Qt.Key_End: wanted = slider.maximum; break
		default: return
		}
		event.accepted = true
		wanted = Math.max(slider.minimum, Math.min(slider.maximum, wanted))
		if (slider.editing)
			slider.editValue = wanted
		if (wanted !== slider.value)
			slider.moved(wanted)
	}

	// ThemeSlider's style sheet: an 8 px groove and a 48 x 36 handle; the groove is inset by the headroom.
	readonly property real grooveHeight: 8
	readonly property real handleWidth: 48
	readonly property real handleHeight: 36
	readonly property real headroom: 12
	// themes.GROOVE_SHADE: the filled part is the accent this much darker; disabled_text_color for a disabled rail.
	readonly property int grooveShadePercent: 105
	readonly property int disabledDarkerPercent: 120

	readonly property int span: Math.max(1, slider.width - slider.handleWidth)
	readonly property int handleX: controls.sliderPosition(slider.minimum, slider.maximum, slider.shownValue,
		slider.width - slider.handleWidth)
	// QRect.center() of the handle: whole pixels, rounding down.
	readonly property int handleCenter: slider.handleX + Math.floor((slider.handleWidth - 1) / 2)
	readonly property rect groove: Qt.rect(slider.headroom, (slider.height - slider.grooveHeight) / 2,
		Math.max(1, slider.width - 2 * slider.headroom), slider.grooveHeight)
	readonly property real grooveRadius: (controls.revision, controls.grooveRadius(slider.groove.width, slider.groove.height))

	function shade(color, percent) {
		return slider.enabled ? color : controls.darker(color, percent)
	}
	// value_at
	function valueAt(pointX) {
		return controls.sliderValue(slider.minimum, slider.maximum,
			controls.pythonRound(pointX - slider.handleWidth / 2), slider.span)
	}
	function moveTo(pointX) {
		const value = slider.valueAt(pointX)
		if (value !== slider.value)
			slider.moved(value)
	}

	SplitGroove {
		area: slider.groove
		radius: slider.grooveRadius
		splitX: slider.handleCenter
		filledColor: slider.shade(controls.darker(Theme.accent, slider.grooveShadePercent), slider.disabledDarkerPercent)
		railColor: slider.shade(Theme.backgroundAccent, slider.disabledDarkerPercent)
	}

	RaisedKnob {
		id: knob
		x: slider.handleX
		y: 0
		width: slider.handleWidth
		height: slider.handleHeight
		windowX: slider.windowX + slider.handleX
		viewWidth: slider.viewWidth
		maxDepth: slider.maxDepth
		color: Theme.accent
	}

	// The keyboard focus: across the middle half of the knob's face, near its bottom; across the whole face while
	// editing.
	readonly property real knobUnderlineShare: slider.editing ? 1 : 0.5
	readonly property real faceBottomGap: 2
	FocusUnderline {
		visible: KeyboardFocus.shows(slider)
		readonly property rect face: knob.shapes.faceRect
		start: knob.x + face.x + face.width * (1 - slider.knobUnderlineShare) / 2
		span: face.width * slider.knobUnderlineShare
		lineBottom: Infinity
		floor: knob.y + face.y + face.height - slider.faceBottomGap
		color: Theme.backgroundAccent
	}

	MouseArea {
		id: pointer
		anchors.fill: parent
		enabled: slider.interactive
		onPressed: (mouse) => {
			// A press takes over from an edit: the knob goes where the pointer is.
			slider.editing = false
			KeyboardFocus.press(slider)
			slider.moveTo(mouse.x)
		}
		onPositionChanged: (mouse) => slider.moveTo(mouse.x)
		onReleased: (mouse) => slider.moveTo(mouse.x)
	}
}
