import QtQml

// wheel_steps.WheelSteps: turns mouse-wheel turns into whole steps, one per click, whatever the system's scroll speed.
// The first piece after a pause (or after turning back) is a step at once, and pieces that follow in the same quick
// burst only pay that step off, so a high-resolution wheel's many small pieces still make one step per click.
QtObject {
	id: clicks
	// FULL_NOTCH, and NOTCH_GAP: pieces of one high-resolution click come closer together than this.
	readonly property real fullNotch: 120
	readonly property int notchGapMs: 80
	property real remainder: 0
	property int direction: 0
	property real lastTime: 0
	// The steps a wheel event's vertical angleDelta makes: positive up.
	function add(delta) {
		if (delta === 0)
			return 0
		const now = Date.now()
		const turn = delta > 0 ? 1 : -1
		const fresh = now - clicks.lastTime > clicks.notchGapMs || turn !== clicks.direction
		clicks.lastTime = now
		clicks.direction = turn
		if (fresh)
			clicks.remainder = 0
		clicks.remainder += delta
		let steps = Math.trunc(clicks.remainder / clicks.fullNotch)
		clicks.remainder -= steps * clicks.fullNotch
		if (steps === 0 && fresh) {
			steps = turn
			clicks.remainder -= steps * clicks.fullNotch
		}
		return steps
	}
}
