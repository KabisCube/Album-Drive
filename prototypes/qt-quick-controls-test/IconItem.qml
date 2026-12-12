import QtQuick
import QtQuick.Shapes

// One button icon from main.transport_icon's 32-unit drawing, placed in its whole-pixel icon box.
// useLayer true: drawn at the app's 64 x 64 pixmap size into a texture, then scaled down, as the app's
// QIcon does. false: drawn straight at the icon box's size.
Item {
	id: iconItem
	required property var iconData
	required property bool useLayer
	x: iconItem.iconData.rect.x
	y: iconItem.iconData.rect.y
	width: iconItem.iconData.rect.width
	height: iconItem.iconData.rect.height

	Item {
		id: artwork
		readonly property real side: iconItem.useLayer ? iconItem.iconData.pixmapSize : iconItem.width
		width: artwork.side
		height: artwork.side
		transform: Scale { xScale: iconItem.width / artwork.side; yScale: iconItem.height / artwork.side }
		layer.enabled: iconItem.useLayer
		layer.smooth: true
		layer.mipmap: true

		Item {
			width: iconItem.iconData.unit
			height: iconItem.iconData.unit
			transform: Scale { xScale: artwork.side / iconItem.iconData.unit; yScale: artwork.side / iconItem.iconData.unit }

			Repeater {
				model: iconItem.iconData.pieces
				delegate: Shape {
					id: pieceShape
					required property var modelData
					preferredRendererType: Shape.CurveRenderer
					ShapePath {
						fillColor: pieceShape.modelData.fillColor
						fillRule: pieceShape.modelData.fillRule
						strokeColor: pieceShape.modelData.strokeColor
						strokeWidth: pieceShape.modelData.strokeWidth
						capStyle: ShapePath.RoundCap
						joinStyle: ShapePath.RoundJoin
						PathSvg { path: pieceShape.modelData.svg }
					}
				}
			}
		}
	}
}
