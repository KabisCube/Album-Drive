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
	// ScrollEdgeFade.solid_height: how far from the edge the dots stay whole (0: they fade from the edge).
	property int solidHeight: 0
	readonly property int halftoneDarkerPercent: 125
	readonly property real dotAlpha: 105 / 255
	readonly property int fadeMs: 400
	readonly property color dotColor: {
		const dark = controls.darker(fade.color, fade.halftoneDarkerPercent)
		return Qt.rgba(dark.r, dark.g, dark.b, fade.dotAlpha)
	}

	// ScrollEdgeFade starts hidden and fades in when first shown (showEvent animates from 0), so a list that opens
	// scrollable fades its dots in too; ready turns true once the item is made, after the first opacity is set.
	property bool ready: false
	Component.onCompleted: fade.ready = true
	opacity: fade.ready && fade.shown ? 1 : 0
	visible: opacity > 0 && height > 0
	Behavior on opacity { NumberAnimation { duration: fade.fadeMs; easing.type: Easing.InOutSine } }

	// Painted with QPainter, as the Python app paints it: the dots touch, and Qt Quick's curve renderer leaves
	// touching dots out.
	HalftoneFade {
		visible: fade.visible
		width: fade.width
		height: fade.height
		atBottom: fade.atBottom
		solidHeight: fade.solidHeight
		color: fade.dotColor
	}
}
