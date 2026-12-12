import QtQuick
import QtQuick.Shapes

// One filled path computed in C++: {svg, color, fillRule}. Nothing is drawn when pathData is missing.
Shape {
	id: filledShape
	property var pathData
	visible: !!pathData
	preferredRendererType: Shape.CurveRenderer

	ShapePath {
		strokeWidth: -1
		strokeColor: "transparent"
		fillColor: filledShape.pathData ? filledShape.pathData.color : "transparent"
		fillRule: filledShape.pathData ? filledShape.pathData.fillRule : ShapePath.OddEvenFill
		PathSvg { path: filledShape.pathData ? filledShape.pathData.svg : "" }
	}
}
