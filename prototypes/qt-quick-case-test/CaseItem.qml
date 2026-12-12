import QtQuick
import QtQuick.Shapes

// One case, layered in the order case_shell.paint_cd_case paints it: shadow, body, tray side and texture
// turned with the case; the light fixed to the view; then scratches and the molded rim turned with the case.
Item {
	id: caseItem
	required property var caseData
	required property var textureData
	required property bool textureLayer
	// When set, the scratches are this one image instead of a Shape per segment.
	property string scratchImage: ""
	anchors.fill: parent

	Component {
		id: stopMaker
		GradientStop {}
	}

	function stopsFrom(stopList) {
		return stopList.map(stop => stopMaker.createObject(caseItem, {position: stop.position, color: stop.color}))
	}

	Item {
		x: caseItem.caseData.rect.x
		y: caseItem.caseData.rect.y
		width: caseItem.caseData.rect.width
		height: caseItem.caseData.rect.height
		rotation: caseItem.caseData.angle

		FilledPath { z: 0; pathData: caseItem.caseData.shadow }
		FilledPath { z: 1; pathData: caseItem.caseData.body }
		FilledPath { z: 2; pathData: caseItem.caseData.traySide }
		CaseTexture {
			z: 3
			textureData: caseItem.textureData
			useLayer: caseItem.textureLayer
			x: caseItem.caseData.texture.x
			y: caseItem.caseData.texture.y
			transform: Scale {
				xScale: caseItem.caseData.texture.width / caseItem.textureData.width
				yScale: caseItem.caseData.texture.height / caseItem.textureData.height
			}
		}
	}

	Shape {
		preferredRendererType: Shape.CurveRenderer
		ShapePath {
			strokeWidth: -1
			strokeColor: "transparent"
			fillGradient: LinearGradient {
				x1: caseItem.caseData.reflection.x1
				y1: caseItem.caseData.reflection.y1
				x2: caseItem.caseData.reflection.x2
				y2: caseItem.caseData.reflection.y2
				stops: caseItem.stopsFrom(caseItem.caseData.reflection.stops)
			}
			PathSvg { path: caseItem.caseData.finishPath }
		}
		ShapePath {
			strokeWidth: -1
			strokeColor: "transparent"
			fillGradient: LinearGradient {
				x1: caseItem.caseData.shade.x1
				y1: caseItem.caseData.shade.y1
				x2: caseItem.caseData.shade.x2
				y2: caseItem.caseData.shade.y2
				stops: caseItem.stopsFrom(caseItem.caseData.shade.stops)
			}
			PathSvg { path: caseItem.caseData.finishPath }
		}
	}

	Item {
		x: caseItem.caseData.rect.x
		y: caseItem.caseData.rect.y
		width: caseItem.caseData.rect.width
		height: caseItem.caseData.rect.height
		rotation: caseItem.caseData.angle

		Item {
			z: 0
			x: caseItem.caseData.scratchArea.x
			y: caseItem.caseData.scratchArea.y
			width: caseItem.caseData.scratchOverlaySide
			height: caseItem.caseData.scratchOverlaySide
			transform: Scale {
				xScale: caseItem.caseData.scratchArea.width / caseItem.caseData.scratchOverlaySide
				yScale: caseItem.caseData.scratchArea.height / caseItem.caseData.scratchOverlaySide
			}
			// The Shapes go through one texture; the image already is one.
			layer.enabled: caseItem.scratchImage === ""
			layer.smooth: true

			// case_finish.paint_case_finish: drawPixmap of the overlay into the sleeve, with SmoothPixmapTransform.
			Image {
				visible: caseItem.scratchImage !== ""
				width: caseItem.caseData.scratchOverlaySide
				height: caseItem.caseData.scratchOverlaySide
				source: caseItem.scratchImage
				smooth: true
			}
			Repeater {
				model: caseItem.scratchImage === "" ? caseItem.caseData.scratchSegments : []
				delegate: Shape {
					id: segmentShape
					required property var modelData
					preferredRendererType: Shape.CurveRenderer
					ShapePath {
						fillColor: "transparent"
						strokeColor: segmentShape.modelData.color
						strokeWidth: segmentShape.modelData.width
						capStyle: ShapePath.RoundCap
						startX: segmentShape.modelData.x1
						startY: segmentShape.modelData.y1
						PathLine { x: segmentShape.modelData.x2; y: segmentShape.modelData.y2 }
					}
				}
			}
		}
		FilledPath { z: 1; pathData: caseItem.caseData.framePlastic }
		FilledPath { z: 2; pathData: caseItem.caseData.frameRims }
	}
}
