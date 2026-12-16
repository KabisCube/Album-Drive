import QtQuick
import QtQuick.Shapes
import QtQuick.Window

// The file browser (main.FolderBrowser): the music folder's sub-folders as a tree in a list sunk into the sidebar,
// with the closed search button and the folders' scroll bar in the strip left of it. Choosing a folder shows its
// albums. folderNameRect gives where a folder's name is in the window, for cases flying into it or out of it.
Item {
	id: folderTree
	signal folderChosen(string path)
	// Where its left edge is in the window, the window's width, and its top_padding (PlayerWindow lines it up with
	// the logo's lettering).
	required property real windowX
	required property real viewWidth
	required property real topPadding
	// How far its resting left edge is from the window's edge (see ControlShapes::folderBrowser).
	required property real edgeGap

	readonly property var shapes: controls.folderBrowser(folderTree.windowX, folderTree.width, folderTree.height,
		folderTree.viewWidth, folderTree.topPadding, folderTree.edgeGap)
	readonly property rect viewport: folderTree.shapes.viewport
	readonly property var searchBar: controls.searchBar()
	// FolderBrowser's walls: the panel colour this much darker (WELL_WALL_SHADE).
	readonly property int wallDarkerPercent: 125
	// sync_side_bar: a list that fits gets a one-step range under a huge page, so the knob fills the track.
	readonly property int fittingPageStep: 1000000

	// themes.text_style: QTreeView#fileBrowser::item { height: max(size + 8, max(27, size * 2 + 1) + spacing) },
	// the spacing kept within -12 to 40.
	readonly property int rowLeastRoom: 8
	readonly property int rowBaseHeight: 27
	readonly property int leastSpacing: -12
	readonly property int mostSpacing: 40
	readonly property int rowSpacing: Math.max(folderTree.leastSpacing, Math.min(folderTree.mostSpacing,
		Theme.folderVerticalSpacing))
	readonly property int rowHeight: Math.max(Theme.folderFontSize + folderTree.rowLeastRoom,
		Math.max(folderTree.rowBaseHeight, Theme.folderFontSize * 2 + 1) + folderTree.rowSpacing)
	// PlayerWindow: tree.setIndentation(28). The root's own folders are indented too (rootIsDecorated), so a row's
	// name starts (depth + 1) indentations in, and the arrow is centred in the last of them.
	readonly property int indentation: 28
	// QCommonStyle's viewItemDrawText: the name is inset by PM_FocusFrameHMargin (2 here, measured) + 1 on each
	// side, elided to that room, and its line centred in the row on whole pixels (QStyle.alignedRect).
	readonly property int textMargin: 3
	readonly property var metrics: controls.fontMetrics(Theme.fontFamily, Theme.folderFontSize)
	readonly property int textBaseline: Math.floor((folderTree.rowHeight - folderTree.metrics.height) / 2)
		+ folderTree.metrics.ascent
	// FolderNameDelegate.paint: the chosen folder's underline starts 2 px into the name's rect, is no wider than the
	// name or that rect less 4 px, and sits at min(rect.bottom() - 2, rect.center().y() + font height / 2 + 1);
	// paint_underline makes it 3 px thick, its ends rounded faster than a groove (UNDERLINE_ROUNDNESS_SCALE).
	readonly property int underlineInset: 2
	readonly property int underlineBottomGap: 2
	readonly property int underlineThickness: 3
	readonly property real underlineRoundness: 40 / 32
	// FolderBrowser.drawBranches: transport_icon('play') painted 16 px square, centred in the last indentation and
	// lifted 1 px above the row's middle, turned a quarter down when open. The icon draws in a 32-unit square.
	// QIcon.paint asks for a picture of the painted size in device pixels (16 * the screen's scale, rounded),
	// scales transport_icon's picture down to it smoothly, and draws it without smoothing, so the arrow's edges
	// land on whole pixels; the arrow is drawn into a picture that size here and shown unsmoothed too.
	readonly property int arrowPictureSize: Math.round(folderTree.arrowSize * Screen.devicePixelRatio)
	readonly property int arrowSize: 16
	readonly property int arrowLift: 1
	readonly property int iconUnits: 32
	readonly property int openArrowDegrees: 90
	readonly property var arrowPieces: controls.icon("play")
	// For Drive.qml.
	readonly property alias view: tree

	// The walls, seen where the floor sits below the opening's rim, and the floor (list_color) clipped by the rim.
	FilledPath { pathData: folderTree.shapes.wall; fill: controls.darker(Theme.background, folderTree.wallDarkerPercent) }
	FilledPath { pathData: folderTree.shapes.floorShape; fill: Theme.well }

	TreeView {
		id: tree
		x: folderTree.viewport.x
		y: folderTree.viewport.y
		width: folderTree.viewport.width
		height: folderTree.viewport.height
		clip: true
		model: folders.model
		rootIndex: folders.rootIndex
		boundsBehavior: Flickable.StopAtBounds

		delegate: Item {
			id: row
			required property TreeView treeView
			required property bool expanded
			required property int depth
			required property int row
			required property string fileName
			required property string filePath
			implicitWidth: tree.width
			implicitHeight: folderTree.rowHeight

			// QTreeView.visualRect: the name's rect, right of the indentations.
			readonly property int textLeft: (row.depth + 1) * folderTree.indentation
			readonly property int textWidth: Math.max(0, row.width - row.textLeft)
			readonly property bool subfolders: { folders.loadedCount; return folders.hasSubfolders(tree.index(row.row, 0)) }
			readonly property bool chosen: row.filePath === albums.folder

			Item {
				visible: row.subfolders
				x: row.textLeft - folderTree.indentation / 2 - folderTree.arrowSize / 2
				y: folderTree.rowHeight / 2 - folderTree.arrowLift - folderTree.arrowSize / 2
				width: folderTree.arrowSize
				height: folderTree.arrowSize
				rotation: row.expanded ? folderTree.openArrowDegrees : 0
				Item {
					width: folderTree.iconUnits
					height: folderTree.iconUnits
					layer.enabled: true
					layer.textureSize: Qt.size(folderTree.arrowPictureSize, folderTree.arrowPictureSize)
					layer.smooth: false
					transform: Scale {
						xScale: folderTree.arrowSize / folderTree.iconUnits
						yScale: folderTree.arrowSize / folderTree.iconUnits
					}
					Repeater {
						model: folderTree.arrowPieces
						delegate: Shape {
							id: piece
							required property var modelData
							preferredRendererType: Shape.CurveRenderer
							ShapePath {
								fillColor: piece.modelData.filled ? Theme.text : "transparent"
								fillRule: piece.modelData.fillRule
								strokeColor: piece.modelData.strokeWidth > 0 ? Theme.text : "transparent"
								strokeWidth: piece.modelData.strokeWidth
								capStyle: ShapePath.RoundCap
								joinStyle: ShapePath.RoundJoin
								PathSvg { path: piece.modelData.svg }
							}
						}
					}
				}
			}
			Text {
				id: name
				objectName: "name"
				x: row.textLeft + folderTree.textMargin
				y: folderTree.textBaseline - baselineOffset
				width: Math.max(0, row.textWidth - 2 * folderTree.textMargin)
				elide: Text.ElideRight
				text: row.fileName
				color: Theme.text
				font.family: Theme.fontFamily
				font.pixelSize: Theme.folderFontSize
				font.bold: true
			}
			Rectangle {
				visible: row.chosen
				readonly property int rectBottom: folderTree.rowHeight - 1
				readonly property int rectCenter: Math.floor(rectBottom / 2)
				readonly property real lineY: Math.min(rectBottom - folderTree.underlineBottomGap,
					rectCenter + folderTree.metrics.height / 2 + 1)
				x: row.textLeft + folderTree.underlineInset
				y: controls.pythonRound(lineY - folderTree.underlineThickness / 2)
				width: controls.pythonRound(Math.min(row.textWidth - 2 * folderTree.underlineInset,
					controls.textAdvance(row.fileName, Theme.fontFamily, Theme.folderFontSize)))
				height: folderTree.underlineThickness
				radius: controls.grooveRadius(width, height, folderTree.underlineRoundness)
				color: Theme.accent
			}
			// QTreeView: a press on a folder's arrow slot opens or closes it without choosing it; a click elsewhere
			// chooses it, and a double click opens or closes it too (expandsOnDoubleClick).
			MouseArea {
				anchors.fill: parent
				function onArrowSlot(x) { return x >= row.textLeft - folderTree.indentation && x < row.textLeft }
				onPressed: (mouse) => {
					if (onArrowSlot(mouse.x)) {
						tree.toggleExpanded(row.row)
						mouse.accepted = false
					}
				}
				onClicked: folderTree.folderChosen(row.filePath)
				onDoubleClicked: (mouse) => {
					if (!onArrowSlot(mouse.x))
						tree.toggleExpanded(row.row)
				}
			}
		}
	}

	// PlayerWindow.select_folder: the chosen folder's parents open so its row shows. The folders load in the
	// background, so a parent not loaded yet stays shut; true once the folder's row shows (or it is the root).
	function revealFolder(path) {
		const target = folders.indexOf(path)
		if (!target.valid || target === folders.rootIndex)
			return true
		const ancestors = []
		let index = target.parent
		while (index.valid && index !== folders.rootIndex) {
			ancestors.unshift(index)
			index = index.parent
		}
		for (const ancestor of ancestors) {
			const rowNumber = tree.rowAtIndex(ancestor)
			if (rowNumber >= 0 && !tree.isExpanded(rowNumber))
				tree.expand(rowNumber)
		}
		return tree.rowAtIndex(target) >= 0
	}
	// For Drive.qml: each shown row's name, its depth, its rect in the view and its arrow.
	function rowRects() {
		const rows = []
		for (let rowNumber = tree.topRow; rowNumber <= tree.bottomRow; ++rowNumber) {
			const item = tree.itemAtCell(Qt.point(0, rowNumber))
			if (item === null)
				continue
			rows.push({text: item.fileName, depth: item.depth, rect: [item.textLeft, item.y - tree.contentY,
				item.textWidth, item.height], arrow: item.subfolders, expanded: item.expanded, chosen: item.chosen})
		}
		return rows
	}

	// The folders' scroll bar (FolderBrowser.side_bar), only its part left of the list showing (setMask).
	readonly property rect sideBarRect: folderTree.shapes.sideBarRect
	readonly property int scrollMaximum: Math.max(0, Math.round(tree.contentHeight - tree.height))
	readonly property bool fits: folderTree.scrollMaximum <= 0
	Item {
		visible: folderTree.shapes.sideBarShown
		x: folderTree.sideBarRect.x
		y: folderTree.sideBarRect.y
		width: folderTree.shapes.sideBarMaskWidth
		height: folderTree.sideBarRect.height
		clip: true
		TrackScrollBar {
			width: folderTree.sideBarRect.width
			height: folderTree.sideBarRect.height
			windowX: folderTree.windowX + folderTree.sideBarRect.x
			value: folderTree.fits ? 0 : Math.round(tree.contentY - tree.originY)
			maximum: folderTree.fits ? 1 : folderTree.scrollMaximum
			pageStep: folderTree.fits ? folderTree.fittingPageStep : Math.round(tree.height)
			grooveTop: folderTree.shapes.grooveEnd
			grooveBottom: folderTree.shapes.grooveEnd
			grooveSide: folderTree.shapes.grooveSide
			surface: Theme.background
			accent: Theme.accent
			railAccent: Theme.backgroundAccent
			onMoved: (value) => {
				if (!folderTree.fits)
					tree.contentY = tree.originY + value
			}
		}
	}

	// The closed search button (FolderSearchBar), over the strip. Searching is not ported yet.
	RaisedButton {
		x: folderTree.shapes.searchRect.x
		y: folderTree.shapes.searchRect.y
		width: folderTree.searchBar.collapsedWidth
		height: folderTree.shapes.searchRect.height
		iconName: "search"
		iconSize: folderTree.searchBar.iconSize
		centerFlatFace: true
		windowX: folderTree.windowX + x
		viewWidth: folderTree.viewWidth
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
