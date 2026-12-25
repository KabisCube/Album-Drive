import QtQuick

// Android's finger scrolling for a page or list that moves itself by a scroll value (touch_input.TouchGestures with
// its QScroller, scroll_shadows.ScrollShadowInstaller): lay it over the page, filling it. A finger that moves past
// the touch slop scrolls the page by the pixel and flings it on lifting, stopping at either end without overshoot;
// a touch that stays put goes on to the control under it as a tap, and a horizontal move on a slider stays the
// slider's. A touch during a fling stops it. Only on Android, and only for touch screens.
// The holder moves the page on moved, in the same units as position and maximum.
Item {
	id: touchFlick
	required property real position
	required property real maximum
	signal moved(real position)
	// Set while a touch began on something that scrolls by itself (a text area, a scroll area of its own in the Python
	// app, which takes its touches): the page then leaves that touch alone.
	property bool blocked: false
	// While a finger scrolls the page or it still flings: a snap waits for both (TopSnap.busy).
	readonly property bool busy: drag.active || fling.running

	anchors.fill: parent
	readonly property bool enabledHere: Qt.platform.os === "android" && touchFlick.maximum > 0 && !touchFlick.blocked

	// touch_input.TOUCH_SLOP: how far a finger moves before a touch is a scroll.
	readonly property real touchSlop: 12
	// The fling's deceleration and top speed are Flickable's own on this platform, as the albums, folders and tracks
	// fling.
	Flickable {
		id: platformFlick
		visible: false
		enabled: false
		width: 0
		height: 0
	}
	// Below this speed (pixels a second) a lift does not fling.
	readonly property real leastFlingSpeed: 50

	function moveTo(value) {
		const clamped = Math.max(0, Math.min(touchFlick.maximum, value))
		if (clamped !== touchFlick.position)
			touchFlick.moved(clamped)
		return clamped
	}
	function flingFrom(fingerVelocity) {
		const topSpeed = platformFlick.maximumFlickVelocity
		const speed = Math.max(-topSpeed, Math.min(topSpeed, -fingerVelocity))
		if (Math.abs(speed) < touchFlick.leastFlingSpeed)
			return
		// A steady slowing down: the speed falls to nothing over its time, covering half of speed * time.
		const seconds = Math.abs(speed) / platformFlick.flickDeceleration
		const millisecondsPerSecond = 1000
		fling.from = touchFlick.position
		fling.to = touchFlick.position + speed * seconds / 2
		fling.duration = Math.round(seconds * millisecondsPerSecond)
		fling.start()
	}

	DragHandler {
		id: drag
		enabled: touchFlick.enabledHere
		target: null
		acceptedDevices: PointerDevice.TouchScreen
		xAxis.enabled: false
		dragThreshold: touchFlick.touchSlop
		property real startPosition: 0
		onActiveChanged: {
			if (drag.active) {
				fling.stop()
				drag.startPosition = touchFlick.position
			} else {
				touchFlick.flingFrom(drag.centroid.velocity.y)
			}
		}
		onTranslationChanged: if (drag.active) touchFlick.moveTo(drag.startPosition - drag.translation.y)
	}
	// A touch during a fling stops it where it is.
	PointHandler {
		enabled: touchFlick.enabledHere
		acceptedDevices: PointerDevice.TouchScreen
		onActiveChanged: if (active) fling.stop()
	}

	property real flingPosition: 0
	onFlingPositionChanged: {
		if (!fling.running)
			return
		const reached = touchFlick.moveTo(touchFlick.flingPosition)
		// Stopped at an end: no overshoot (OvershootAlwaysOff).
		if (reached !== touchFlick.flingPosition)
			fling.stop()
	}
	NumberAnimation {
		id: fling
		target: touchFlick
		property: "flingPosition"
		// The position of a steady slowing down.
		easing.type: Easing.OutQuad
	}
}
