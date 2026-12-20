import QtQuick
import AlbumDrive

// metadata_editor.MetadataEditor: View metadata for an album (all its tracks) or one track. A heading naming what is
// edited and a hint, the Fields, Artwork and All tags tabs, the status line (and, after a save some files refused, the
// errors), a hint that nothing is written before Save, and Cancel and Save. The work (reading, keeping changes,
// saving) is MetadataSession's. Narrow windows put each field's label above it and shorten the edit buttons' text;
// narrow or short ones hide the hints (update_layout).
// The All tags tab lists TagLib's tag names and values (the app's tag of each file) instead of mutagen's frames; tags
// TagLib cannot read are listed so they can be removed. Python squeezes its buttons flat when the All tags page does
// not fit the window; here the buttons keep their height and the tag table is shorter instead.
FramedWindow {
	id: editor
	// The album map (AlbumListModel.album) and, for one track, its index in the album's tracks (-1: the whole album).
	required property var album
	property int trackIndex: -1
	readonly property bool wholeAlbum: editor.trackIndex < 0
	readonly property var track: editor.wholeAlbum ? null : editor.album.tracks[editor.trackIndex]
	readonly property var paths: editor.wholeAlbum ? editor.album.tracks.map((item) => item.path) : [editor.track.path]
	// saving, saved, saveFinished, as MetadataSession gives them.
	signal savingStarted(var paths)
	signal saved(var paths)
	signal saveFinished()

	title: editor.wholeAlbum ? "Album metadata" : "Track metadata"
	// ScreenFit(self, 800, 720).
	fitWidth: 800
	fitHeight: 720
	modality: Qt.WindowModal

	property alias session: metadata
	MetadataSession {
		id: metadata
		onSavingStarted: (paths) => editor.savingStarted(paths)
		onSaved: (paths) => editor.saved(paths)
		onSaveFinished: editor.saveFinished()
		onCompleted: editor.accept()
		onCancelled: editor.finish(false)
	}
	Component.onCompleted: metadata.load(editor.paths)

	// done: closing during a load stops it and closes once it has stopped; closing during a save waits for it.
	onClosing: (close) => {
		if (metadata.saving) {
			close.accepted = false
		} else if (metadata.busy) {
			close.accepted = false
			metadata.cancel()
		}
	}
	Shortcut {
		sequences: [StandardKey.Cancel, "Back"]
		onActivated: editor.close()
	}

	// responsive.NARROW_WIDTH and SHORT_HEIGHT.
	readonly property real narrowWidth: 640
	readonly property real shortHeight: 480
	readonly property bool narrow: editor.width < editor.narrowWidth
	readonly property bool compact: editor.narrow || editor.height < editor.shortHeight

	// The dialog's layout margins and spacing, and the pages' (a QWidget's layout inside the tab widget), measured
	// from the Python app (reference-app/editor-probe: content 19 px in from the window's edge, the pages' 9 px in).
	readonly property real layoutMargin: 11
	readonly property real pageMargin: 9
	readonly property real spacing: 6
	// A ThemedButton's height (sizeHint: a 44 px face at the button scale, a headroom and two shadows).
	readonly property real buttonHeight: Theme.scaledButton(Theme.buttonFaceBase) + Theme.controlHeadroom + 2 * Theme.buttonShadow
	// ButtonTextSizing: every text button in the window shares the smallest size at which all of theirs fit.
	readonly property int buttonTextSize: Math.min(tabBar.fittedSize, cancelButton.fittedSize, saveButton.fittedSize,
		replaceButton.fittedSize, removeArtworkButton.fittedSize, addTagButton.fittedSize, editTagButton.fittedSize,
		removeTagButton.fittedSize)

	readonly property real left: editor.contentLeft + editor.layoutMargin
	readonly property real innerWidth: Math.max(0, editor.width - editor.left - editor.contentRight - editor.layoutMargin)
	readonly property real top: editor.contentTop + editor.layoutMargin
	readonly property real bottom: editor.height - editor.contentBottom - editor.layoutMargin

	// QHBoxLayout with equal stretch: each cell's edges rounded from the evenly shared width.
	function cellLeft(index, count, width) {
		const share = (width - (count - 1) * editor.spacing) / count
		return Math.round(index * (share + editor.spacing))
	}
	function cellWidth(index, count, width) {
		const share = (width - (count - 1) * editor.spacing) / count
		return Math.round(index * (share + editor.spacing) + share) - editor.cellLeft(index, count, width)
	}
	// bold: the scope heading's (settingsSection's font-weight: bold); otherwise the interface font's weight.
	function labelHeight(text, pixelSize, width, bold) {
		return controls.wrappedTextHeight(text, Theme.fontFamily, pixelSize, width, bold ?? Theme.interfaceBold)
	}

	// The heading (settingsSection) and the hint under it.
	readonly property string scopeText: editor.wholeAlbum
		? "Editing all " + editor.album.tracks.length + " tracks in “" + editor.album.title + "”"
		: "Editing “" + editor.track.title + "”"
	readonly property string hintText: editor.wholeAlbum ? "Only fields you change will be applied to every track."
		: editor.track.path
	readonly property real scopeHeight: editor.labelHeight(editor.scopeText, Theme.settingsHeadingFontSize, editor.innerWidth, true)
	readonly property real hintHeight: editor.compact ? 0 : editor.labelHeight(editor.hintText, Theme.mainFontSize,
		editor.innerWidth)
	Text {
		objectName: "scope"
		x: editor.left
		y: editor.top
		width: editor.innerWidth
		height: editor.scopeHeight
		verticalAlignment: Text.AlignVCenter
		wrapMode: Text.WordWrap
		text: editor.scopeText
		color: Theme.text
		font.family: Theme.fontFamily
		font.pixelSize: Theme.settingsHeadingFontSize
		font.bold: true
	}
	Text {
		objectName: "hint"
		visible: !editor.compact
		x: editor.left
		y: editor.top + editor.scopeHeight + editor.spacing
		width: editor.innerWidth
		height: editor.hintHeight
		verticalAlignment: Text.AlignVCenter
		wrapMode: Text.WrapAtWordBoundaryOrAnywhere
		text: editor.hintText
		color: Theme.text
		font.family: Theme.fontFamily
		font.pixelSize: Theme.mainFontSize
		font.bold: Theme.interfaceBold
	}

	// From the bottom: the buttons, the write hint, the error details and the status line.
	readonly property real actionsTop: editor.bottom - editor.buttonHeight
	readonly property real writeHintHeight: editor.compact ? 0 : editor.labelHeight(writeHint.text, Theme.mainFontSize,
		editor.innerWidth)
	// Each part's top; a hidden part takes no room and no spacing.
	readonly property real writeHintTop: editor.actionsTop - (editor.compact ? 0 : editor.spacing + editor.writeHintHeight)
	// error_details: a read-only text box at most 120 high.
	readonly property real errorDetailsMaxHeight: 120
	readonly property bool errorsShown: metadata.errorDetails !== ""
	readonly property real errorsTop: editor.writeHintTop
		- (editor.errorsShown ? editor.spacing + editor.errorDetailsMaxHeight : 0)
	readonly property real statusHeight: editor.labelHeight(metadata.status, Theme.mainFontSize, editor.innerWidth)
	readonly property real statusTop: editor.errorsTop - editor.spacing - editor.statusHeight
	Text {
		objectName: "status"
		x: editor.left
		y: editor.statusTop
		width: editor.innerWidth
		height: editor.statusHeight
		verticalAlignment: Text.AlignVCenter
		wrapMode: Text.WordWrap
		text: metadata.status
		color: Theme.text
		font.family: Theme.fontFamily
		font.pixelSize: Theme.mainFontSize
		font.bold: Theme.interfaceBold
	}
	ThemedTextArea {
		objectName: "errorDetails"
		visible: editor.errorsShown
		x: editor.left
		y: editor.errorsTop
		width: editor.innerWidth
		height: editor.errorDetailsMaxHeight
		windowX: x
		readOnly: true
		text: metadata.errorDetails
	}
	Text {
		id: writeHint
		objectName: "writeHint"
		visible: !editor.compact
		x: editor.left
		y: editor.writeHintTop
		width: editor.innerWidth
		height: editor.writeHintHeight
		verticalAlignment: Text.AlignVCenter
		wrapMode: Text.WordWrap
		text: "Changes are written to the audio files only when you press Save."
		color: Theme.text
		font.family: Theme.fontFamily
		font.pixelSize: Theme.mainFontSize
		font.bold: Theme.interfaceBold
	}
	RaisedButton {
		id: cancelButton
		objectName: "cancel"
		readonly property int fittedSize: controls.fittedButtonTextSize(text, Theme.fontFamily, Theme.buttonFontSize,
			shapes.faceRect, false, Theme.interfaceBold)
		x: editor.left + editor.cellLeft(0, 2, editor.innerWidth)
		y: editor.actionsTop
		width: editor.cellWidth(0, 2, editor.innerWidth)
		height: editor.buttonHeight
		text: "Cancel"
		textSize: editor.buttonTextSize
		enabled: !metadata.saving
		windowX: x
		viewWidth: editor.width
		onClicked: editor.close()
	}
	RaisedButton {
		id: saveButton
		objectName: "save"
		readonly property int fittedSize: controls.fittedButtonTextSize(text, Theme.fontFamily, Theme.buttonFontSize,
			shapes.faceRect, false, Theme.interfaceBold)
		x: editor.left + editor.cellLeft(1, 2, editor.innerWidth)
		y: editor.actionsTop
		width: editor.cellWidth(1, 2, editor.innerWidth)
		height: editor.buttonHeight
		text: "Save"
		textSize: editor.buttonTextSize
		highlighted: true
		enabled: metadata.canSave
		windowX: x
		viewWidth: editor.width
		onClicked: metadata.save()
	}

	// The tab widget: its bar, then the page between the hint and the status line.
	readonly property real tabsTop: editor.top + editor.scopeHeight + editor.spacing
		+ (editor.compact ? 0 : editor.hintHeight + editor.spacing)
	readonly property bool tabsEnabled: metadata.loaded && !metadata.saving
	ChunkyTabBar {
		id: tabBar
		objectName: "tabBar"
		x: editor.left
		y: editor.tabsTop
		width: implicitWidth
		height: implicitHeight
		tabs: ["Fields", "Artwork", "All tags"]
		textSize: editor.buttonTextSize
		enabled: editor.tabsEnabled
		windowX: x
		viewWidth: editor.width
	}
	readonly property rect page: Qt.rect(editor.left, editor.tabsTop + tabBar.height, editor.innerWidth,
		Math.max(0, editor.statusTop - editor.spacing - editor.tabsTop - tabBar.height))

	// ---- Fields: a scrolled form, a label and an editor a row ----
	// QFormLayout: margins 18 across (8 narrow) and 16 down, spacing 10; the label column as wide as the widest label;
	// each label in a box 36 high at its row's top (measured), its text centred in it; comment and lyrics are
	// QPlainTextEdits 80 and 120 high. Narrow (WrapAllRows), each label is above its editor.
	readonly property real formMarginX: editor.narrow ? 8 : 18
	readonly property real formMarginY: 16
	readonly property real formSpacing: 10
	readonly property real formLabelBoxHeight: 36
	readonly property real lineEditHeight: 44
	readonly property real commentHeight: 80
	readonly property real lyricsHeight: 120
	readonly property var labelMetrics: controls.fontMetrics(Theme.fontFamily, Theme.mainFontSize, Theme.interfaceBold)
	readonly property real labelColumnWidth: {
		let widest = 0
		for (const row of metadata.fieldRows)
			widest = Math.max(widest, controls.labelWidth(row.label, Theme.fontFamily, Theme.mainFontSize, Theme.interfaceBold))
		return widest
	}
	function editorHeight(id) {
		return id === "lyrics" ? editor.lyricsHeight : id === "comment" ? editor.commentHeight : editor.lineEditHeight
	}
	// Each row's top, and the form's height.
	readonly property var formRows: {
		const tops = []
		let y = editor.formMarginY
		for (const row of metadata.fieldRows) {
			tops.push(y)
			const labelPart = editor.narrow ? editor.labelMetrics.height + editor.formSpacing : 0
			y += labelPart + Math.max(editor.narrow ? 0 : editor.formLabelBoxHeight, editor.editorHeight(row.id))
				+ editor.formSpacing
		}
		return {tops: tops, height: y - editor.formSpacing + editor.formMarginY}
	}
	// The scroll bar as SCROLLBAR_STYLE sets it (60 wide, its groove 12 from its ends and 6 from its sides); a wheel
	// notch scrolls QApplication.wheelScrollLines single steps of QScrollArea's 20 px.
	readonly property real scrollBarWidth: 60
	readonly property int grooveEnd: 12
	readonly property int grooveSide: 6
	readonly property real scrollStep: 20
	readonly property real fadeHeight: 24
	// Gives the scroll bar its room when the page does not fit.
	function scrollLayout(contentHeight, viewHeight, width) {
		const needsBar = contentHeight > viewHeight
		return {viewWidth: needsBar ? Math.max(0, width - editor.scrollBarWidth) : width,
			maximum: Math.max(0, Math.round(contentHeight - viewHeight))}
	}

	Item {
		id: fieldsPage
		objectName: "fieldsPage"
		visible: tabBar.currentIndex === 0
		x: editor.page.x
		y: editor.page.y
		width: editor.page.width
		height: editor.page.height
		readonly property var layout: editor.scrollLayout(editor.formRows.height, height, width)
		property real scroll: 0
		function scrollTo(value) {
			fieldsPage.scroll = Math.max(0, Math.min(fieldsPage.layout.maximum, value))
		}
		onLayoutChanged: fieldsPage.scrollTo(fieldsPage.scroll)
		Item {
			id: fieldsView
			width: fieldsPage.layout.viewWidth
			height: fieldsPage.height
			clip: true
			// ScrollEdgeFade with background_only: the dots are painted on the page's background, under its
			// labels and fields.
			EdgeFade {
				width: fieldsView.width
				height: editor.fadeHeight
				atBottom: false
				shown: fieldsPage.scroll > 0
				color: Theme.background
			}
			EdgeFade {
				objectName: "bottomFade"
				y: fieldsView.height - editor.fadeHeight
				width: fieldsView.width
				height: editor.fadeHeight
				atBottom: true
				shown: fieldsPage.scroll < fieldsPage.layout.maximum
				color: Theme.background
			}
			Item {
				y: -fieldsPage.scroll
				width: fieldsView.width
				height: editor.formRows.height
				Repeater {
					model: metadata.fieldRows
					delegate: Item {
						id: row
						required property var modelData
						required property int index
						readonly property real rowTop: editor.formRows.tops[row.index]
						readonly property real fieldLeft: editor.narrow ? editor.formMarginX
							: editor.formMarginX + editor.labelColumnWidth + editor.formSpacing
						readonly property real fieldTop: editor.narrow
							? row.rowTop + editor.labelMetrics.height + editor.formSpacing : row.rowTop
						readonly property real fieldWidth: Math.max(0, fieldsView.width - editor.formMarginX - row.fieldLeft)
						// A QLabel fills its rect with the background (QWidget { background }), over the fade's dots.
						Rectangle {
							visible: !editor.narrow
							x: editor.formMarginX
							y: row.rowTop
							width: controls.labelWidth(row.modelData.label, Theme.fontFamily, Theme.mainFontSize, Theme.interfaceBold)
							height: editor.formLabelBoxHeight
							color: Theme.background
						}
						Text {
							objectName: "label-" + row.modelData.id
							x: editor.formMarginX
							y: editor.narrow ? row.rowTop
								: row.rowTop + (editor.formLabelBoxHeight - editor.labelMetrics.height) / 2
							text: row.modelData.label
							color: Theme.text
							font.family: Theme.fontFamily
							font.pixelSize: Theme.mainFontSize
							font.bold: Theme.interfaceBold
						}
						ThemedField {
							visible: !row.modelData.multiline
							objectName: "field-" + row.modelData.id
							x: row.fieldLeft
							y: row.fieldTop
							width: row.fieldWidth
							height: editor.lineEditHeight
							text: row.modelData.value
							placeholderText: row.modelData.mixed ? "Mixed values — unchanged" : ""
							readOnly: metadata.readOnly
							enabled: editor.tabsEnabled
							onTextEdited: metadata.setField(row.modelData.id, text)
						}
						ThemedTextArea {
							visible: row.modelData.multiline
							objectName: "field-" + row.modelData.id
							x: row.fieldLeft
							y: row.fieldTop
							width: row.fieldWidth
							height: editor.editorHeight(row.modelData.id)
							windowX: editor.page.x + x
							text: row.modelData.multiline ? row.modelData.value : ""
							placeholderText: row.modelData.mixed ? "Mixed values — unchanged" : ""
							readOnly: metadata.readOnly
							enabled: editor.tabsEnabled
							onTextEdited: metadata.setField(row.modelData.id, text)
						}
					}
				}
			}
			WheelSteps {
				value: fieldsPage.scroll
				maximum: fieldsPage.layout.maximum
				singleStep: editor.scrollStep
				pageStep: fieldsPage.height
				onScrollRequested: (value) => fieldsPage.scrollTo(value)
			}
		}
		TrackScrollBar {
			objectName: "fieldsScrollBar"
			visible: fieldsPage.layout.maximum > 0
			x: fieldsView.width
			width: editor.scrollBarWidth
			height: fieldsPage.height
			windowX: editor.page.x + x
			value: Math.round(fieldsPage.scroll)
			maximum: fieldsPage.layout.maximum
			pageStep: Math.round(fieldsPage.height)
			grooveTop: editor.grooveEnd
			grooveBottom: editor.grooveEnd
			grooveSide: editor.grooveSide
			surface: Theme.background
			accent: Theme.accent
			railAccent: Theme.backgroundAccent
			onMoved: (value) => fieldsPage.scrollTo(value)
		}
	}

	// ---- Artwork: the embedded cover (at most 360 px, 48 px narrower than the window), a note and two buttons ----
	readonly property real artworkPreviewMinHeight: editor.narrow ? 120 : 250
	readonly property real artworkMaxSize: 360
	readonly property real artworkWindowRoom: 48
	Item {
		id: artworkPage
		objectName: "artworkPage"
		visible: tabBar.currentIndex === 1
		x: editor.page.x + editor.pageMargin
		y: editor.page.y + editor.pageMargin
		width: Math.max(0, editor.page.width - 2 * editor.pageMargin)
		height: Math.max(0, editor.page.height - 2 * editor.pageMargin)
		readonly property real noteHeight: editor.labelHeight(metadata.artworkNote, Theme.mainFontSize, width)
		readonly property real buttonsTop: height - editor.buttonHeight
		readonly property real noteTop: buttonsTop - editor.spacing - noteHeight
		readonly property real previewHeight: Math.max(editor.artworkPreviewMinHeight, noteTop - editor.spacing)
		Item {
			objectName: "artworkPreview"
			width: artworkPage.width
			height: artworkPage.previewHeight
			readonly property real size: Math.max(1, Math.min(editor.artworkMaxSize, editor.width - editor.artworkWindowRoom))
			Image {
				anchors.centerIn: parent
				visible: metadata.artworkSource !== ""
				width: parent.size
				height: parent.size
				fillMode: Image.PreserveAspectFit
				smooth: true
				mipmap: true
				source: metadata.artworkSource
			}
			Text {
				anchors.fill: parent
				visible: metadata.artworkSource === ""
				horizontalAlignment: Text.AlignHCenter
				verticalAlignment: Text.AlignVCenter
				text: "No embedded artwork"
				color: Theme.text
				font.family: Theme.fontFamily
				font.pixelSize: Theme.mainFontSize
				font.bold: Theme.interfaceBold
			}
		}
		Text {
			objectName: "artworkNote"
			y: artworkPage.noteTop
			width: artworkPage.width
			height: artworkPage.noteHeight
			verticalAlignment: Text.AlignVCenter
			wrapMode: Text.WordWrap
			text: metadata.artworkNote
			color: Theme.text
			font.family: Theme.fontFamily
			font.pixelSize: Theme.mainFontSize
			font.bold: Theme.interfaceBold
		}
		RaisedButton {
			id: replaceButton
			objectName: "replaceArtwork"
			readonly property int fittedSize: controls.fittedButtonTextSize(text, Theme.fontFamily,
				Theme.buttonFontSize, shapes.faceRect, false, Theme.interfaceBold)
			x: editor.cellLeft(0, 2, artworkPage.width)
			y: artworkPage.buttonsTop
			width: editor.cellWidth(0, 2, artworkPage.width)
			height: editor.buttonHeight
			text: editor.narrow ? "Replace" : "Replace artwork"
			textSize: editor.buttonTextSize
			enabled: editor.tabsEnabled && !metadata.readOnly
			windowX: artworkPage.x + x
			viewWidth: editor.width
			onClicked: editor.chooseArtwork()
		}
		RaisedButton {
			id: removeArtworkButton
			objectName: "removeArtwork"
			readonly property int fittedSize: controls.fittedButtonTextSize(text, Theme.fontFamily,
				Theme.buttonFontSize, shapes.faceRect, false, Theme.interfaceBold)
			x: editor.cellLeft(1, 2, artworkPage.width)
			y: artworkPage.buttonsTop
			width: editor.cellWidth(1, 2, artworkPage.width)
			height: editor.buttonHeight
			text: editor.narrow ? "Remove" : "Remove all artwork"
			textSize: editor.buttonTextSize
			enabled: editor.tabsEnabled && !metadata.readOnly
			windowX: artworkPage.x + x
			viewWidth: editor.width
			onClicked: metadata.removeArtwork()
		}
	}

	// ---- All tags: a hint, the tag table and the tag buttons ----
	Item {
		id: tagsPage
		objectName: "tagsPage"
		visible: tabBar.currentIndex === 2
		x: editor.page.x + editor.pageMargin
		y: editor.page.y + editor.pageMargin
		width: Math.max(0, editor.page.width - 2 * editor.pageMargin)
		height: Math.max(0, editor.page.height - 2 * editor.pageMargin)
		readonly property string hintText: "All stored tags, including custom fields. Double-click a tag to edit its value. Edits apply to every selected track. Edited Fields take precedence over matching tags here."
		readonly property real hintHeight: editor.compact ? 0 : editor.labelHeight(hintText, Theme.mainFontSize, width)
		readonly property real tableTop: editor.compact ? 0 : hintHeight + editor.spacing
		readonly property real buttonsTop: height - editor.buttonHeight
		Text {
			objectName: "tagsHint"
			visible: !editor.compact
			width: tagsPage.width
			height: tagsPage.hintHeight
			verticalAlignment: Text.AlignVCenter
			wrapMode: Text.WordWrap
			text: tagsPage.hintText
			color: Theme.text
			font.family: Theme.fontFamily
			font.pixelSize: Theme.mainFontSize
			font.bold: Theme.interfaceBold
		}
		TagTable {
			id: tagTable
			objectName: "tagTable"
			y: tagsPage.tableTop
			width: tagsPage.width
			height: Math.max(0, tagsPage.buttonsTop - editor.spacing - tagsPage.tableTop)
			windowX: tagsPage.x
			rows: metadata.tagRows
			enabled: editor.tabsEnabled
			onActivated: (key) => editor.editTag(key)
		}
		RaisedButton {
			id: addTagButton
			objectName: "addTag"
			readonly property int fittedSize: controls.fittedButtonTextSize(text, Theme.fontFamily,
				Theme.buttonFontSize, shapes.faceRect, false, Theme.interfaceBold)
			x: editor.cellLeft(0, 3, tagsPage.width)
			y: tagsPage.buttonsTop
			width: editor.cellWidth(0, 3, tagsPage.width)
			height: editor.buttonHeight
			text: editor.narrow ? "Add" : "Add tag"
			textSize: editor.buttonTextSize
			enabled: editor.tabsEnabled && !metadata.readOnly
			windowX: tagsPage.x + x
			viewWidth: editor.width
			onClicked: editor.editTag("")
		}
		RaisedButton {
			id: editTagButton
			objectName: "editTag"
			readonly property int fittedSize: controls.fittedButtonTextSize(text, Theme.fontFamily,
				Theme.buttonFontSize, shapes.faceRect, false, Theme.interfaceBold)
			x: editor.cellLeft(1, 3, tagsPage.width)
			y: tagsPage.buttonsTop
			width: editor.cellWidth(1, 3, tagsPage.width)
			height: editor.buttonHeight
			text: editor.narrow ? "Edit" : "Edit tag"
			textSize: editor.buttonTextSize
			enabled: editor.tabsEnabled && !metadata.readOnly
			windowX: tagsPage.x + x
			viewWidth: editor.width
			onClicked: {
				if (tagTable.currentKey !== "")
					editor.editTag(tagTable.currentKey)
			}
		}
		RaisedButton {
			id: removeTagButton
			objectName: "removeTag"
			readonly property int fittedSize: controls.fittedButtonTextSize(text, Theme.fontFamily,
				Theme.buttonFontSize, shapes.faceRect, false, Theme.interfaceBold)
			x: editor.cellLeft(2, 3, tagsPage.width)
			y: tagsPage.buttonsTop
			width: editor.cellWidth(2, 3, tagsPage.width)
			height: editor.buttonHeight
			text: editor.narrow ? "Remove" : "Remove tag"
			textSize: editor.buttonTextSize
			enabled: editor.tabsEnabled && !metadata.readOnly
			windowX: tagsPage.x + x
			viewWidth: editor.width
			onClicked: {
				if (tagTable.currentKey !== "")
					metadata.removeTag(tagTable.currentKey)
			}
		}
	}
	// For Drive.qml.
	property alias tabs: tabBar
	property alias tagTableItem: tagTable

	// edit_tag: the tag dialog for a tag (empty: a new one); tags TagLib cannot read can only be removed.
	property TagValueDialog tagDialog: null
	function editTag(key) {
		if (editor.tagDialog !== null || metadata.readOnly || !editor.tabsEnabled)
			return
		const row = metadata.tagRows.find((item) => item.key === key)
		if (key !== "" && row !== undefined && !row.editable)
			return
		editor.tagDialog = tagDialogComponent.createObject(null, {
			appFrame: editor.appFrame,
			transientParent: editor,
			key: key,
			valueText: metadata.tagValueText(key),
			mixed: key !== "" && metadata.tagIsMixed(key),
			session: metadata
		})
		editor.tagDialog.show()
	}
	Component {
		id: tagDialogComponent
		TagValueDialog {
			onUsed: (oldKey, newKey, text) => metadata.applyTag(oldKey, newKey, text)
			onAccepted: editor.forgetTagDialog()
			onRejected: editor.forgetTagDialog()
		}
	}
	function forgetTagDialog() {
		editor.tagDialog.destroy()
		editor.tagDialog = null
	}

	// choose_artwork: an image file from the picker, starting in the album's folder.
	property FolderPicker imagePicker: null
	function chooseArtwork() {
		if (editor.imagePicker !== null)
			return
		editor.imagePicker = imagePickerComponent.createObject(null, {
			appFrame: editor.appFrame,
			transientParent: editor,
			startFolder: folderListing.imagePickerStart(editor.album.key)
		})
		editor.imagePicker.show()
	}
	Component {
		id: imagePickerComponent
		FolderPicker {
			title: "Choose cover image"
			fileSuffixes: [".jpg", ".jpeg", ".png"]
			onFileChosen: (path) => metadata.chooseArtwork(path)
			onAccepted: editor.forgetImagePicker()
			onRejected: editor.forgetImagePicker()
		}
	}
	function forgetImagePicker() {
		editor.imagePicker.destroy()
		editor.imagePicker = null
	}
}
