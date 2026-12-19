import QtQuick
import QtQuick.Shapes

// One case. The item sits at the case's rect (its top left is the geometry's origin); lightOriginX/Y say
// where that point is in the view, so the view-fixed light stays put while the case moves and turns.
// Layered as case_shell.paint_cd_case paints: shadow, body, tray side and texture turned with the case;
// the light; then scratches and the molded rim turned with the case.
Item {
	id: caseItem
	required property var geometry
	required property var caseColors
	required property var segments
	// When set, the scratches are this one image (image://scratches/<album>) instead of a Shape per segment.
	property string scratchImage: ""
	required property var textureData
	required property bool shellLayer
	// What lights it: the window's case factory, whose view the light is fixed to.
	property var caseFactory: factory
	property real lightOriginX: 0
	property real lightOriginY: 0
	// The shadow moved this far across the window (not turned with the case), as an open album's floats lower.
	property point shadowShift: Qt.point(0, 0)
	property bool shadowShown: true
	readonly property real angleRadians: caseItem.geometry.angle * Math.PI / 180
	width: caseItem.geometry.width
	height: caseItem.geometry.height

	Component {
		id: stopMaker
		GradientStop {}
	}

	// The gradient stops are made once; a new palette only recolours them. Each list of colours is read from the
	// palette once and handed out in one pass (a binding per stop read the whole list again for every stop).
	property var reflectionStops: []
	property var shadeStops: []
	function madeStops(gradientKey) {
		return caseItem.caseColors[gradientKey].stops.map(stop => stopMaker.createObject(caseItem, {position: stop.position}))
	}
	function colourStops(stops, colorsKey) {
		const colors = caseItem.caseColors[colorsKey]
		stops.forEach((stop, index) => stop.color = colors[index])
	}
	function colourAllStops() {
		caseItem.colourStops(caseItem.reflectionStops, "reflectionColors")
		caseItem.colourStops(caseItem.shadeStops, "shadeColors")
	}
	onCaseColorsChanged: caseItem.colourAllStops()
	Component.onCompleted: {
		caseItem.reflectionStops = caseItem.madeStops("reflection")
		caseItem.shadeStops = caseItem.madeStops("shade")
		caseItem.colourAllStops()
	}

	Item {
		width: caseItem.width
		height: caseItem.height
		rotation: caseItem.geometry.angle

		FilledPath {
			z: 0
			visible: caseItem.shadowShown
			pathData: caseItem.geometry.shadow
			fill: caseItem.caseColors.shadow
			// The shift is across the window, so it is turned back by the case's angle inside the turned case.
			transform: Translate {
				x: caseItem.shadowShift.x * Math.cos(caseItem.angleRadians) + caseItem.shadowShift.y * Math.sin(caseItem.angleRadians)
				y: -caseItem.shadowShift.x * Math.sin(caseItem.angleRadians) + caseItem.shadowShift.y * Math.cos(caseItem.angleRadians)
			}
		}
		FilledPath { z: 1; pathData: caseItem.geometry.body; fill: caseItem.caseColors.body }
		FilledPath { z: 2; pathData: caseItem.geometry.traySide }
		CaseTexture {
			z: 3
			textureData: caseItem.textureData
			useLayer: caseItem.shellLayer
			x: caseItem.geometry.texture.x
			y: caseItem.geometry.texture.y
			transform: Scale {
				xScale: caseItem.geometry.texture.width / caseItem.textureData.width
				yScale: caseItem.geometry.texture.height / caseItem.textureData.height
			}
		}
	}

	Shape {
		preferredRendererType: Shape.CurveRenderer
		asynchronous: false
		ShapePath {
			strokeWidth: -1
			strokeColor: "transparent"
			fillGradient: LinearGradient {
				x1: caseItem.caseFactory.reflectionStart.x - caseItem.lightOriginX
				y1: caseItem.caseFactory.reflectionStart.y - caseItem.lightOriginY
				x2: caseItem.caseFactory.reflectionEnd.x - caseItem.lightOriginX
				y2: caseItem.caseFactory.reflectionEnd.y - caseItem.lightOriginY
				stops: caseItem.reflectionStops
			}
			PathSvg { path: caseItem.geometry.finishPath }
		}
		ShapePath {
			strokeWidth: -1
			strokeColor: "transparent"
			fillGradient: LinearGradient {
				x1: caseItem.caseFactory.shadeStart.x - caseItem.lightOriginX
				y1: caseItem.caseFactory.shadeStart.y - caseItem.lightOriginY
				x2: caseItem.caseFactory.shadeEnd.x - caseItem.lightOriginX
				y2: caseItem.caseFactory.shadeEnd.y - caseItem.lightOriginY
				stops: caseItem.shadeStops
			}
			PathSvg { path: caseItem.geometry.finishPath }
		}
	}

	Item {
		width: caseItem.width
		height: caseItem.height
		rotation: caseItem.geometry.angle

		Item {
			z: 0
			x: caseItem.geometry.scratchArea.x
			y: caseItem.geometry.scratchArea.y
			width: caseItem.geometry.scratchOverlaySide
			height: caseItem.geometry.scratchOverlaySide
			transform: Scale {
				xScale: caseItem.geometry.scratchArea.width / caseItem.geometry.scratchOverlaySide
				yScale: caseItem.geometry.scratchArea.height / caseItem.geometry.scratchOverlaySide
			}
			// The Shapes go through one texture; the image already is one.
			layer.enabled: caseItem.scratchImage === ""
			layer.smooth: true

			// case_finish.paint_case_finish: drawPixmap of the overlay into the sleeve, with SmoothPixmapTransform.
			Image {
				visible: caseItem.scratchImage !== ""
				width: caseItem.geometry.scratchOverlaySide
				height: caseItem.geometry.scratchOverlaySide
				source: caseItem.scratchImage
				smooth: true
			}
			Repeater {
				model: caseItem.segments
				delegate: Shape {
					id: segmentShape
					required property var modelData
					preferredRendererType: Shape.CurveRenderer
					asynchronous: false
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
		FilledPath { z: 1; pathData: caseItem.geometry.framePlastic; fill: caseItem.caseColors.frame }
		FilledPath { z: 2; pathData: caseItem.geometry.frameRims; fill: caseItem.caseColors.rims }
	}
}
