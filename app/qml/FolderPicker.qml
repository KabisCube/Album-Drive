import QtQuick

// music_folders.MusicFolderDialog: the in-app folder browser that picks the music library's root. A heading, a path
// field (Enter opens the typed folder, absolute or relative to the one shown), Up, Home and Music, the shown folder's
// subfolders (a click opens one), a status line when there is something to say, and Cancel and Select. Selecting
// gives the shown folder (chosen).
FramedWindow {
	id: picker
	// Where it opens (choose_music_directory's start).
	required property string startFolder
	signal chosen(string folder)

	// ScreenFit(self, 480, 680), and responsive.SHORT_HEIGHT: shorter than that the heading hides.
	width: 480
	height: 680
	readonly property real shortHeight: 480
	// The dialog's layout: margins 12, the QVBoxLayout's and QHBoxLayout's spacing (Fusion's 6).
	readonly property real layoutMargin: 12
	readonly property real spacing: 6
	// A ThemedButton's height here (the dump's 74), and the path field's (QLineEdit with 11 px padding).
	readonly property real buttonHeight: 74
	readonly property real fieldHeight: 44
	// The folder rows are laid out like the file browser's rows rather than as the Python app's QListWidget items
	// (user's choice): text_style's row height (max(size + 8, max(27, size * 2 + 1) + folder_vertical_spacing), in
	// the list's font), one line elided like the browser's names, and the browser's underline under the folder the
	// pointer is over instead of the item's dark hover background. QListWidget::item's 8 px side padding and the
	// item text's margin (PM_FocusFrameHMargin + 1) stay; FolderNameDelegate's underline: 2 px into the name's
	// rect, 3 px thick, at min(rect bottom - 2, rect middle + font height / 2 + 1), its ends rounded faster than
	// a groove (UNDERLINE_ROUNDNESS_SCALE).
	readonly property int rowLeastRoom: 8
	readonly property int rowBaseHeight: 27
	readonly property int leastSpacing: -12
	readonly property int mostSpacing: 40
	readonly property int rowSpacing: Math.max(picker.leastSpacing, Math.min(picker.mostSpacing,
		Theme.folderVerticalSpacing))
	readonly property int rowHeight: Math.max(Theme.mainFontSize + picker.rowLeastRoom,
		Math.max(picker.rowBaseHeight, Theme.mainFontSize * 2 + 1) + picker.rowSpacing)
	readonly property var rowMetrics: controls.fontMetrics(Theme.fontFamily, Theme.mainFontSize)
	readonly property real itemPaddingX: 8
	readonly property real itemTextMargin: 3
	readonly property int underlineInset: 2
	readonly property int underlineBottomGap: 2
	readonly property int underlineThickness: 3
	readonly property real underlineRoundness: 40 / 32
	// themes.SCROLLBAR_STYLE: the list's scroll bar is 60 wide, its groove 12 from its ends and 6 from its sides;
	// QApplication.wheelScrollLines: rows a wheel notch scrolls (ScrollPerItem).
	readonly property real scrollBarWidth: 60
	readonly property real grooveEnd: 12
	readonly property real grooveSide: 6
	readonly property int wheelRows: 3
	readonly property real wheelNotch: 120
	// ScrollEdgeFade's height.
	readonly property real fadeHeight: 24

	// The shown folder and its listing (open_directory).
	property string directory: ""
	property var names: []
	property string status: ""
	property bool selectable: true
	property int topRow: 0

	function openDirectory(folder) {
		picker.directory = folder
		const listing = folderListing.subfolders(folder)
		if (listing.readable) {
			picker.names = listing.folders
			picker.status = listing.folders.length === 0 ? "No subfolders. You can select this folder." : ""
			picker.selectable = true
		} else {
			picker.names = []
			picker.status = Qt.platform.os === "android"
				? "Cannot open this folder. Check storage access in Android settings."
				: "Cannot open this folder. You may not have permission to read it."
			picker.selectable = false
		}
		picker.topRow = 0
		pathField.text = folderListing.shownPath(folder)
	}
	// go_to_typed_path: false when the typed path is no folder.
	function goToTypedPath() {
		const path = folderListing.typedPath(pathField.text, picker.directory)
		if (folderListing.isFolder(path)) {
			picker.openDirectory(path)
			return true
		}
		picker.status = "\"" + folderListing.shownPath(path) + "\" is not a folder."
		return false
	}
	// choose: a path typed but not yet opened with Enter is what the person means to select.
	function choose() {
		if (pathField.text.trim() !== folderListing.shownPath(picker.directory) && !picker.goToTypedPath())
			return
		if (picker.selectable) {
			picker.chosen(picker.directory)
			picker.accept()
		}
	}

	title: "Set music library root"
	modality: Qt.ApplicationModal
	Component.onCompleted: picker.openDirectory(picker.startFolder)
	onVisibleChanged: {
		if (picker.visible)
			pathField.focusField()
	}
	Shortcut {
		sequences: [StandardKey.Cancel, "Back"]
		onActivated: picker.reject()
	}

	readonly property real left: picker.contentLeft + picker.layoutMargin
	readonly property real innerWidth: Math.max(0, picker.width - picker.left - picker.contentRight - picker.layoutMargin)
	readonly property real top: picker.contentTop + picker.layoutMargin
	readonly property real bottom: picker.height - picker.contentBottom - picker.layoutMargin

	// The heading: the title in the heading font, word-wrapped; hidden on short windows.
	readonly property bool headingShown: picker.height >= picker.shortHeight
	readonly property real headingHeight: controls.wrappedTextHeight(picker.title, Theme.fontFamily,
		Theme.headingFontSize, picker.innerWidth)
	Text {
		objectName: "heading"
		visible: picker.headingShown
		x: picker.left
		y: picker.top
		width: picker.innerWidth
		height: picker.headingHeight
		verticalAlignment: Text.AlignVCenter
		wrapMode: Text.WordWrap
		text: picker.title
		color: Theme.text
		font.family: Theme.fontFamily
		font.pixelSize: Theme.headingFontSize
		font.bold: true
	}

	ThemedField {
		id: pathField
		objectName: "pathField"
		x: picker.left
		y: picker.top + (picker.headingShown ? picker.headingHeight + picker.spacing : 0)
		width: picker.innerWidth
		height: picker.fieldHeight
		placeholderText: "Type a folder path and press Enter"
		onAccepted: picker.goToTypedPath()
	}

	// QHBoxLayout with equal stretch: each cell's edges rounded from the evenly shared width.
	function cellLeft(index, count) {
		const share = (picker.innerWidth - (count - 1) * picker.spacing) / count
		return Math.round(index * (share + picker.spacing))
	}
	function cellWidth(index, count) {
		const share = (picker.innerWidth - (count - 1) * picker.spacing) / count
		return Math.round(index * (share + picker.spacing) + share) - picker.cellLeft(index, count)
	}
	readonly property real placesTop: pathField.y + pathField.height + picker.spacing
	// The places: Up (not at the top of a drive), Home, and Music (only if that folder is there).
	function placeFolder(place) {
		if (place === "Up")
			return folderListing.parentFolder(picker.directory)
		return place === "Home" ? folderListing.homeFolder : folderListing.musicFolder
	}
	function placeEnabled(place) {
		if (place === "Up")
			return folderListing.parentFolder(picker.directory) !== picker.directory
		return place === "Home" || folderListing.isFolder(folderListing.musicFolder)
	}
	Repeater {
		model: ["Up", "Home", "Music"]
		delegate: RaisedButton {
			required property string modelData
			required property int index
			objectName: "place-" + modelData
			x: picker.left + picker.cellLeft(index, 3)
			y: picker.placesTop
			width: picker.cellWidth(index, 3)
			height: picker.buttonHeight
			text: modelData
			enabled: picker.directory !== "" && picker.placeEnabled(modelData)
			windowX: x
			viewWidth: picker.width
			onClicked: picker.openDirectory(picker.placeFolder(modelData))
		}
	}

	// The status line, word-wrapped, between the list and the actions while it has something to say.
	readonly property real actionsTop: picker.bottom - picker.buttonHeight
	readonly property real statusHeight: picker.status === "" ? 0 : controls.wrappedTextHeight(picker.status,
		Theme.fontFamily, Theme.mainFontSize, picker.innerWidth)
	Text {
		objectName: "status"
		visible: picker.status !== ""
		x: picker.left
		y: picker.actionsTop - picker.spacing - picker.statusHeight
		width: picker.innerWidth
		height: picker.statusHeight
		verticalAlignment: Text.AlignVCenter
		wrapMode: Text.WordWrap
		text: picker.status
		color: Theme.text
		font.family: Theme.fontFamily
		font.pixelSize: Theme.mainFontSize
		font.bold: true
	}

	// The folder list (QListWidget, scrolled an item at a time).
	readonly property real listTop: picker.placesTop + picker.buttonHeight + picker.spacing
	readonly property real listBottom: picker.actionsTop - picker.spacing
		- (picker.status === "" ? 0 : picker.statusHeight + picker.spacing)
	readonly property real listHeight: Math.max(0, picker.listBottom - picker.listTop)
	// The scroll bar beside the rows once they need one. ScrollPerItem: the last page holds the rows that fit.
	readonly property var layout: {
		const needsBar = picker.names.length * picker.rowHeight > picker.listHeight
		const viewWidth = needsBar ? Math.max(0, picker.innerWidth - picker.scrollBarWidth) : picker.innerWidth
		const fitting = Math.max(1, Math.floor(picker.listHeight / picker.rowHeight))
		return {viewWidth: viewWidth, maximum: Math.max(0, picker.names.length - fitting), pageStep: fitting}
	}
	function scrollTo(row) {
		picker.topRow = Math.max(0, Math.min(picker.layout.maximum, row))
	}
	onLayoutChanged: picker.scrollTo(picker.topRow)

	Item {
		id: listView
		objectName: "folderList"
		x: picker.left
		y: picker.listTop
		width: picker.layout.viewWidth
		height: picker.listHeight
		clip: true
		Column {
			y: -picker.topRow * picker.rowHeight
			Repeater {
				model: picker.names
				delegate: Item {
					id: item
					required property string modelData
					required property int index
					objectName: "row-" + index
					width: listView.width
					height: picker.rowHeight
					readonly property real textLeft: picker.itemPaddingX
					readonly property real textWidth: Math.max(0, item.width - 2 * picker.itemPaddingX)
					Text {
						id: rowText
						objectName: "rowText-" + item.index
						x: item.textLeft + picker.itemTextMargin
						// QStyle.alignedRect: the line centred in the row on whole pixels, its baseline its ascent down.
						y: Math.floor((picker.rowHeight - picker.rowMetrics.height) / 2) + picker.rowMetrics.ascent
							- baselineOffset
						width: Math.max(0, item.textWidth - 2 * picker.itemTextMargin)
						elide: Text.ElideRight
						text: item.modelData
						color: Theme.text
						font.family: Theme.fontFamily
						font.pixelSize: Theme.mainFontSize
						font.bold: true
					}
					Rectangle {
						visible: itemMouse.containsMouse
						readonly property int rectBottom: picker.rowHeight - 1
						readonly property int rectCenter: Math.floor(rectBottom / 2)
						readonly property real lineY: Math.min(rectBottom - picker.underlineBottomGap,
							rectCenter + picker.rowMetrics.height / 2 + 1)
						x: item.textLeft + picker.underlineInset
						y: controls.pythonRound(lineY - picker.underlineThickness / 2)
						width: controls.pythonRound(Math.min(item.textWidth - 2 * picker.underlineInset,
							controls.textAdvance(item.modelData, Theme.fontFamily, Theme.mainFontSize)))
						height: picker.underlineThickness
						radius: controls.grooveRadius(width, height, picker.underlineRoundness)
						color: Theme.accent
					}
					MouseArea {
						id: itemMouse
						anchors.fill: parent
						hoverEnabled: true
						onClicked: picker.openDirectory(picker.directory + (picker.directory.endsWith("/") ? "" : "/")
							+ item.modelData)
					}
				}
			}
		}
		WheelHandler {
			acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
			onWheel: (event) => picker.scrollTo(picker.topRow
				- Math.round(event.angleDelta.y / picker.wheelNotch) * picker.wheelRows)
		}
		EdgeFade {
			width: listView.width
			height: Math.min(picker.fadeHeight, Math.floor(listView.height / 4))
			atBottom: false
			shown: picker.topRow > 0
			color: Theme.background
		}
		EdgeFade {
			readonly property real fadeHeight: Math.min(picker.fadeHeight, Math.floor(listView.height / 4))
			y: listView.height - fadeHeight
			width: listView.width
			height: fadeHeight
			atBottom: true
			shown: picker.topRow < picker.layout.maximum
			color: Theme.background
		}
	}
	TrackScrollBar {
		objectName: "scrollBar"
		visible: picker.layout.maximum > 0
		x: listView.x + listView.width
		y: listView.y
		width: picker.scrollBarWidth
		height: listView.height
		windowX: x
		value: picker.topRow
		maximum: picker.layout.maximum
		pageStep: picker.layout.pageStep
		grooveTop: picker.grooveEnd
		grooveBottom: picker.grooveEnd
		grooveSide: picker.grooveSide
		surface: Theme.background
		accent: Theme.accent
		railAccent: Theme.backgroundAccent
		onMoved: (value) => picker.scrollTo(value)
	}

	RaisedButton {
		x: picker.left + picker.cellLeft(0, 2)
		y: picker.actionsTop
		width: picker.cellWidth(0, 2)
		height: picker.buttonHeight
		objectName: "cancel"
		text: "Cancel"
		windowX: x
		viewWidth: picker.width
		onClicked: picker.reject()
	}
	RaisedButton {
		x: picker.left + picker.cellLeft(1, 2)
		y: picker.actionsTop
		width: picker.cellWidth(1, 2)
		height: picker.buttonHeight
		objectName: "select"
		text: "Select"
		highlighted: true
		enabled: picker.selectable
		windowX: x
		viewWidth: picker.width
		onClicked: picker.choose()
	}
}
