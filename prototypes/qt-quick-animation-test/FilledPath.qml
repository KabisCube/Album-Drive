import QtQuick
import QtQuick.Shapes

// One filled path computed in C++: {svg, fillRule}, optionally with its own color. Nothing is drawn when
// pathData is missing. fill defaults to the path's own color; theme-colored parts set it from the palette.
Shape {
	id: filledShape
	property var pathData
	property color fill: filledShape.pathData && filledShape.pathData.color ? filledShape.pathData.color : "transparent"
	visible: !!pathData
	preferredRendererType: Shape.CurveRenderer
	asynchronous: testOptions.async === true  // variant: path preprocessing on worker threads

	ShapePath {
		strokeWidth: -1
		strokeColor: "transparent"
		fillColor: filledShape.fill
		fillRule: filledShape.pathData ? filledShape.pathData.fillRule : ShapePath.OddEvenFill
		PathSvg { path: filledShape.pathData ? filledShape.pathData.svg : "" }
	}
}
