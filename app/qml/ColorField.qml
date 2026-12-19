import QtQuick
import QtQuick.Shapes

// color_picker.ColorField: the colour picker's field of saturation (white to the full hue, across) and brightness
// (up to full, from black at the bottom), inset 4 px and rounded as corner_radius(8), with a ring where the colour is
// and the field's edge drawn over it in the button colour. A press or drag chooses the point under the pointer.
Item {
	id: field
	property real hue: 0
	property real saturation: 0
	property real brightness: 1
	signal changed(real saturation, real brightness)

	// paintEvent: the field's inset, the ring's radius and its two pens (black under white), the edge's pen.
	readonly property real inset: 4
	readonly property real ringRadius: 6
	readonly property real ringOuterPen: 5
	readonly property real ringInnerPen: 2
	readonly property real edgePen: 4
	readonly property real cornerBase: 8
	readonly property rect area: Qt.rect(field.inset, field.inset, Math.max(0, field.width - 2 * field.inset),
		Math.max(0, field.height - 2 * field.inset))
	readonly property real radius: (controls.revision, controls.cornerRadius(field.cornerBase, Infinity, Infinity))
	readonly property point point: Qt.point(field.area.x + field.saturation * field.area.width,
		field.area.y + field.area.height - field.brightness * field.area.height)

	Shape {
		anchors.fill: parent
		preferredRendererType: Shape.CurveRenderer
		ShapePath {
			strokeColor: "transparent"
			fillGradient: LinearGradient {
				x1: field.area.x
				y1: 0
				x2: field.area.x + field.area.width
				y2: 0
				GradientStop { position: 0; color: "white" }
				GradientStop { position: 1; color: Qt.hsva(field.hue, 1, 1, 1) }
			}
			PathRectangle {
				x: field.area.x
				y: field.area.y
				width: field.area.width
				height: field.area.height
				radius: field.radius
			}
		}
		ShapePath {
			strokeColor: "transparent"
			fillGradient: LinearGradient {
				x1: 0
				y1: field.area.y
				x2: 0
				y2: field.area.y + field.area.height
				GradientStop { position: 0; color: Qt.rgba(0, 0, 0, 0) }
				GradientStop { position: 1; color: "black" }
			}
			PathRectangle {
				x: field.area.x
				y: field.area.y
				width: field.area.width
				height: field.area.height
				radius: field.radius
			}
		}
	}
	// The ring, cut to the field (the Python app paints it inside the field's clip; here the cut is the field's
	// rectangle, so at a rounded corner a ring can show past the curve).
	Item {
		x: field.area.x
		y: field.area.y
		width: field.area.width
		height: field.area.height
		clip: true
		Shape {
			x: -field.area.x
			y: -field.area.y
			preferredRendererType: Shape.CurveRenderer
			ShapePath {
				fillColor: "transparent"
				strokeColor: "black"
				strokeWidth: field.ringOuterPen
				PathAngleArc {
					centerX: field.point.x
					centerY: field.point.y
					radiusX: field.ringRadius
					radiusY: field.ringRadius
					sweepAngle: 360
				}
			}
			ShapePath {
				fillColor: "transparent"
				strokeColor: "white"
				strokeWidth: field.ringInnerPen
				PathAngleArc {
					centerX: field.point.x
					centerY: field.point.y
					radiusX: field.ringRadius
					radiusY: field.ringRadius
					sweepAngle: 360
				}
			}
		}
	}
	Shape {
		anchors.fill: parent
		preferredRendererType: Shape.CurveRenderer
		ShapePath {
			fillColor: "transparent"
			strokeColor: Theme.accent
			strokeWidth: field.edgePen
			PathRectangle {
				x: field.area.x
				y: field.area.y
				width: field.area.width
				height: field.area.height
				radius: field.radius
			}
		}
	}

	function choose(pointX, pointY) {
		const saturation = Math.min(1, Math.max(0, (pointX - field.area.x) / field.area.width))
		const brightness = Math.min(1, Math.max(0, (field.area.y + field.area.height - pointY) / field.area.height))
		field.changed(saturation, brightness)
	}
	MouseArea {
		anchors.fill: parent
		onPressed: (mouse) => field.choose(mouse.x, mouse.y)
		onPositionChanged: (mouse) => { if (pressed) field.choose(mouse.x, mouse.y) }
	}
}
