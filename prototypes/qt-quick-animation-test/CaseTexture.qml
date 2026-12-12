import QtQuick
import QtQuick.Shapes

// The empty jewel case with the sleeve art pasted in, rendered once into a texture the size of the
// app's case image (case_shell.cached_shell_image plus case_loader.prepare_case), then scaled like it.
Item {
	id: texture
	required property var textureData
	// true: render into a texture first, like the app's case image; false: draw straight at the final size.
	required property bool useLayer
	width: texture.textureData.width
	height: texture.textureData.height
	layer.enabled: texture.useLayer
	layer.smooth: true

	Repeater {
		model: texture.textureData.fills
		delegate: FilledPath {
			required property var modelData
			required property int index
			z: index
			pathData: modelData
		}
	}

	Shape {
		z: texture.textureData.fills.length
		preferredRendererType: Shape.CurveRenderer
		asynchronous: testOptions.async === true  // variant: path preprocessing on worker threads
		ShapePath {
			fillColor: "transparent"
			strokeColor: texture.textureData.stripeColor
			strokeWidth: texture.textureData.stripeWidth
			capStyle: ShapePath.FlatCap
			PathSvg { path: texture.textureData.stripes }
		}
	}

	Image {
		z: texture.textureData.fills.length + 1
		x: texture.textureData.artworkRect.x
		y: texture.textureData.artworkRect.y
		width: texture.textureData.artworkRect.width
		height: texture.textureData.artworkRect.height
		source: texture.textureData.artwork
		sourceSize: Qt.size(width, height)
		asynchronous: testOptions.artasync === true  // variant: decode covers on a worker thread (they appear a moment later)
		fillMode: Image.Stretch
		smooth: true
	}
}
