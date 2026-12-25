import QtQuick

// The window frame's opening as a mask (MultiEffect's maskSource): what is laid in the opening is cut to its rounded
// corners rather than to its square bounds, so it never shows over the frame's rim (the user's report: Python's
// pages are cut square). Put it inside the item to cut, with offset its place in the frame's coordinates, and give
// that item layer.enabled and a MultiEffect with this as its maskSource (OpeningCut.effect does both).
Item {
	id: cut
	// window_frame.frame_opening as {svg, fillRule} (WindowFrame.openingShape), in the frame's coordinates.
	required property var opening
	// Where the cut item's top left is in the frame's coordinates.
	property point offset: Qt.point(0, 0)
	anchors.fill: parent
	visible: false
	layer.enabled: true
	FilledPath {
		x: -cut.offset.x
		y: -cut.offset.y
		pathData: cut.opening
		fill: "black"
	}
}
