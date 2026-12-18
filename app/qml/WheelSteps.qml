import QtQuick

// The mouse wheel and touchpad on a hand-made scroll area, as Qt's scroll bars take them in the Python app
// (QAbstractSliderPrivate::scrollByDelta): every event moves wheelScrollLines single steps per notch of 120, the part
// short of a whole step is kept for the next event (touchpads and smooth wheels send small deltas), never more than
// a page at once; turning the other way, or reaching an end, drops what was kept. The holder moves the value on
// scrollRequested.
WheelHandler {
	id: wheelSteps
	required property real value
	property real minimum: 0
	required property real maximum
	property real singleStep: 1
	property real pageStep: Infinity
	// QWheelEvent's angleDelta for one notch of a wheel.
	readonly property real notch: 120
	property real accumulated: 0
	signal scrollRequested(real value)

	acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
	onWheel: (event) => wheelSteps.scrollBy(event.angleDelta.y)
	// One wheel event's vertical angleDelta.
	function scrollBy(angleDelta) {
		// Up (a positive delta) scrolls back toward the start.
		const offset = -angleDelta / wheelSteps.notch
		if (offset === 0)
			return
		if (wheelSteps.accumulated !== 0 && offset / wheelSteps.accumulated < 0)
			wheelSteps.accumulated = 0
		wheelSteps.accumulated += Qt.styleHints.wheelScrollLines * offset * wheelSteps.singleStep
		const whole = Math.trunc(wheelSteps.accumulated)
		const steps = Math.max(-wheelSteps.pageStep, Math.min(wheelSteps.pageStep, whole))
		wheelSteps.accumulated -= whole
		if (steps === 0) {
			// Less than a step so far: kept while there is room to scroll that way.
			if ((wheelSteps.accumulated > 0 && wheelSteps.value < wheelSteps.maximum)
					|| (wheelSteps.accumulated < 0 && wheelSteps.value > wheelSteps.minimum))
				return
			wheelSteps.accumulated = 0
			return
		}
		const before = wheelSteps.value
		wheelSteps.scrollRequested(before + steps)
		if (wheelSteps.value === before)
			wheelSteps.accumulated = 0
	}
}
