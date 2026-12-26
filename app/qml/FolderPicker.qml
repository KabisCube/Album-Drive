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
	// file_suffixes (choose_image_file): the folder's files with these suffixes are listed after its folders (shown
	// with a slash), and picking one, or typing its path, gives it (fileChosen); there is no Select button.
	property var fileSuffixes: []
	readonly property bool picksFiles: picker.fileSuffixes.length > 0
	signal fileChosen(string path)

	// ScreenFit(self, 480, 680), and responsive.SHORT_HEIGHT: shorter than that the heading hides.
	fitWidth: 480
	fitHeight: 680
	readonly property real shortHeight: 480
	// The dialog's layout: margins 12, the QVBoxLayout's and QHBoxLayout's spacing (Fusion's 6).
	readonly property real layoutMargin: 12
	readonly property real spacing: 6
	// A ThemedButton's height here (the dump's 74 at button size 44), and the path field's (QLineEdit with 11 px padding).
	readonly property real buttonHeight: Theme.scaledButton(Theme.buttonFaceBase) + Theme.controlHeadroom + 2 * Theme.buttonShadow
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
	readonly property var rowMetrics: controls.fontMetrics(Theme.fontFamily, Theme.mainFontSize, Theme.interfaceBold)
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
	// ScrollEdgeFade's height.
	readonly property real fadeHeight: 24

	// The shown folder and its listing (open_directory): the rows' names, and which of them are files.
	property string directory: ""
	property var names: []
	property var fileRows: []
	property string status: ""
	property bool selectable: true
	property int topRow: 0

	// The step above the drives' tops (the user's design: Up at a drive's top lists the drives, on every platform; a
	// click opens one). Nothing there can be selected; a typed path still opens.
	property bool showingDrives: false
	property var drivePaths: []
	function openDrives() {
		const drives = folderListing.drives()
		picker.showingDrives = true
		picker.directory = ""
		picker.names = drives.map(drive => drive.name)
		picker.drivePaths = drives.map(drive => drive.path)
		picker.fileRows = drives.map(() => false)
		picker.status = ""
		picker.selectable = false
		picker.scrollTo(0)
		pathField.text = ""
	}
	function goUp() {
		if (folderListing.isDriveTop(picker.directory))
			picker.openDrives()
		else
			picker.openDirectory(folderListing.parentFolder(picker.directory))
	}
	function openDirectory(folder) {
		picker.showingDrives = false
		picker.directory = folder
		const listing = folderListing.subfolders(folder)
		const files = picker.picksFiles ? folderListing.filesWithSuffixes(folder, picker.fileSuffixes).files : []
		if (listing.readable) {
			picker.names = listing.folders.concat(files)
			picker.fileRows = listing.folders.map(() => false).concat(files.map(() => true))
			if (picker.picksFiles)
				picker.status = files.length === 0 ? "No images in this folder." : ""
			else
				picker.status = listing.folders.length === 0 ? "No subfolders. You can select this folder." : ""
			picker.selectable = true
		} else {
			picker.names = []
			picker.fileRows = []
			picker.status = Qt.platform.os === "android"
				? "Cannot open this folder. Check storage access in Android settings."
				: "Cannot open this folder. You may not have permission to read it."
			picker.selectable = false
		}
		picker.scrollTo(0)
		pathField.text = folderListing.shownPath(folder)
	}
	// go_to_typed_path: false when the typed path is no folder.
	function goToTypedPath() {
		const path = folderListing.typedPath(pathField.text, picker.directory)
		if (folderListing.isFolder(path)) {
			picker.openDirectory(path)
			return true
		}
		if (picker.picksFiles && folderListing.isFileWithSuffix(path, picker.fileSuffixes)) {
			picker.pickFile(path)
			return true
		}
		picker.status = "\"" + (path === "" ? pathField.text.trim() : folderListing.shownPath(path)) + (picker.picksFiles
			? "\" is not a folder or a JPG or PNG image." : "\" is not a folder.")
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

	function pickFile(path) {
		picker.fileChosen(path)
		picker.accept()
	}
	function childPath(name) {
		return picker.directory + (picker.directory.endsWith("/") ? "" : "/") + name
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

	readonly property real placesTop: pathField.y + pathField.height + picker.spacing
	// The places: Up (to the folder above, or from a drive's top to the drives; not from the drives), Home, and Music
	// (only if that folder is there).
	function openPlace(place) {
		if (place === "Up")
			picker.goUp()
		else
			picker.openDirectory(place === "Home" ? folderListing.homeFolder : folderListing.musicFolder)
	}
	function placeEnabled(place) {
		if (place === "Up")
			return !picker.showingDrives && picker.directory !== ""
		return place === "Home" || folderListing.isFolder(folderListing.musicFolder)
	}
	PagedRow {
		id: placesRow
		objectName: "placesRow"
		x: picker.left
		y: picker.placesTop
		width: picker.innerWidth
		height: picker.buttonHeight
		spacing: picker.spacing
		windowX: x
		viewWidth: picker.width
		Repeater {
			model: ["Up", "Home", "Music"]
			delegate: RaisedButton {
				required property string modelData
				required property int index
				objectName: "place-" + modelData
				height: picker.buttonHeight
				text: modelData
				enabled: picker.placeEnabled(modelData)
				windowX: placesRow.contentWindowX + x
				viewWidth: picker.width
				onClicked: picker.openPlace(modelData)
			}
		}
	}

	// The status line, word-wrapped, between the list and the actions while it has something to say.
	readonly property real actionsTop: picker.bottom - picker.buttonHeight
	readonly property real statusHeight: picker.status === "" ? 0 : controls.wrappedTextHeight(picker.status,
		Theme.fontFamily, Theme.mainFontSize, picker.innerWidth, Theme.interfaceBold)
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
		font.bold: Theme.interfaceBold
	}

	// The folder list (QListWidget, scrolled an item at a time).
	readonly property real listTop: picker.placesTop + picker.buttonHeight + picker.spacing
	readonly property real listBottom: picker.actionsTop - picker.spacing
		- (picker.status === "" ? 0 : picker.statusHeight + picker.spacing)
	readonly property real listHeight: Math.max(0, picker.listBottom - picker.listTop)
	// The scroll bar beside the rows once they need one. ScrollPerItem: the last page holds the rows that fit.
	readonly property var layout: {
		// Android has no scroll bars on its lists (ScrollShadowInstaller: ScrollBarAlwaysOff).
		const needsBar = !picker.touchScrolls && picker.names.length * picker.rowHeight > picker.listHeight
		const viewWidth = needsBar ? Math.max(0, picker.innerWidth - picker.scrollBarWidth) : picker.innerWidth
		const fitting = Math.max(1, Math.floor(picker.listHeight / picker.rowHeight))
		return {viewWidth: viewWidth, maximum: Math.max(0, picker.names.length - fitting), pageStep: fitting}
	}
	function scrollTo(row) {
		picker.topRow = Math.max(0, Math.min(picker.layout.maximum, row))
		if (picker.touchScrolls)
			picker.pixelScroll = Math.min(picker.topRow * picker.rowHeight, picker.pixelMaximum)
	}
	onLayoutChanged: picker.scrollTo(picker.topRow)
	// On Android a finger scrolls the list by the pixel (touch_input.TouchGestures, ScrollPerPixel); the top row is then
	// the one at the list's top edge.
	readonly property bool touchScrolls: Qt.platform.os === "android"
	property real pixelScroll: 0
	readonly property real pixelMaximum: Math.max(0, picker.names.length * picker.rowHeight - picker.listHeight)
	onPixelMaximumChanged: if (picker.pixelScroll > picker.pixelMaximum) picker.scrollPixelsTo(picker.pixelMaximum)
	function scrollPixelsTo(pixel) {
		picker.pixelScroll = Math.max(0, Math.min(picker.pixelMaximum, pixel))
		picker.topRow = Math.min(picker.layout.maximum, Math.floor(picker.pixelScroll / picker.rowHeight))
	}
	readonly property real shownScroll: picker.touchScrolls ? picker.pixelScroll : picker.topRow * picker.rowHeight

	Item {
		id: listView
		objectName: "folderList"
		x: picker.left
		y: picker.listTop
		width: picker.layout.viewWidth
		height: picker.listHeight
		clip: true
		Column {
			y: -picker.shownScroll
			Repeater {
				model: picker.names
				delegate: Item {
					id: item
					required property string modelData
					required property int index
					objectName: "row-" + index
					readonly property bool isFile: picker.fileRows[item.index] === true
					// A folder shows with a slash when files are listed too.
					readonly property string shownName: picker.picksFiles && !item.isFile && !picker.showingDrives
						? item.modelData + "/"
						: item.modelData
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
						text: item.shownName
						color: Theme.text
						font.family: Theme.fontFamily
						font.pixelSize: Theme.mainFontSize
						font.bold: Theme.interfaceBold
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
							controls.textAdvance(item.shownName, Theme.fontFamily, Theme.mainFontSize, Theme.interfaceBold)))
						height: picker.underlineThickness
						radius: (controls.revision, controls.grooveRadius(width, height, picker.underlineRoundness))
						color: Theme.accent
					}
					MouseArea {
						id: itemMouse
						anchors.fill: parent
						hoverEnabled: true
						onClicked: {
							if (picker.showingDrives)
								picker.openDirectory(picker.drivePaths[item.index])
							else if (item.isFile)
								picker.pickFile(picker.childPath(item.modelData))
							else
								picker.openDirectory(picker.childPath(item.modelData))
						}
					}
				}
			}
		}
		WheelSteps {
			value: picker.topRow
			maximum: picker.layout.maximum
			pageStep: picker.layout.pageStep
			onScrollRequested: (value) => picker.scrollTo(value)
		}
		// ScrollEdgeShadows' fades (background_only): painted on the list's background, under the rows' names.
		EdgeFade {
			objectName: "topFade"
			z: -1
			width: listView.width
			height: Math.min(picker.fadeHeight, Math.floor(listView.height / 4))
			atBottom: false
			shown: picker.shownScroll > 0
			color: Theme.background
		}
		EdgeFade {
			objectName: "bottomFade"
			z: -1
			readonly property real fadeHeight: Math.min(picker.fadeHeight, Math.floor(listView.height / 4))
			y: listView.height - fadeHeight
			width: listView.width
			height: fadeHeight
			atBottom: true
			shown: picker.touchScrolls ? picker.pixelScroll < picker.pixelMaximum : picker.topRow < picker.layout.maximum
			color: Theme.background
		}
		TouchFlick {
			position: picker.pixelScroll
			maximum: picker.pixelMaximum
			onMoved: (value) => picker.scrollPixelsTo(value)
		}
	}
	TrackScrollBar {
		objectName: "scrollBar"
		visible: !picker.touchScrolls && picker.layout.maximum > 0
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

	PagedRow {
		id: actionRow
		x: picker.left
		y: picker.actionsTop
		width: picker.innerWidth
		height: picker.buttonHeight
		spacing: picker.spacing
		windowX: x
		viewWidth: picker.width
		RaisedButton {
			id: cancelButton
			// Alone in the row when there is no Select button.
			height: picker.buttonHeight
			objectName: "cancel"
			text: "Cancel"
			windowX: actionRow.contentWindowX + x
			viewWidth: picker.width
			onClicked: picker.reject()
		}
		RaisedButton {
			id: selectButton
			height: picker.buttonHeight
			objectName: "select"
			visible: !picker.picksFiles
			text: "Select"
			highlighted: true
			enabled: picker.selectable
			windowX: actionRow.contentWindowX + x
			viewWidth: picker.width
			onClicked: picker.choose()
		}
	}
}
