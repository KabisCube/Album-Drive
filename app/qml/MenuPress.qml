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
	TapHandler {
		acceptedButtons: Qt.RightButton
		onTapped: (eventPoint) => press.ask(eventPoint.position)
	}
	TapHandler {
		acceptedDevices: PointerDevice.TouchScreen
		onLongPressed: press.ask(point.position)
	}
}
