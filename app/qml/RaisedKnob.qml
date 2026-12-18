import QtQuick

// A slider knob (themes.KnobIcon): a raised square face with its body and shadow, filling the slider's handle rect.
// A disabled knob's face is darker (paint_control, disabled_text_color).
Item {
	id: knob
	// Set by the holder: the handle's left edge in the window and the window's width, for the lean.
	required property real windowX
	required property real viewWidth
	required property color color
	// paint_control: the body is the face colour darker by this; disabled_text_color darkens a disabled face.
	readonly property int bodyDarkerPercent: 125
	readonly property int disabledDarkerPercent: 120

	readonly property color faceColor: knob.enabled ? knob.color : controls.darker(knob.color, knob.disabledDarkerPercent)
	property real maxDepth: Infinity
	readonly property var shapes: (controls.revision, controls.knob(knob.windowX, knob.width, knob.height, knob.viewWidth,
		knob.maxDepth))

	FilledPath { pathData: knob.shapes.shadow; fill: controls.shadowColor(Theme.background) }
	FilledPath { pathData: knob.shapes.body; fill: controls.darker(knob.faceColor, knob.bodyDarkerPercent) }
	FilledPath { pathData: knob.shapes.face; fill: knob.faceColor }
}
