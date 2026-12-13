import QtQuick

// The file browser: the music folder's sub-folders as a tree. Choosing a folder shows its albums.
// folderNameRect gives where a folder's name is in the window, for cases flying into it or out of it.
Item {
	id: folderTree
	signal folderChosen(string path)

	readonly property real rowHeight: Theme.folderFontSize * 2.4
	readonly property real indentPerLevel: 18
	readonly property real arrowWidth: 22
	// For Drive.qml.
	readonly property alias view: tree

	Rectangle {
		anchors.fill: parent
		color: Theme.well
	}

	TreeView {
		id: tree
		anchors.fill: parent
		anchors.margins: 8
		clip: true
		model: folders.model
		rootIndex: folders.rootIndex
		boundsBehavior: Flickable.StopAtBounds

		delegate: Item {
			id: row
			required property TreeView treeView
			required property bool expanded
			required property bool hasChildren
			required property int depth
			required property int row
			required property string fileName
			implicitWidth: tree.width
			implicitHeight: folderTree.rowHeight

			Text {
				id: arrow
				x: row.depth * folderTree.indentPerLevel
				anchors.verticalCenter: parent.verticalCenter
				width: folderTree.arrowWidth
				visible: row.hasChildren
				text: row.expanded ? "▼" : "▶"
				color: Theme.text
				font.pixelSize: Theme.folderFontSize
			}
			Text {
				id: name
				objectName: "name"
				x: arrow.x + folderTree.arrowWidth
				anchors.verticalCenter: parent.verticalCenter
				text: row.fileName
				color: Theme.text
				font.family: Theme.fontFamily
				font.pixelSize: Theme.folderFontSize
			}
			MouseArea {
				anchors.fill: parent
				onClicked: (mouse) => {
					if (row.hasChildren && mouse.x < name.x)
						tree.toggleExpanded(row.row)
					else
						folderTree.folderChosen(folders.pathOf(tree.index(row.row, 0)))
				}
			}
		}
	}

	// PlayerWindow.folder_name_target: a case-shaped rect as tall as a row, centred on the folder's name, or on the
	// name of the nearest shown folder above it; when that row is scrolled away, centred on the top or bottom edge.
	// aspect is the case's height / width.
	function folderNameRect(path, aspect) {
		let index = folders.indexOf(path)
		let rowNumber = tree.rowAtIndex(index)
		while (rowNumber < 0 && index.valid && index !== folders.rootIndex) {
			index = index.parent
			rowNumber = tree.rowAtIndex(index)
		}
		const height = folderTree.rowHeight
		const width = height / aspect
		let center
		const item = rowNumber >= 0 ? tree.itemAtIndex(index) : null
		if (item !== null && item.y + item.height > tree.contentY && item.y < tree.contentY + tree.height) {
			const name = item.children.find(child => child.objectName === "name")
			const nameWidth = Math.min(name.implicitWidth, item.width - name.x)
			center = name.mapToItem(null, nameWidth / 2, name.height / 2)
		} else {
			const below = rowNumber >= 0 && rowNumber > tree.topRow
			center = tree.mapToItem(null, tree.width / 2, below ? tree.height : 0)
		}
		return Qt.rect(center.x - width / 2, center.y - height / 2, width, height)
	}
}
