import QtQuick
import AlbumDrive

// scroll_shadows.ScrollEdgeFade: halftone dots at a scrolled list's edge, fading away from it, shown while the list
// can scroll that way; they fade in and out over 400 ms.
Item {
	id: fade
	required property bool atBottom
	required property bool shown
	// The surface the dots are on; they are HALFTONE_SHADE darker, at alpha 105.
	required property color color
	readonly property int halftoneDarkerPercent: 125
	readonly property real dotAlpha: 105 / 255
	readonly property int fadeMs: 400
	readonly property color dotColor: {
		const dark = controls.darker(fade.color, fade.halftoneDarkerPercent)
		return Qt.rgba(dark.r, dark.g, dark.b, fade.dotAlpha)
	}

	opacity: fade.shown ? 1 : 0
	visible: opacity > 0 && height > 0
	Behavior on opacity { NumberAnimation { duration: fade.fadeMs; easing.type: Easing.InOutSine } }

	// Painted with QPainter, as the Python app paints it: the dots touch, and Qt Quick's curve renderer leaves
	// touching dots out.
	HalftoneFade {
		visible: fade.visible
		width: fade.width
		height: fade.height
		atBottom: fade.atBottom
		color: fade.dotColor
	}
}
