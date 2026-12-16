import QtQuick
import QtQuick.Shapes

// main.AlbumScaleIcon: a small and a large jewel case beside the album size slider, outlined in the background accent
// with their spines filled.
Item {
	id: icon
	width: 36
	height: 26

	// AlbumScaleIcon.paintEvent: the cases' rects, the outline's pen, the corners, and the spine's share of a case.
	readonly property var cases: [Qt.rect(1, 12, 12.5, 11), Qt.rect(16, 6, 19.3, 17)]
	readonly property real penWidth: 1.5
	readonly property real cornerRadius: 1.5
	readonly property real spineShare: 0.2
	// The spine's fill is clipped this far outside the case's left, top and bottom, so the pen's outer half shows.
	readonly property real clipRoom: 1
	readonly property color color: Theme.backgroundAccent
	// Where its drawing ends on the right: the large case's right side and the pen's outer half.
	readonly property real inkRight: icon.cases[1].x + icon.cases[1].width + icon.penWidth / 2

	Repeater {
		model: icon.cases
		delegate: Item {
			id: jewelCase
			required property rect modelData
			readonly property real spine: modelData.x + modelData.width * icon.spineShare

			// The spine: the case filled (and outlined) but clipped to its left part.
			Item {
				x: jewelCase.modelData.x - icon.clipRoom
				y: jewelCase.modelData.y - icon.clipRoom
				width: jewelCase.spine - jewelCase.modelData.x + icon.clipRoom
				height: jewelCase.modelData.height + 2 * icon.clipRoom
				clip: true
				Shape {
					x: -parent.x
					y: -parent.y
					preferredRendererType: Shape.CurveRenderer
					ShapePath {
						fillColor: icon.color
						strokeColor: icon.color
						strokeWidth: icon.penWidth
						PathRectangle {
							x: jewelCase.modelData.x
							y: jewelCase.modelData.y
							width: jewelCase.modelData.width
							height: jewelCase.modelData.height
							radius: icon.cornerRadius
						}
					}
				}
			}
			// The outline, and the line along the spine's edge (QPen's default square caps).
			Shape {
				preferredRendererType: Shape.CurveRenderer
				ShapePath {
					fillColor: "transparent"
					strokeColor: icon.color
					strokeWidth: icon.penWidth
					PathRectangle {
						x: jewelCase.modelData.x
						y: jewelCase.modelData.y
						width: jewelCase.modelData.width
						height: jewelCase.modelData.height
						radius: icon.cornerRadius
					}
				}
				ShapePath {
					fillColor: "transparent"
					strokeColor: icon.color
					strokeWidth: icon.penWidth
					capStyle: ShapePath.SquareCap
					startX: jewelCase.spine
					startY: jewelCase.modelData.y
					PathLine { x: jewelCase.spine; y: jewelCase.modelData.y + jewelCase.modelData.height }
				}
			}
		}
	}
}
