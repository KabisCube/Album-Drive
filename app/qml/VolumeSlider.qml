import QtQuick

// themes.ThemeSlider, as the volume and the album size: a thin rounded groove in the rail colour, filled up to the knob's middle in the
// accent colour 5% darker, and a raised knob. Pressing anywhere jumps there and dragging follows the pointer.
// The value is a percentage; the music plays at its square (audio_levels.volume_gain).
Item {
	id: slider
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

	// ThemeSlider's style sheet: an 8 px groove and a 48 x 36 handle; the groove is inset by the headroom.
	readonly property real grooveHeight: 8
	readonly property real handleWidth: 48
	readonly property real handleHeight: 36
	readonly property real headroom: 12
	// themes.GROOVE_SHADE: the filled part is the accent this much darker; disabled_text_color for a disabled rail.
	readonly property int grooveShadePercent: 105
	readonly property int disabledDarkerPercent: 120

	readonly property int span: Math.max(1, slider.width - slider.handleWidth)
	readonly property int handleX: controls.sliderPosition(slider.minimum, slider.maximum, slider.value,
		slider.width - slider.handleWidth)
	// QRect.center() of the handle: whole pixels, rounding down.
	readonly property int handleCenter: slider.handleX + Math.floor((slider.handleWidth - 1) / 2)
	readonly property rect groove: Qt.rect(slider.headroom, (slider.height - slider.grooveHeight) / 2,
		Math.max(1, slider.width - 2 * slider.headroom), slider.grooveHeight)
	readonly property real grooveRadius: controls.grooveRadius(slider.groove.width, slider.groove.height)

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

	Rectangle {
		x: slider.groove.x
		y: slider.groove.y
		width: slider.groove.width
		height: slider.groove.height
		radius: slider.grooveRadius
		color: slider.shade(Theme.backgroundAccent, slider.disabledDarkerPercent)
	}
	Item {
		x: slider.groove.x
		y: slider.groove.y
		width: Math.max(0, slider.handleCenter - slider.groove.x)
		height: slider.groove.height
		clip: true
		Rectangle {
			width: slider.groove.width
			height: slider.groove.height
			radius: slider.grooveRadius
			color: slider.shade(controls.darker(Theme.accent, slider.grooveShadePercent), slider.disabledDarkerPercent)
		}
	}

	RaisedKnob {
		x: slider.handleX
		y: 0
		width: slider.handleWidth
		height: slider.handleHeight
		windowX: slider.windowX + slider.handleX
		viewWidth: slider.viewWidth
		color: Theme.accent
	}

	MouseArea {
		id: pointer
		anchors.fill: parent
		enabled: slider.interactive
		onPressed: (mouse) => slider.moveTo(mouse.x)
		onPositionChanged: (mouse) => slider.moveTo(mouse.x)
		onReleased: (mouse) => slider.moveTo(mouse.x)
	}
}
