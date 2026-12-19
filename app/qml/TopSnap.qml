import QtQuick

// scroll_snap.TopSnap: the page settles so no row is cut by the top edge. Lay it over the page (it fills its parent
// and takes only the wheel). For a form page (a QScrollArea in the Python app) give it the rows' bands; for a list
// (a per-pixel item view) give it candidatesAt, the top row's edges, and stepsBetweenStops false when the view
// keeps its own wheel (the file browser, which has a scroll_animation, so TopSnap leaves its wheel alone).
// - A mouse wheel steps from stop to stop, rowsPerNotch stops a click, gliding there; clicks are counted as
//   wheel_steps.WheelSteps counts them (WheelClicks.qml).
// - Pixel deltas (touchpads), or a wheel with a modifier, scroll as the page's scroll bar does (WheelSteps.qml), and
//   once the page has been still for settleMs it glides to the nearest stop, unless held (the scroll bar's knob).
// The holder moves the page on scrollRequested.
Item {
	id: snap
	required property real value
	required property real maximum
	// layout_bands: [top, bottom, faceTop, faceBottom] of every row, in page coordinates.
	property var bands: []
	// A list's candidates instead (TopSnap.candidates for a QAbstractItemView): a function of the scroll.
	property var candidatesAt: null
	property bool stepsBetweenStops: true
	property real singleStep: 1
	property real pageStep: Infinity
	property bool held: false
	signal scrollRequested(real value)

	anchors.fill: parent

	// SNAP_SETTLE_MS, the glide (200 ms, OutCubic), STOP_ABOVE_FACE, MINIMUM_STOP_GAP and SETTINGS_ROWS_PER_NOTCH.
	readonly property int settleMs: 180
	readonly property int glideMs: 200
	readonly property real stopAboveFace: 6
	readonly property real minimumStopGap: 24
	readonly property int rowsPerNotch: 2

	// TopSnap.candidates: the top, every face's top less STOP_ABOVE_FACE and every face's bottom, unless a face
	// straddles it.
	function candidates() {
		if (snap.candidatesAt !== null)
			return snap.candidatesAt(snap.value)
		const options = new Set([0])
		for (const band of snap.bands) {
			options.add(band[2] - snap.stopAboveFace)
			options.add(band[3])
		}
		return [...options].filter(option => !snap.bands.some(band => band[2] < option && option < band[3]))
	}
	function clamped(value) {
		return Math.min(snap.maximum, Math.max(0, value))
	}
	// TopSnap.stops: the candidates in range and both ends, none closer than MINIMUM_STOP_GAP but the end.
	function stops() {
		const sorted = [...new Set([...snap.candidates().map(snap.clamped), 0, snap.maximum])].sort((a, b) => a - b)
		const kept = []
		for (const stop of sorted) {
			if (kept.length === 0 || stop - kept[kept.length - 1] >= snap.minimumStopGap || stop === snap.maximum)
				kept.push(stop)
		}
		return kept
	}
	// TopSnap.snap_target: the nearest candidate, or where it is at either end.
	function snapTarget() {
		if (snap.value <= 0 || snap.value >= snap.maximum)
			return snap.value
		const options = snap.candidates().map(snap.clamped)
		if (options.length === 0)
			return snap.value
		return options.reduce((best, option) => Math.abs(option - snap.value) < Math.abs(best - snap.value)
			? option : best)
	}

	// True while scrollRequested comes from the settle's own glide (not the wheel), so a holder can tell the two apart.
	property bool settleGliding: false
	readonly property bool settling: snap.gliding && snap.settleGliding
	function glideTo(target, fromSettle) {
		snap.settleGliding = fromSettle === true
		settle.stop()
		glide.stop()
		glide.from = snap.value
		glide.to = target
		glide.start()
	}
	property bool gliding: false
	property real glidePosition: 0
	onGlidePositionChanged: {
		if (!glide.running)
			return
		snap.gliding = true
		snap.scrollRequested(Math.round(snap.glidePosition))
		snap.gliding = false
	}
	NumberAnimation {
		id: glide
		target: snap
		property: "glidePosition"
		duration: snap.glideMs
		easing.type: Easing.OutCubic
	}
	// TopSnap.schedule: anything else moving the page wins over a glide still going, and settles again later.
	onValueChanged: {
		if (snap.gliding)
			return
		glide.stop()
		settle.restart()
	}
	Timer {
		id: settle
		interval: snap.settleMs
		onTriggered: {
			if (snap.held) {
				settle.restart()
				return
			}
			const target = snap.snapTarget()
			if (target !== snap.value)
				snap.glideTo(target, true)
		}
	}

	WheelClicks { id: clicks }

	// The page's own scroll bar's wheel, for what does not step between stops.
	WheelSteps {
		id: freeWheel
		enabled: false
		value: snap.value
		maximum: snap.maximum
		singleStep: snap.singleStep
		pageStep: snap.pageStep
		onScrollRequested: (value) => snap.scrollRequested(value)
	}
	WheelHandler {
		acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
		onWheel: (event) => snap.wheel(event.angleDelta.y, event.pixelDelta.y, event.modifiers)
	}
	// TopSnap.wheel: touchpads scroll by pixels and settle afterwards; mouse wheels step between stops.
	function wheel(angleDelta, pixelDelta, modifiers) {
		if (!snap.stepsBetweenStops || pixelDelta !== 0 || angleDelta === 0 || modifiers !== Qt.NoModifier) {
			freeWheel.scrollBy(angleDelta)
			return
		}
		const steps = clicks.add(angleDelta)
		if (steps === 0)
			return
		const stops = snap.stops()
		const base = glide.running ? glide.to : snap.value
		let index = 0
		for (let position = 1; position < stops.length; ++position) {
			if (Math.abs(stops[position] - base) < Math.abs(stops[index] - base))
				index = position
		}
		snap.glideTo(stops[Math.max(0, Math.min(stops.length - 1, index - steps * snap.rowsPerNotch))])
	}
}
