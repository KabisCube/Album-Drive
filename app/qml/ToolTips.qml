pragma Singleton
import QtQuick

// raised_tooltip.RaisedToolTips with Qt's tooltip timing (QApplication: toolTipWakeUp and toolTipFallAsleep, the
// Fusion style's SH_ToolTip_WakeUpDelay 700 ms and SH_ToolTip_FallAsleepDelay 2000 ms, read from the Python app's
// style): the pointer resting wakeUpMs on a control with a tooltip (a ToolTipArea) shows its text by the pointer;
// for fallAsleepMs after one shows, the next wakes after only quickWakeUpMs, so a moving pointer is followed. It
// goes when the pointer leaves the control, on any press, wheel or key (userInput), when the window is no longer
// active, and after TOOLTIP_SECONDS. Each window draws it with its RaisedToolTip.
QtObject {
	id: tips
	readonly property int wakeUpMs: 700
	readonly property int quickWakeUpMs: 20
	readonly property int fallAsleepMs: 2000
	readonly property int shownMs: 10000

	// What is shown: the area it is for (null: none), its text and where the pointer was, in its window.
	property Item owner: null
	property string text: ""
	property point windowPoint: Qt.point(0, 0)
	// The area the pointer last moved on, and where, waiting for the wake-up.
	property Item candidate: null
	property point candidatePoint: Qt.point(0, 0)

	// Only a real move counts (QApplication starts the wake-up on mouse moves): Qt Quick also tells the hover again
	// with the pointer still, whenever what is under it may have changed (an animation), which must not keep putting
	// the wake-up off or show the tooltip again.
	function moved(area, windowPoint) {
		if (area === tips.candidate && windowPoint.x === tips.candidatePoint.x && windowPoint.y === tips.candidatePoint.y)
			return
		tips.candidate = area
		tips.candidatePoint = windowPoint
		wake.interval = fallAsleep.running ? tips.quickWakeUpMs : tips.wakeUpMs
		wake.restart()
	}
	function left(area) {
		if (tips.candidate === area) {
			wake.stop()
			tips.candidate = null
		}
		if (tips.owner === area)
			tips.hide()
	}
	// User input and window activation make tooltips sleep.
	function interrupt() {
		wake.stop()
		fallAsleep.stop()
		tips.hide()
	}
	function hide() {
		shown.stop()
		tips.owner = null
	}

	property Timer wake: Timer {
		onTriggered: {
			const area = tips.candidate
			if (area === null || !area.shown || area.text === "")
				return
			tips.text = area.text
			tips.windowPoint = tips.candidatePoint
			tips.owner = area
			fallAsleep.restart()
			shown.restart()
		}
	}
	property Timer fallAsleep: Timer { interval: tips.fallAsleepMs }
	property Timer shown: Timer {
		interval: tips.shownMs
		onTriggered: tips.hide()
	}
	property Connections input: Connections {
		target: userInput
		function onHappened() { tips.interrupt() }
	}
	property Connections activation: Connections {
		target: Qt.application
		function onStateChanged() { tips.interrupt() }
	}
}
