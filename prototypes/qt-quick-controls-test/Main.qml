import QtQuick

// Every fill the C++ port computed, in window coordinates, drawn in the order the app paints them,
// then the icons (buttons never overlap, so drawing icons last keeps the same stacking).
Rectangle {
	id: root
	required property var scene
	// true: icons go through a texture like the app's QIcon pixmaps; false: drawn directly.
	property bool iconLayer: true
	width: root.scene.viewWidth
	height: root.scene.viewHeight
	color: root.scene.base

	Repeater {
		model: root.scene.fills
		delegate: FilledPath {
			required property var modelData
			required property int index
			z: index
			pathData: modelData
		}
	}
	Repeater {
		model: root.scene.icons
		delegate: IconItem {
			required property var modelData
			required property int index
			z: root.scene.fills.length + index
			iconData: modelData
			useLayer: root.iconLayer
		}
	}
}
