import QtQuick

// Where a right-click menu can be asked for (QWidget.customContextMenuRequested): a right click, or a long press on
// a touch screen. It covers its parent and only listens, so the presses still reach what is under it.
Item {
	id: press
	anchors.fill: parent
	// Where it was asked for, in the window and in the parent.
	signal requested(point windowPoint, point localPoint)
	function ask(position) {
		press.requested(press.mapToItem(null, position.x, position.y), press.mapToItem(press.parent, position.x, position.y))
	}
	// False where a right click already reaches a MenuPress under this one: then only a long press asks here.
	property bool rightClicks: true
	// acceptedButtons only sorts mouse presses: without the devices a finger's tap would count as a right click.
	TapHandler {
		acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
		acceptedButtons: Qt.RightButton
		enabled: press.rightClicks
		onTapped: (eventPoint) => press.ask(eventPoint.position)
	}
	// touch_input.LONG_PRESS_MS (450 ms), in seconds.
	readonly property real longPressSeconds: 0.45
	TapHandler {
		acceptedDevices: PointerDevice.TouchScreen
		longPressThreshold: press.longPressSeconds
		onPressedChanged: if (pressed) TouchPress.held = false
		onLongPressed: {
			TouchPress.held = true
			press.ask(point.position)
		}
	}
}
