import QtQuick

// thickness_growth.pop_spring: a control that appears pops in flat and springs up to its full thickness (frequency
// 16, damping 0.6: it overshoots a little and settles). growth is the share of the thickness to draw, 1 at rest;
// start() starts it from flat, settle() puts it at rest at once (a control that goes is simply gone).
Item {
	id: pop
	visible: false
	property real growth: 1
	property real velocity: 0
	readonly property bool growing: spring.running
	readonly property real frequency: 16
	readonly property real damping: 0.6
	// SpringScroll's settle_distance and settle_speed.
	readonly property real settleDistance: 0.004
	readonly property real settleSpeed: 0.05
	// A frame's step is cut into substeps this long, and a stalled frame counts as no longer than longestStep.
	readonly property real longestStep: 0.05
	readonly property real substep: 0.004
	function start() {
		pop.growth = 0
		pop.velocity = 0
		spring.restart()
	}
	function settle() {
		spring.stop()
		pop.growth = 1
		pop.velocity = 0
	}
	// SpringScroll.step with damping under 1, toward 1.
	FrameAnimation {
		id: spring
		running: false
		onTriggered: {
			const elapsed = Math.min(pop.longestStep, spring.frameTime)
			const steps = Math.max(1, Math.ceil(elapsed / pop.substep))
			let distance = pop.growth - 1
			let velocity = pop.velocity
			for (let step = 0; step < steps; ++step) {
				const acceleration = -pop.frequency * pop.frequency * distance - 2 * pop.damping * pop.frequency * velocity
				velocity += acceleration * elapsed / steps
				distance += velocity * elapsed / steps
			}
			if (Math.abs(distance) < pop.settleDistance && Math.abs(velocity) < pop.settleSpeed) {
				spring.stop()
				distance = velocity = 0
			}
			pop.velocity = velocity
			pop.growth = 1 + distance
		}
	}
}
