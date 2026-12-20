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
		asynchronous: false
		ShapePath {
			fillColor: "transparent"
			strokeColor: texture.textureData.stripeColor
			strokeWidth: texture.textureData.stripeWidth
			capStyle: ShapePath.FlatCap
			PathSvg { path: texture.textureData.stripes }
		}
	}

	// MainWindow.loading_case_icon: until the art is decoded, a blank sleeve (cd_case_image without art or title;
	// the sleeve store paints one for a key no album has) shows where it goes.
	readonly property string blankSleeveUrl: "image://sleeve/blank/0"
	Image {
		z: texture.textureData.fills.length + 1
		visible: art.status !== Image.Ready
		x: texture.textureData.artworkRect.x
		y: texture.textureData.artworkRect.y
		width: texture.textureData.artworkRect.width
		height: texture.textureData.artworkRect.height
		source: visible ? texture.blankSleeveUrl : ""
		sourceSize: Qt.size(width, height)
		fillMode: Image.Stretch
		smooth: true
	}
	Image {
		id: art
		z: texture.textureData.fills.length + 2
		x: texture.textureData.artworkRect.x
		y: texture.textureData.artworkRect.y
		width: texture.textureData.artworkRect.width
		height: texture.textureData.artworkRect.height
		source: texture.textureData.artwork
		sourceSize: Qt.size(width, height)
		// Decoded on a worker thread: in the grid tests (Linux and the RG556) this gave no visible pop-in and far fewer
		// missed frames than decoding while scrolling.
		asynchronous: true
		fillMode: Image.Stretch
		smooth: true
	}
}
