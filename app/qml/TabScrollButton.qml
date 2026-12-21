import QtQuick
import QtQuick.Shapes

// themes.TabScrollButton: the arrow a row of tabs or controls pages with while it overflows. A button face in the
// accent colour, lifted by `lift`, with a triangle 45% of the face's smaller side pointing its way, in the button icon
// colour; no backdrop (its holder clips what scrolls short of it). It springs up from flat as it appears (pop_spring:
// frequency 16, damping 0.6) and goes at once. It repeats while held (QAbstractButton's auto repeat: after 300 ms,
// every 100 ms), clicking and sounding each time as Qt presses it again.
Item {
	id: arrow
	// -1 left, 1 right.
	property int direction: 1
	property real lift: 0
	required property real windowX
	required property real viewWidth
	// OverflowControls' arrows take no focus (Qt.NoFocus); the tab bar's do (QPushButton's Qt.StrongFocus).
	property bool takesFocus: true
	// The accessible name, which is also its tooltip ("Scroll tabs left", "Scroll controls right", ...).
	property string accessibleName: ""
	signal clicked()

	readonly property int bodyDarkerPercent: 125
	readonly property real triangleShare: 0.45
	readonly property int repeatDelayMs: 300
	readonly property int repeatIntervalMs: 100

	// Shown: the arrow pops up from flat (set_shown): its depth grows from nothing.
	property bool shown: false
	visible: arrow.shown
	onShownChanged: {
		if (arrow.shown) {
			arrow.grow = 0
			arrow.growVelocity = 0
			pop.restart()
		} else {
			pop.stop()
			arrow.grow = 1
		}
	}
	property real grow: 1
	property real growVelocity: 0
	readonly property bool growing: pop.running
	readonly property real popFrequency: 16
	readonly property real popDamping: 0.6
	readonly property real popSettleDistance: 0.004
	readonly property real popSettleSpeed: 0.05
	readonly property real longestStep: 0.05
	readonly property real substep: 0.004
	// SpringScroll.step with damping under 1 (pop_spring), toward 1.
	FrameAnimation {
		id: pop
		running: false
		onTriggered: {
			const elapsed = Math.min(arrow.longestStep, pop.frameTime)
			const steps = Math.max(1, Math.ceil(elapsed / arrow.substep))
			let distance = arrow.grow - 1
			let velocity = arrow.growVelocity
			for (let step = 0; step < steps; ++step) {
				const acceleration = -arrow.popFrequency * arrow.popFrequency * distance
					- 2 * arrow.popDamping * arrow.popFrequency * velocity
				velocity += acceleration * elapsed / steps
				distance += velocity * elapsed / steps
			}
			if (Math.abs(distance) < arrow.popSettleDistance && Math.abs(velocity) < arrow.popSettleSpeed) {
				pop.stop()
				distance = velocity = 0
			}
			arrow.growVelocity = velocity
			arrow.grow = 1 + distance
		}
	}

	readonly property bool down: (mouse.pressed && mouse.containsMouse) || arrow.keyHeld
	// paint_control with depth ui_depth x the growth (never below flat).
	readonly property var shapes: (controls.revision, controls.button(arrow.windowX, arrow.width, arrow.height,
		arrow.viewWidth, arrow.down, false, 0, controls.depth * Math.max(0, arrow.grow)))
	readonly property rect face: arrow.shapes.faceRect
	readonly property real triangleSize: Math.min(arrow.face.width, arrow.face.height) * arrow.triangleShare
	readonly property point faceCentre: Qt.point(arrow.face.x + arrow.face.width / 2, arrow.face.y + arrow.face.height / 2)

	Item {
		y: -arrow.lift
		FilledPath { pathData: arrow.shapes.shadow; fill: controls.shadowColor(Theme.background) }
		FilledPath { pathData: arrow.shapes.body; fill: controls.darker(Theme.accent, arrow.bodyDarkerPercent) }
		FilledPath { pathData: arrow.shapes.face; fill: Theme.accent }
		FilledPath {
			readonly property real tip: arrow.faceCentre.x + arrow.direction * arrow.triangleSize / 2
			readonly property real back: arrow.faceCentre.x - arrow.direction * arrow.triangleSize / 2
			pathData: ({svg: "M " + tip + " " + arrow.faceCentre.y + " L " + back + " " + (arrow.faceCentre.y - arrow.triangleSize / 2)
				+ " L " + back + " " + (arrow.faceCentre.y + arrow.triangleSize / 2) + " Z", fillRule: ShapePath.WindingFill})
			fill: Theme.backgroundAccent
		}
	}

	Accessible.role: Accessible.Button
	Accessible.name: arrow.accessibleName
	Accessible.onPressAction: arrow.clicked()
	ToolTipArea {
		target: arrow
		text: arrow.accessibleName
	}

	activeFocusOnTab: arrow.takesFocus
	property bool keyHeld: false
	onActiveFocusChanged: if (!arrow.activeFocus) arrow.keyHeld = false
	Keys.onPressed: (event) => {
		KeyboardFocus.handleTab(arrow, event)
		if (event.accepted)
			return
		if ((event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && !event.isAutoRepeat) {
			event.accepted = true
			arrow.keyHeld = true
			arrow.press()
		}
	}
	Keys.onReleased: (event) => {
		if ((event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && !event.isAutoRepeat
				&& arrow.keyHeld) {
			event.accepted = true
			arrow.keyHeld = false
			repeat.stop()
			arrow.clicked()
		}
	}
	function press() {
		Sounds.button()
		repeat.interval = arrow.repeatDelayMs
		repeat.restart()
	}
	// _q_repeat: while still held over the button, released, clicked and pressed again.
	Timer {
		id: repeat
		repeat: true
		onTriggered: {
			if (!arrow.down) {
				repeat.stop()
				return
			}
			repeat.interval = arrow.repeatIntervalMs
			arrow.clicked()
			Sounds.button()
		}
	}
	MouseArea {
		id: mouse
		anchors.fill: parent
		onPressed: {
			if (arrow.takesFocus)
				KeyboardFocus.press(arrow)
			arrow.press()
		}
		onReleased: repeat.stop()
		onCanceled: repeat.stop()
		onClicked: arrow.clicked()
	}
}
