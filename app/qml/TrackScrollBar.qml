import QtQuick

// The track list's scroll bar as live_scrollbars paints it: the paper behind it, a thin rail split at the knob (the
// part above in the rail accent, below in the button colour 5% darker) and a raised knob in the button colour. The
// knob is the style sheet's handle (at least 60 px long) less the headroom at its foot. Dragging the knob scrolls;
// a click beside it scrolls a page.
Item {
	id: bar
	required property real windowX
	required property int value
	required property int maximum
	required property int pageStep
	required property int grooveTop
	required property int grooveBottom
	required property int grooveSide
	required property color surface
	required property color accent
	required property color railAccent
	// False for a bar on the window frame, which leaves the frame showing behind it (scrollBarOnFrame).
	property bool fillsSurface: true
	signal moved(int value)

	// themes.CONTROL_HEADROOM, GROOVE_SHADE; live_scrollbars: the rail is this wide.
	readonly property real headroom: 12
	readonly property int grooveDarkerPercent: 105
	readonly property real railWidth: 8
	// paint_control: the knob's body is its face colour darker by this.
	readonly property int bodyDarkerPercent: 125

	readonly property rect groove: Qt.rect(bar.grooveSide, bar.grooveTop, bar.width - 2 * bar.grooveSide,
		Math.max(0, bar.height - bar.grooveTop - bar.grooveBottom))
	readonly property var handle: openLayout.scrollKnob(bar.groove.height, bar.value, bar.maximum, bar.pageStep)
	readonly property rect knobRect: Qt.rect(bar.groove.x, bar.groove.y + bar.handle.top, bar.groove.width,
		bar.handle.length - bar.headroom)
	// Built once a frame, and only when its lean or size changes: scrolling moves the knob without reshaping it.
	property var knob: ({faceRect: Qt.rect(0, 0, 0, 0)})
	OncePerFrame {
		inputs: [bar.windowX + bar.knobRect.x, bar.knobRect.width, bar.knobRect.height, Window.width, controls.revision]
		onUpdate: bar.knob = controls.control(bar.windowX + bar.knobRect.x, bar.knobRect.width, bar.knobRect.height,
			Window.width)
	}
	readonly property real splitY: bar.knobRect.y + bar.knob.faceRect.y + bar.knob.faceRect.height / 2
	readonly property real railX: bar.groove.x + (bar.groove.width - bar.railWidth) / 2
	readonly property real railTop: bar.groove.y + bar.headroom
	// The rail ends where the knob's face ends with the knob at the bottom, so the rail's end is always under the
	// knob there and never shows below it: when there is nothing to scroll, the knob covers all of it (the Python
	// app lets the rail's rounded end peek out between the knob's body and its shadow).
	readonly property real lowestKnobBottom: bar.groove.y + bar.groove.height - bar.headroom
	readonly property real railBottom: bar.lowestKnobBottom - bar.knobRect.height
		+ bar.knob.faceRect.y + bar.knob.faceRect.height
	readonly property bool knobShown: bar.maximum > 0 && bar.handle.length > bar.headroom
		&& bar.groove.width > 2 * bar.headroom

	Rectangle { anchors.fill: parent; color: bar.surface; visible: bar.fillsSurface }
	Rectangle {
		x: bar.railX
		y: bar.railTop
		width: bar.railWidth
		height: Math.max(0, bar.splitY - bar.railTop)
		radius: (controls.revision, controls.grooveRadius(width, height))
		color: bar.railAccent
	}
	Rectangle {
		x: bar.railX
		y: bar.splitY
		width: bar.railWidth
		height: Math.max(0, bar.railBottom - bar.splitY)
		radius: (controls.revision, controls.grooveRadius(width, height))
		color: controls.darker(bar.accent, bar.grooveDarkerPercent)
	}
	Item {
		visible: bar.knobShown
		x: bar.knobRect.x
		y: bar.knobRect.y
		FilledPath { pathData: bar.knob.shadow; fill: controls.shadowColor(Theme.background) }
		FilledPath { pathData: bar.knob.body; fill: controls.darker(bar.accent, bar.bodyDarkerPercent) }
		FilledPath { pathData: bar.knob.face; fill: bar.accent }
	}

	// The knob or the track is being pressed.
	readonly property bool held: pointer.pressed
	MouseArea {
		id: pointer
		anchors.fill: parent
		enabled: bar.maximum > 0
		property real grabOffset: -1
		readonly property int span: bar.groove.height - bar.handle.length
		onPressed: (mouse) => {
			const knobTop = bar.groove.y + bar.handle.top
			if (mouse.y >= knobTop && mouse.y < knobTop + bar.handle.length) {
				grabOffset = mouse.y - knobTop
			} else {
				grabOffset = -1
				bar.moved(bar.value + (mouse.y < knobTop ? -bar.pageStep : bar.pageStep))
			}
		}
		onPositionChanged: (mouse) => {
			if (grabOffset >= 0)
				bar.moved(controls.sliderValue(0, bar.maximum, Math.round(mouse.y - bar.groove.y - grabOffset), span))
		}
		onReleased: grabOffset = -1
	}
}
