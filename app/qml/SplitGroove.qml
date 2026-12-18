import QtQuick

// A slider's rounded groove in two colours, split where the fill ends (paint_slider_groove: the filled part up to the
// knob's middle, the rail after it). Each part is the whole groove's shape clipped to its own side of the split, so
// neither shows under the other: the rail's antialiased edge cannot peek out round the fill when the groove sits on
// a fractional device pixel (the clip snaps to whole pixels, the shape's edge does not). The clips reach past the
// groove's top and bottom so only the split is cut.
Item {
	id: groove
	// The groove in the parent's coordinates, its corners, where the fill ends, and the two colours.
	required property rect area
	required property real radius
	required property real splitX
	required property color filledColor
	required property color railColor
	// How far the clips reach past the groove's top and bottom: enough for the shape's antialiased edge.
	readonly property real edgeRoom: 1
	readonly property real split: Math.max(groove.area.x, Math.min(groove.area.x + groove.area.width, groove.splitX))

	Item {
		x: groove.area.x - groove.edgeRoom
		y: groove.area.y - groove.edgeRoom
		width: groove.split - groove.area.x + groove.edgeRoom
		height: groove.area.height + 2 * groove.edgeRoom
		clip: true
		Rectangle {
			x: groove.edgeRoom
			y: groove.edgeRoom
			width: groove.area.width
			height: groove.area.height
			radius: groove.radius
			color: groove.filledColor
		}
	}
	Item {
		x: groove.split
		y: groove.area.y - groove.edgeRoom
		width: groove.area.x + groove.area.width - groove.split + groove.edgeRoom
		height: groove.area.height + 2 * groove.edgeRoom
		clip: true
		Rectangle {
			x: groove.area.x - groove.split
			y: groove.edgeRoom
			width: groove.area.width
			height: groove.area.height
			radius: groove.radius
			color: groove.railColor
		}
	}
}
