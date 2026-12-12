import QtQuick

Rectangle {
	id: root
	required property var scene
	// true: the case shell goes through a texture like the app's case image; false: drawn directly.
	property bool textureLayer: true
	// true: each case's scratches are one QPainter-made image (image://scratches/<index>); false: a Shape per segment.
	property bool scratchImage: false
	width: root.scene.viewWidth
	height: root.scene.viewHeight
	color: root.scene.background

	Repeater {
		model: root.scene.cases
		delegate: CaseItem {
			required property var modelData
			required property int index
			z: index
			caseData: modelData
			textureData: root.scene.texture
			textureLayer: root.textureLayer
			scratchImage: root.scratchImage ? "image://scratches/" + index : ""
		}
	}
}
