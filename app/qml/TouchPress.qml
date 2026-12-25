pragma Singleton
import QtQuick

// touch_input.TouchGestures' "held" state: a finger held still long enough asks for a right-click menu
// (MenuPress), and lifting it then is no tap on what is under it. Set by the long press, cleared when the next touch
// begins; what takes taps under a MenuPress leaves out the tap while it is set.
// Also where the last finger touched (window coordinates) and whether one is down: Qt gives a finger's moves to
// what expects a mouse as moves of the core pointer, a mouse to any handler (logged on the phone), so hovers check
// these to leave out what was a finger.
QtObject {
	property bool held: false
	property bool fingerDown: false
	property point lastFingerPoint: Qt.point(NaN, NaN)
	// How far (px) a mouse move made from a finger may land from the finger's own last point.
	readonly property real sameFingerTolerance: 1
	function fromFinger(windowPoint) {
		return fingerDown || (Math.abs(windowPoint.x - lastFingerPoint.x) <= sameFingerTolerance
			&& Math.abs(windowPoint.y - lastFingerPoint.y) <= sameFingerTolerance)
	}
}
