import QtQuick
import QtQuick.Shapes
import QtQuick.Window

// The file browser (main.FolderBrowser): the music folder's sub-folders as a tree in a list sunk into the sidebar,
// with the folders' scroll bar in a strip left of it while the list scrolls; when it doesn't, the list widens over
// the strip (user's design). Choosing a folder shows its albums. While a search has matches (folderSearch, typed in
// the search bar below), only they and the folders above them show, those opened, and each match has a wiggle
// after its name. folderNameRect gives where a folder's name is in the window, for cases flying into it or out of it.
Item {
	id: folderTree
	signal folderChosen(string path)
	// A key moved the tree's current folder (FolderBrowser's currentChanged, PlayerWindow.folder_selected): its
	// albums show, as with a click, but the compact layout stays on the browser (open_compact_folder is the click's).
	signal folderSelected(string path)
	// A right-click menu asked for in the browser, over a folder's row (its path) or not ("").
	signal menuRequested(point windowPoint, string path)
	// Where its left edge is in the window, the window's width, and its top_padding (PlayerWindow lines it up with
	// the logo's lettering).
	required property real windowX
	required property real viewWidth
	property alias snap: treeSnap
	required property real topPadding
	// How far its resting left edge is from the window's edge (see ControlShapes::folderBrowser).
	required property real edgeGap

	readonly property var shapes: (controls.revision, controls.folderBrowser(folderTree.windowX, folderTree.width, folderTree.height,
		folderTree.viewWidth, folderTree.topPadding, folderTree.edgeGap, folderTree.stripShare, !Theme.scrollBars,
		folderTree.rimInset))
	// Set by the holder: where the list's rim sits inside the browser's sides, or NaN for the usual place.
	property real rimInset: NaN
	// 1 while the list scrolls (the scroll bar's strip shows), 0 while it fits; the change slides like the layout's
	// (350 ms, InOutCubic). Not while the first folders load, so the browser starts as it should be.
	readonly property int stripSlideMs: 350
	property bool stripSlides: false
	// Android has no scroll bars on its lists (FolderBrowser without its side_bar), so no strip there either.
	property real stripShare: folderTree.fits || !Theme.scrollBars ? 0 : 1
	Behavior on stripShare {
		enabled: folderTree.stripSlides
		NumberAnimation { duration: folderTree.stripSlideMs; easing.type: Easing.InOutCubic }
	}
	readonly property rect viewport: folderTree.shapes.viewport
	readonly property var searchBar: (controls.revision, controls.searchBar())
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
	// TreeView keeps the row heights it asked rowHeightProvider for; a new height (the settings' text scale or
	// spacing) lays the rows out again.
	onRowHeightChanged: tree.forceLayout()
	readonly property var metrics: controls.fontMetrics(Theme.fontFamily, Theme.folderFontSize, Theme.interfaceBold)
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
	// Python draws it through a QIcon picture shown unsmoothed; the rewrite draws the shape itself, smoothed at the
	// screen's own resolution, as an unsmoothed layer came out jagged (the user's request, 2026-12-18).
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
		opacity: folderTree.namesHidden ? 0 : 1
		boundsBehavior: Flickable.StopAtBounds
		// The file browser never scrolls sideways (FolderBrowser: names are cut short instead); the wheel is TopSnap's.
		flickableDirection: Flickable.VerticalFlick
		contentWidth: tree.width
		onRowsChanged: if (tree.rows > 0 && !folderTree.stripSlides) Qt.callLater(() => { folderTree.stripSlides = true })
		// FolderSearch.filter_rows: while a search's matches are in, every row but theirs and their parents' is
		// hidden.
		rowHeightProvider: (rowNumber) => folderTree.filtering
			&& !folderSearch.isKept(folders.pathOf(tree.index(rowNumber, 0))) ? 0 : folderTree.rowHeight

		// QTreeView's keys (moveCursor), on the chosen folder: Up and Down to the folder above or below, Left closes
		// it or goes to its parent, Home and End to the first and last, Page Up and Page Down a viewport's worth of
		// rows. Right goes on to the albums (the user's choice, 2026-12-19: Python's Right opens the folder or goes
		// to its first sub-folder). Tab and a press give the tree the focus.
		activeFocusOnTab: true
		keyNavigationEnabled: false
		// Space is the tree's (opening the folder), not the window's play and pause.
		Keys.onShortcutOverride: (event) => {
			if (folderTree.isOpenKey(event))
				event.accepted = true
		}
		Keys.onPressed: (event) => {
			KeyboardFocus.handleTab(tree, event)
			if (event.accepted)
				return
			// Enter, Return and Space open the chosen folder, or close it when open, as a double click does (the user's
			// request, 2026-12-19; Python's tree swallows them, and its Space plays and pauses).
			if (folderTree.isOpenKey(event)) {
				event.accepted = true
				if (!event.isAutoRepeat)
					folderTree.toggleChosen()
				return
			}
			// The arrows on to the next control (the user's design): Right always to the albums, Up past the top row
			// and Down past the last one to whatever is that way.
			if (event.key === Qt.Key_Right && KeyboardFocus.isArrow(event)) {
				event.accepted = true
				KeyboardFocus.toward(tree, event, folderTree.focusedRowRect())
				return
			}
			const target = folderTree.keyTarget(event.key)
			if (target === undefined)
				return
			event.accepted = true
			if (target >= 0)
				folderTree.selectRow(target)
			else if (event.key === Qt.Key_Up || event.key === Qt.Key_Down)
				KeyboardFocus.toward(tree, event, folderTree.focusedRowRect())
		}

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
			// FolderNameDelegate.paint: a match's name gives up WIGGLE_WIDTH at its right for the wiggle.
			readonly property bool matched: { folderSearch.revision; return folderTree.filtering && folderSearch.isMatch(row.filePath) }
			readonly property int nameRoom: row.matched ? Math.max(0, row.textWidth - folderTree.wiggleWidth) : row.textWidth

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
				width: Math.max(0, row.nameRoom - 2 * folderTree.textMargin)
				elide: Text.ElideRight
				text: row.fileName
				color: Theme.text
				font.family: Theme.fontFamily
				font.pixelSize: Theme.folderFontSize
				font.bold: Theme.interfaceBold
			}
			Rectangle {
				visible: row.chosen
				readonly property int rectBottom: folderTree.rowHeight - 1
				readonly property int rectCenter: Math.floor(rectBottom / 2)
				readonly property real lineY: Math.min(rectBottom - folderTree.underlineBottomGap,
					rectCenter + folderTree.metrics.height / 2 + 1)
				x: row.textLeft + folderTree.underlineInset
				y: controls.pythonRound(lineY - folderTree.underlineThickness / 2)
				width: controls.pythonRound(Math.min(row.nameRoom - 2 * folderTree.underlineInset,
					controls.textAdvance(row.fileName, Theme.fontFamily, Theme.folderFontSize, Theme.interfaceBold)))
				height: folderTree.underlineThickness
				radius: (controls.revision, controls.grooveRadius(width, height, folderTree.underlineRoundness))
				color: Theme.accent
			}
			// wiggle_path after the elided name, drawn with a 2.5 px round pen in the accent.
			Shape {
				id: wiggle
				visible: row.matched
				preferredRendererType: Shape.CurveRenderer
				readonly property int roomForEnd: row.nameRoom - 2 * folderTree.underlineInset
				readonly property real nameEnd: row.textLeft + folderTree.underlineInset + Math.min(roomForEnd,
					controls.elidedTextAdvance(row.fileName, Theme.fontFamily, Theme.folderFontSize, roomForEnd, Theme.interfaceBold))
				readonly property real wiggleLeft: nameEnd + folderTree.wiggleGap
				readonly property real wiggleMiddle: Math.floor((folderTree.rowHeight - 1) / 2) + folderTree.wiggleDrop
				ShapePath {
					fillColor: "transparent"
					strokeColor: Theme.accent
					strokeWidth: folderTree.wigglePen
					capStyle: ShapePath.RoundCap
					joinStyle: ShapePath.RoundJoin
					PathPolyline {
						path: {
							const points = []
							for (let step = 0; step <= folderTree.wiggleSteps; ++step) {
								const amount = step / folderTree.wiggleSteps
								points.push(Qt.point(wiggle.wiggleLeft + folderTree.wiggleLength * amount,
									wiggle.wiggleMiddle + folderTree.wiggleAmplitude
										* Math.sin(amount * folderTree.wiggleTurns + folderTree.wigglePhase)))
							}
							return points
						}
					}
				}
			}
			// QTreeView: a press on a folder's arrow slot opens or closes it without choosing it; a click elsewhere
			// chooses it, and a double click opens or closes it too (expandsOnDoubleClick).
			MouseArea {
				anchors.fill: parent
				function onArrowSlot(x) { return x >= row.textLeft - folderTree.indentation && x < row.textLeft }
				onPressed: (mouse) => {
					KeyboardFocus.press(tree)
					if (onArrowSlot(mouse.x)) {
						tree.toggleExpanded(row.row)
						mouse.accepted = false
					}
				}
				// Not the lift of a long press, which asked for the menu.
				onClicked: if (!TouchPress.held) folderTree.folderChosen(row.filePath)
				onDoubleClicked: (mouse) => {
					if (!onArrowSlot(mouse.x))
						tree.toggleExpanded(row.row)
				}
			}
		}
	}

	// The tree's keys: the row a key moves the chosen folder to (-1 for none: Left closing in place, or Up and Down
	// past the ends, which go on to the next control), or undefined for a key the tree has no use for.
	function rowShown(rowNumber) {
		return !folderTree.filtering || folderSearch.isKept(folders.pathOf(tree.index(rowNumber, 0)))
	}
	function shownFrom(rowNumber, step) {
		for (let candidate = rowNumber; candidate >= 0 && candidate < tree.rows; candidate += step)
			if (folderTree.rowShown(candidate))
				return candidate
		return -1
	}
	function keyTarget(key) {
		const chosen = folders.indexOf(albums.folder)
		const current = chosen.valid ? tree.rowAtIndex(chosen) : -1
		const pageRows = Math.max(1, Math.floor(tree.height / folderTree.rowHeight))
		switch (key) {
		case Qt.Key_Up: return current < 0 ? folderTree.shownFrom(0, 1) : folderTree.shownFrom(current - 1, -1)
		case Qt.Key_Down: return folderTree.shownFrom(current + 1, 1)
		case Qt.Key_Home: return folderTree.shownFrom(0, 1)
		case Qt.Key_End: return folderTree.shownFrom(tree.rows - 1, -1)
		case Qt.Key_PageUp: {
			const above = folderTree.shownFrom(Math.max(0, current - pageRows), 1)
			return above >= 0 ? above : folderTree.shownFrom(0, 1)
		}
		case Qt.Key_PageDown: {
			const below = folderTree.shownFrom(Math.min(tree.rows - 1, current + pageRows), -1)
			return below >= 0 ? below : folderTree.shownFrom(tree.rows - 1, -1)
		}
		case Qt.Key_Left:
			if (current < 0)
				return -1
			if (tree.isExpanded(current)) {
				tree.collapse(current)
				return -1
			}
			return chosen.parent.valid && chosen.parent !== folders.rootIndex ? tree.rowAtIndex(chosen.parent) : -1
		}
		return undefined
	}
	function isOpenKey(event) {
		return (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space)
			&& !(event.modifiers & (Qt.ShiftModifier | Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
	}
	// The chosen folder opens or closes, if it has sub-folders.
	function toggleChosen() {
		const chosen = folders.indexOf(albums.folder)
		const rowNumber = chosen.valid ? tree.rowAtIndex(chosen) : -1
		if (rowNumber >= 0 && folders.hasSubfolders(chosen))
			tree.toggleExpanded(rowNumber)
	}
	// The chosen folder's row, in the view's coordinates (the whole view when it is not shown).
	function focusedRowRect() {
		const chosen = folders.indexOf(albums.folder)
		const rowNumber = chosen.valid ? tree.rowAtIndex(chosen) : -1
		const rowItem = rowNumber >= 0 ? tree.itemAtCell(Qt.point(0, rowNumber)) : null
		return rowItem !== null ? rowItem.mapToItem(tree, 0, 0, rowItem.width, rowItem.height)
			: Qt.rect(0, 0, tree.width, tree.height)
	}
	function selectRow(rowNumber) {
		tree.positionViewAtRow(rowNumber, TableView.Contain)
		folderTree.folderSelected(folders.pathOf(tree.index(rowNumber, 0)))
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
	// PlayerWindow.save_browsing_state and restore_browsing_state: the open folders (each after its parent), one
	// opened again when its row shows (false when it doesn't yet: its parent not open or not loaded), the scroll put
	// back, and a folder scrolled into sight (QTreeView.scrollTo).
	function openFolders() {
		const paths = []
		for (let rowNumber = 0; rowNumber < tree.rows; ++rowNumber)
			if (tree.isExpanded(rowNumber))
				paths.push(folders.pathOf(tree.index(rowNumber, 0)))
		return paths
	}
	function openFolder(path) {
		const index = folders.indexOf(path)
		const rowNumber = index.valid ? tree.rowAtIndex(index) : -1
		if (rowNumber < 0)
			return false
		if (!tree.isExpanded(rowNumber))
			tree.expand(rowNumber)
		return true
	}
	function scrollToValue(value) {
		tree.contentY = tree.originY + Math.max(0, Math.min(folderTree.scrollMaximum, value))
	}
	function showFolder(path) {
		const index = folders.indexOf(path)
		const rowNumber = index.valid ? tree.rowAtIndex(index) : -1
		if (rowNumber >= 0)
			tree.positionViewAtRow(rowNumber, TableView.Contain)
	}
	// FolderBrowser.folders_hidden: while the last run's place is put back the names are not drawn, so the list
	// doesn't jump about as the folders load (show_folders).
	property bool namesHidden: false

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
	readonly property real scrollValue: tree.contentY - tree.originY
	// QTreeViewPrivate::updateScrollBars, per pixel: the wheel's single step is the viewport over one more than the
	// rows that fit in it, at least 2. (Qt counts no more rows than there are, but then nothing scrolls.)
	readonly property int rowsInView: Math.floor(tree.height / folderTree.rowHeight)
	readonly property int leastSingleStep: 2
	readonly property int wheelSingleStep: Math.max(Math.floor(tree.height / (folderTree.rowsInView + 1)),
		folderTree.leastSingleStep)
	// The wheel scrolls as the tree's own (TopSnap leaves FolderBrowser's wheel alone), and the list settles so the
	// row at its top shows whole (TopSnap.candidates: that row's top and bottom).
	Item {
		x: tree.x
		y: tree.y
		width: tree.width
		height: tree.height
		TopSnap {
			id: treeSnap
			value: folderTree.scrollValue
			maximum: folderTree.scrollMaximum
			stepsBetweenStops: false
			candidatesAt: (value) => {
				const top = Math.floor(value / folderTree.rowHeight) * folderTree.rowHeight
				return value < tree.contentHeight ? [top, top + folderTree.rowHeight] : []
			}
			singleStep: folderTree.wheelSingleStep
			pageStep: tree.height
			held: sideBar.held
			onScrollRequested: (value) => tree.contentY = tree.originY + Math.max(0, Math.min(maximum, value))
		}
	}
	Item {
		// Only while the list scrolls; as the list widens, it slides away under the list's rim.
		visible: folderTree.shapes.sideBarShown && folderTree.shapes.sideBarMaskWidth > 0 && folderTree.stripShare > 0
		x: folderTree.sideBarRect.x
		y: folderTree.sideBarRect.y
		width: folderTree.shapes.sideBarMaskWidth
		height: folderTree.sideBarRect.height
		clip: true
		TrackScrollBar {
			id: sideBar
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

	// folder_search.wiggle_path and FolderNameDelegate: WIGGLE_WIDTH; the wiggle starts 4 px past the name, is that
	// width less 6 long, a pixel below the row's middle, in 24 steps, 2.4 px up and down over two turns (12.566
	// radians), its phase going 7 radians a second, redrawn every 33 ms (wiggle_timer).
	readonly property int wiggleWidth: 22
	readonly property int wiggleGap: 4
	readonly property int wiggleLength: folderTree.wiggleWidth - 6
	readonly property int wiggleDrop: 1
	readonly property int wiggleSteps: 24
	readonly property real wiggleAmplitude: 2.4
	readonly property real wiggleTurns: 12.566
	readonly property real wigglePen: 2.5
	readonly property real wiggleRadiansPerSecond: 7
	readonly property int wiggleFrameMs: 33
	readonly property real millisecondsPerSecond: 1000
	readonly property real wiggleStart: Date.now()
	property real wigglePhase: 0
	readonly property bool hasMatches: { folderSearch.revision; return folderTree.filtering && folderSearch.firstMatch() !== "" }
	Timer {
		interval: folderTree.wiggleFrameMs
		repeat: true
		running: folderTree.hasMatches && folderTree.visible
		onTriggered: folderTree.wigglePhase = (Date.now() - folderTree.wiggleStart) / folderTree.millisecondsPerSecond
			* folderTree.wiggleRadiansPerSecond
	}

	// FolderSearch, the view's side: on the first letters what is open and the scroll are kept; matches open the
	// folders above them (all else shut) and scroll to the first in case-folded order; clearing the text shows
	// every folder again, opened and scrolled as before. Folders load in the background, so the ones not loaded yet
	// are opened, and the first match scrolled to, once they are.
	property bool filtering: false
	property var savedExpanded: null
	property real savedScroll: 0
	property var pendingOpen: []
	property string pendingScroll: ""
	// QTreeView.collapseAll. (TreeView.collapseRecursively(-1) leaves this view's folders open: its root is a folder
	// inside the model.) From the bottom up, so each folder's open sub-folders shut before it does and no row moves
	// before it is reached.
	function collapseAll() {
		for (let rowNumber = tree.rows - 1; rowNumber >= 0; --rowNumber) {
			if (tree.isExpanded(rowNumber))
				tree.collapse(rowNumber)
		}
	}
	function expandedPaths() {
		const found = []
		for (let rowNumber = 0; rowNumber < tree.rows; ++rowNumber) {
			if (tree.isExpanded(rowNumber))
				found.push(folders.pathOf(tree.index(rowNumber, 0)))
		}
		return found
	}
	function openPending() {
		let opened = true
		while (opened && folderTree.pendingOpen.length > 0) {
			opened = false
			const remaining = []
			for (const path of folderTree.pendingOpen) {
				const rowNumber = tree.rowAtIndex(folders.indexOf(path))
				if (rowNumber < 0) {
					remaining.push(path)
					continue
				}
				if (!tree.isExpanded(rowNumber))
					tree.expand(rowNumber)
				opened = true
			}
			folderTree.pendingOpen = remaining
		}
		if (folderTree.pendingScroll !== "") {
			const rowNumber = tree.rowAtIndex(folders.indexOf(folderTree.pendingScroll))
			if (rowNumber >= 0) {
				tree.forceLayout()
				tree.positionViewAtRow(rowNumber, TableView.Contain)
				folderTree.pendingScroll = ""
			}
		}
	}
	Connections {
		target: folderSearch
		function onActiveChanged() {
			if (folderSearch.active) {
				folderTree.savedExpanded = folderTree.expandedPaths()
				folderTree.savedScroll = tree.contentY - tree.originY
			}
		}
		// FolderSearch.apply
		function onMatchesChanged() {
			folderTree.filtering = true
			folderTree.collapseAll()
			folderTree.pendingOpen = folderSearch.openedPaths()
			folderTree.pendingScroll = folderSearch.firstMatch()
			tree.forceLayout()
			folderTree.openPending()
		}
		// FolderSearch.clear
		function onCleared() {
			const wasFiltering = folderTree.filtering
			folderTree.filtering = false
			folderTree.pendingScroll = ""
			folderTree.pendingOpen = []
			if (wasFiltering)
				tree.forceLayout()
			if (folderTree.savedExpanded !== null) {
				folderTree.collapseAll()
				folderTree.pendingOpen = folderTree.savedExpanded
				folderTree.openPending()
				tree.forceLayout()
				tree.contentY = tree.originY + Math.min(folderTree.savedScroll,
					Math.max(0, tree.contentHeight - tree.height))
			}
			folderTree.savedExpanded = null
		}
	}
	Connections {
		target: folders
		function onDirectoryLoaded() {
			if (folderTree.filtering)
				tree.forceLayout()
			if (folderTree.pendingOpen.length > 0 || folderTree.pendingScroll !== "")
				folderTree.openPending()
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
	MenuPress {
		onRequested: (windowPoint) => {
			const inView = tree.mapFromItem(null, windowPoint.x, windowPoint.y)
			let path = ""
			if (tree.contains(inView)) {
				const cell = tree.cellAtPosition(tree.contentItem.mapFromItem(null, windowPoint.x, windowPoint.y), true)
				if (cell.y >= 0)
					path = folders.pathOf(tree.index(cell.y, 0))
			}
			folderTree.menuRequested(windowPoint, path)
		}
	}
}
