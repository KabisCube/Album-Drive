import QtQuick
import QtQuick.Effects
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
	// The settings window's frame (the user's design): the page in the frame's opening on the darker panel base, the
	// heading on the frame above it, the tab column merged into its left band, the Fields page's scroll bar on its
	// right band and the status lines and buttons in its footer.
	darkBase: true
	openingTop: editor.tabsTop
	footerTop: editor.pageBottom
	leftColumnRight: !editor.tabsCompact ? editor.tabColumnRight
		: editor.listAlone ? editor.width - editor.stripWidth : NaN
	rightColumnLeft: editor.width - editor.stripWidth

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
	// Escape and Back: from an open page of the compact layout to the tab list, otherwise closing.
	Shortcut {
		sequences: [StandardKey.Cancel, "Back"]
		onActivated: editor.listReachable ? editor.showList() : editor.close()
	}

	// responsive.NARROW_WIDTH and SHORT_HEIGHT.
	readonly property real narrowWidth: 640
	readonly property real shortHeight: 480
	readonly property bool narrow: editor.width < editor.narrowWidth
	readonly property bool compact: editor.narrow || editor.height < editor.shortHeight

	// The dialog's layout margin above the heading and its spacing (measured from the Python app,
	// reference-app/editor-probe); the settings window's TAB_COLUMN_PADDING and ACTION_FRAME_GAP (both FRAME_BAND),
	// its strips' width (60), its form margin (16, here round the Artwork and All tags pages) and the gap above its
	// compact action row (6).
	readonly property real layoutMargin: 11
	readonly property real spacing: 6
	readonly property real tabColumnPadding: editor.frameBand
	readonly property real actionFrameGap: editor.frameBand
	// The right band widens to hold the page's scroll bar (ScrollStrip); Android has no scroll bars, so its band
	// stays a frame band and the page reaches it (the user's choice).
	readonly property real stripWidth: !Theme.scrollBars ? editor.frameBand : 60
	readonly property real pageMargin: 16
	readonly property real compactActionGap: 6
	// A ThemedButton's height (sizeHint: a 44 px face at the button scale, a headroom and two shadows).
	readonly property real buttonHeight: Theme.scaledButton(Theme.buttonFaceBase) + Theme.controlHeadroom + 2 * Theme.buttonShadow
	// ButtonTextSizing: every text button in the window shares the smallest size at which all of theirs fit.
	readonly property int buttonTextSize: Math.min(tabBar.fittedSize, cancelButton.fittedSize, saveButton.fittedSize,
		replaceButton.fittedSize, removeArtworkButton.fittedSize, addTagButton.fittedSize, editTagButton.fittedSize,
		removeTagButton.fittedSize)

	// The text on the frame (the heading, the hint and the footer's lines) lines up with the tab buttons' faces.
	// The text above the tabs lines up with the tab buttons as they are when the tabs fit (no strip beside them).
	readonly property real left: editor.contentLeft + editor.tabColumnPadding + Theme.controlHeadroom
	readonly property real tabLeft: editor.contentLeft + editor.tabStripRoom + editor.tabColumnPadding
	readonly property real innerWidth: Math.max(0, editor.width - editor.contentRight - editor.tabColumnPadding
		- Theme.controlHeadroom - editor.left)
	readonly property real top: editor.contentTop + editor.layoutMargin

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

	// The footer, from the bottom: the buttons a frame band above the window's bottom, the write hint, the error
	// details and the status line; the page ends a frame band above it (compact, the layout spacing).
	readonly property real actionsTop: editor.height - editor.actionFrameGap - editor.buttonHeight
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
	readonly property real pageBottom: editor.statusTop - (editor.tabsCompact ? editor.compactActionGap
		: editor.actionFrameGap)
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
	// The settings window's action row: Cancel and Save as wide as the wider one's size hint at the row's right end,
	// Back at its left while a compact page shows, after OverflowControls' count label room (16); never narrower
	// than their text.
	readonly property real countLabelRoom: 16
	readonly property real actionWidth: Math.max(editor.buttonWidth("Cancel"), editor.buttonWidth("Save"))
	PagedRow {
		id: actionRow
		x: editor.contentLeft + editor.countLabelRoom
		y: editor.actionsTop
		width: Math.max(0, editor.width - editor.contentRight - x)
		height: editor.buttonHeight
		spacing: editor.spacing
		packed: true
		firstAtLeft: editor.backShown
		windowX: x
		viewWidth: editor.width
		RaisedButton {
			id: backButton
			objectName: "back"
			readonly property real hintWidth: editor.buttonWidth(text)
			visible: editor.backShown
			height: editor.buttonHeight
			text: "Back"
			textSize: editor.buttonTextSize
			windowX: actionRow.contentWindowX + x
			viewWidth: editor.width
			onClicked: editor.showList()
		}
		RaisedButton {
			id: cancelButton
			objectName: "cancel"
			readonly property real hintWidth: editor.actionWidth
			readonly property int fittedSize: controls.fittedButtonTextSize(text, Theme.fontFamily, Theme.buttonFontSize,
				shapes.faceRect, false, Theme.interfaceBold)
			height: editor.buttonHeight
			text: "Cancel"
			textSize: editor.buttonTextSize
			enabled: !metadata.saving
			windowX: actionRow.contentWindowX + x
			viewWidth: editor.width
			onClicked: editor.close()
		}
		RaisedButton {
			id: saveButton
			objectName: "save"
			readonly property real hintWidth: editor.actionWidth
			readonly property int fittedSize: controls.fittedButtonTextSize(text, Theme.fontFamily, Theme.buttonFontSize,
				shapes.faceRect, false, Theme.interfaceBold)
			height: editor.buttonHeight
			text: "Save"
			textSize: editor.buttonTextSize
			highlighted: true
			enabled: metadata.canSave
			windowX: actionRow.contentWindowX + x
			viewWidth: editor.width
			onClicked: metadata.save()
		}
	}

	// The tab widget: the frame's opening (the tab column and the page) between the hint and the footer.
	readonly property real tabsTop: editor.top + editor.scopeHeight + editor.spacing
		+ (editor.compact ? 0 : editor.hintHeight + editor.spacing)
	readonly property bool tabsEnabled: metadata.loaded && !metadata.saving
	// The tabs as the settings window has them (the user's design; Python's QTabWidget has a bar above the pages): a
	// column of buttons on the frame's left band, as wide as the widest asks with TAB_COLUMN_PADDING on both sides,
	// the open one highlighted, the page beside it in the frame's opening. When the page would be narrower than the
	// settings' COMPACT_PAGE_MIN_WIDTH (update_compact, with the settings' room for a tab strip and the page strip;
	// always on Android) the tab list is a page of its own on the frame, its buttons as wide as the window and none
	// highlighted (a menu), and a tab opens its page, filling the opening, with Back before Cancel and Save.
	readonly property var tabNames: ["Fields", "Artwork", "All tags"]
	readonly property real buttonTextRoom: 40
	// ThemedButton.sizeHint's width, or the text's least width at the size it is drawn at when that is wider (a
	// small button size or a larger button text scale): no button is narrower than its text (the user's design).
	function buttonWidth(text) {
		return Math.max(Theme.scaledButton(controls.textAdvance(text, Theme.fontFamily, Theme.defaultButtonFontSize, Theme.interfaceBold)
			+ editor.buttonTextRoom) + 2 * Theme.controlHeadroom,
			controls.leastButtonWidth(text, Theme.fontFamily, Theme.buttonFontSize, Theme.interfaceBold))
	}
	readonly property real wideTabWidth: Math.max(...editor.tabNames.map(name => editor.buttonWidth(name)))
	readonly property real compactPageMinWidth: 420
	readonly property real compactBelowWidth: editor.contentLeft + editor.stripWidth + editor.wideTabWidth
		+ 2 * editor.tabColumnPadding + editor.compactPageMinWidth + editor.stripWidth
	// On Android it follows the screen's orientation, as the main window does.
	readonly property bool tabsCompact: Qt.platform.os === "android" ? editor.height > editor.width
		: editor.width < editor.compactBelowWidth
	property bool pageShown: !editor.tabsCompact
	onTabsCompactChanged: editor.pageShown = !editor.tabsCompact
	readonly property bool listAlone: editor.tabsCompact && !editor.pageShown
	readonly property bool listReachable: editor.tabsCompact && editor.pageShown
	// Back (not on Android, which has its own).
	readonly property bool backShown: editor.listReachable && Qt.platform.os !== "android"
	function showList() {
		editor.pageShown = false
	}
	function openTab(index) {
		tabBar.currentIndex = index
		editor.pageShown = true
	}
	// The column ends where the page does, above the footer's lines. As the settings' tab list: while the tabs
	// overflow it, a scroll strip (60 wide) on its left holds its bar (on its own, compact, the page strip scrolls it
	// and it ends at that strip's face_left, measured 11 px into the strip), the wheel snaps from tab to tab and
	// halftone fades show at the ends it can scroll towards.
	readonly property real tabsHeight: Math.max(0, editor.pageBottom - editor.tabsTop)
	readonly property real tabListHeight: editor.tabNames.length * editor.buttonHeight
	readonly property real tabScrollMaximum: Math.max(0, editor.tabListHeight - editor.tabsHeight)
	readonly property bool tabsOverflow: editor.tabScrollMaximum > 0
	readonly property real tabStripRoom: editor.tabsOverflow && !editor.tabsCompact ? editor.stripWidth : 0
	readonly property real stripFaceLeft: 11
	readonly property real tabColumnRight: !editor.tabsCompact
		? editor.contentLeft + editor.tabStripRoom + editor.wideTabWidth + 2 * editor.tabColumnPadding
		: editor.width - (editor.tabsOverflow ? editor.stripWidth - editor.stripFaceLeft : editor.contentRight)
	readonly property real tabButtonWidth: editor.tabsCompact
		? Math.max(0, editor.tabColumnRight - editor.tabLeft - editor.tabColumnPadding) : editor.wideTabWidth
	property real tabScroll: 0
	function scrollTabsTo(value) {
		editor.tabScroll = Math.max(0, Math.min(editor.tabScrollMaximum, value))
	}
	onTabScrollMaximumChanged: editor.scrollTabsTo(editor.tabScroll)
	// scroll_snap.layout_bands' face: the shadow room a button keeps above and below, less the face's depth.
	readonly property real buttonFaceDepth: 4
	Item {
		id: tabBar
		objectName: "tabBar"
		property int currentIndex: 0
		visible: !editor.tabsCompact || editor.listAlone
		y: editor.tabsTop
		width: editor.tabColumnRight
		height: editor.tabsHeight
		clip: true
		// The fades are painted on the list's background (paint_scroll_background), under the buttons.
		EdgeFade {
			width: tabBar.width
			height: editor.fadeHeight
			atBottom: false
			shown: editor.tabScroll > 0
			color: Theme.background
		}
		EdgeFade {
			y: tabBar.height - editor.fadeHeight
			width: tabBar.width
			height: editor.fadeHeight
			atBottom: true
			shown: editor.tabScroll < editor.tabScrollMaximum
			color: Theme.background
		}
		readonly property int fittedSize: {
			let size = Theme.buttonFontSize
			for (let index = 0; index < tabButtons.count; ++index)
				size = Math.min(size, tabButtons.itemAt(index)?.fittedSize ?? size)
			return size
		}
		Repeater {
			id: tabButtons
			model: editor.tabNames
			delegate: RaisedButton {
				required property string modelData
				required property int index
				objectName: "tab-" + modelData
				readonly property int fittedSize: controls.fittedButtonTextSize(text, Theme.fontFamily,
					Theme.buttonFontSize, shapes.faceRect, false, Theme.interfaceBold)
				x: editor.tabLeft
				y: index * editor.buttonHeight - editor.tabScroll
				width: editor.tabButtonWidth
				height: editor.buttonHeight
				text: modelData
				textSize: editor.buttonTextSize
				enabled: editor.tabsEnabled
				// mark_current_tab: a tab list on its own is a menu, so no tab there stands out as open.
				highlighted: index === tabBar.currentIndex && !editor.tabsCompact
				windowX: x
				viewWidth: editor.width
				onClicked: editor.openTab(index)
			}
		}
		TopSnap {
			id: tabSnap
			value: editor.tabScroll
			maximum: editor.tabScrollMaximum
			bands: {
				const bands = []
				for (let index = 0; index < editor.tabNames.length; ++index) {
					const top = index * editor.buttonHeight
					const bottom = top + editor.buttonHeight
					const faceTop = Math.min(top + Theme.buttonShadow + Theme.controlHeadroom - editor.buttonFaceDepth, bottom)
					bands.push([top, bottom, faceTop, Math.max(faceTop, bottom - Theme.buttonShadow + editor.buttonFaceDepth)])
				}
				return bands
			}
			singleStep: editor.scrollStep
			pageStep: tabBar.height
			held: tabScrollBar.held || tabTouch.busy
			onScrollRequested: (value) => editor.scrollTabsTo(value)
		}
		TouchFlick {
			id: tabTouch
			position: editor.tabScroll
			maximum: editor.tabScrollMaximum
			onMoved: (value) => editor.scrollTabsTo(value)
		}
	}
	// The tab strip's bar, centred in the strip, its knob's face resting the end gap inside the list at both ends.
	TrackScrollBar {
		id: tabScrollBar
		objectName: "tabScrollBar"
		visible: Theme.scrollBars && editor.tabsOverflow && !editor.tabsCompact
		readonly property real endReach: editor.barMetrics.endGap - editor.barMetrics.knobFaceInset
		width: editor.barMetrics.width
		x: editor.contentLeft + controls.pythonRound(editor.stripWidth / 2 - width / 2)
		y: editor.tabsTop + endReach
		height: Math.max(1, editor.tabsHeight - 2 * endReach)
		windowX: x
		value: Math.round(editor.tabScroll)
		maximum: editor.tabScrollMaximum
		pageStep: Math.round(editor.tabsHeight)
		grooveTop: editor.barMetrics.grooveEnd
		grooveBottom: editor.barMetrics.grooveEnd
		grooveSide: editor.barMetrics.grooveSide
		fillsSurface: false
		surface: Theme.background
		accent: Theme.accent
		railAccent: Theme.backgroundAccent
		onMoved: (value) => editor.scrollTabsTo(value)
	}
	// The page: the frame's opening, from the tab column (compact, the frame band) to the page strip.
	readonly property real pageLeft: editor.tabsCompact ? editor.contentLeft : editor.tabColumnRight
	readonly property rect page: Qt.rect(editor.pageLeft, editor.tabsTop,
		Math.max(0, editor.width - editor.stripWidth - editor.pageLeft), editor.tabsHeight)
	readonly property bool pagesShown: editor.pageShown
	Rectangle {
		id: pageBackground
		objectName: "page"
		visible: editor.pagesShown
		x: editor.page.x
		y: editor.page.y
		width: editor.page.width
		height: editor.page.height
		color: Theme.panel
		// Cut to the frame's rounded opening, not to its square bounds, so no corner shows over the rim.
		layer.enabled: editor.cutsToOpening
		layer.effect: MultiEffect {
			maskEnabled: true
			maskSource: pageBackgroundCut
			maskThresholdMin: 0.5
			maskSpreadAtMin: 1
		}
		OpeningCut {
			id: pageBackgroundCut
			opening: editor.openingShape
			offset: Qt.point(pageBackground.x, pageBackground.y)
		}
	}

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
	// The scroll bar as the settings page's (ScrollStrip on the frame's right band); a wheel notch scrolls
	// QApplication.wheelScrollLines single steps of QScrollArea's 20 px.
	readonly property var barMetrics: controls.scrollBarMetrics()
	readonly property real scrollStep: 20
	readonly property real fadeHeight: 24

	Item {
		id: fieldsPage
		objectName: "fieldsPage"
		visible: editor.pagesShown && tabBar.currentIndex === 0
		x: editor.page.x
		y: editor.page.y
		width: editor.page.width
		height: editor.page.height
		readonly property real maximum: Math.max(0, Math.round(editor.formRows.height - height))
		property real scroll: 0
		function scrollTo(value) {
			fieldsPage.scroll = Math.max(0, Math.min(fieldsPage.maximum, value))
		}
		onMaximumChanged: fieldsPage.scrollTo(fieldsPage.scroll)
		Item {
			id: fieldsView
			width: fieldsPage.width
			height: fieldsPage.height
			clip: true
			// ScrollEdgeFade with background_only: the dots are painted on the page's background, under its
			// labels and fields.
			EdgeFade {
				width: fieldsView.width
				height: editor.fadeHeight
				atBottom: false
				shown: fieldsPage.scroll > 0
				color: Theme.panel
			}
			EdgeFade {
				objectName: "bottomFade"
				y: fieldsView.height - editor.fadeHeight
				width: fieldsView.width
				height: editor.fadeHeight
				atBottom: true
				shown: fieldsPage.scroll < fieldsPage.maximum
				color: Theme.panel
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
							color: Theme.panel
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
							// A touch on the text area is its own (it scrolls by itself), not the page's.
							Item {
								anchors.fill: parent
								z: 1
								PointHandler {
									acceptedDevices: PointerDevice.TouchScreen
									onActiveChanged: fieldsTouch.blocked = active
								}
							}
						}
					}
				}
			}
			WheelSteps {
				value: fieldsPage.scroll
				maximum: fieldsPage.maximum
				singleStep: editor.scrollStep
				pageStep: fieldsPage.height
				onScrollRequested: (value) => fieldsPage.scrollTo(value)
			}
			TouchFlick {
				id: fieldsTouch
				position: fieldsPage.scroll
				maximum: fieldsPage.maximum
				onMoved: (value) => fieldsPage.scrollTo(value)
			}
		}
	}
	// The settings page's ScrollStrip: the bar on the right band, centred between the page and the window's edge, its
	// knob's face resting the end gap inside the page at both ends; hidden when the page fits. With the tab list on its
	// own it scrolls the list, as the settings' page strip does.
	TrackScrollBar {
		objectName: "fieldsScrollBar"
		// Android has no scroll bars (the page strip is the app frame's, ScrollBarAlwaysOff); a finger scrolls.
		visible: Theme.scrollBars
			&& (editor.listAlone ? editor.tabsOverflow : fieldsPage.visible && fieldsPage.maximum > 0)
		readonly property real endReach: editor.barMetrics.endGap - editor.barMetrics.knobFaceInset
		width: editor.barMetrics.width
		x: editor.width - controls.pythonRound(editor.stripWidth / 2 + width / 2)
		y: editor.page.y + endReach
		height: Math.max(1, editor.page.height - 2 * endReach)
		windowX: x
		value: Math.round(editor.listAlone ? editor.tabScroll : fieldsPage.scroll)
		maximum: editor.listAlone ? editor.tabScrollMaximum : fieldsPage.maximum
		pageStep: Math.round(editor.listAlone ? editor.tabsHeight : fieldsPage.height)
		grooveTop: editor.barMetrics.grooveEnd
		grooveBottom: editor.barMetrics.grooveEnd
		grooveSide: editor.barMetrics.grooveSide
		fillsSurface: false
		surface: Theme.background
		accent: Theme.accent
		railAccent: Theme.backgroundAccent
		onMoved: (value) => editor.listAlone ? editor.scrollTabsTo(value) : fieldsPage.scrollTo(value)
	}

	// ---- Artwork: the embedded cover (at most 360 px, 48 px narrower than the window), a note and two buttons ----
	readonly property real artworkPreviewMinHeight: editor.narrow ? 120 : 250
	readonly property real artworkMaxSize: 360
	readonly property real artworkWindowRoom: 48
	Item {
		id: artworkPage
		objectName: "artworkPage"
		visible: editor.pagesShown && tabBar.currentIndex === 1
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
		PagedRow {
			id: artworkButtons
			x: 0
			y: artworkPage.buttonsTop
			width: artworkPage.width
			height: editor.buttonHeight
			spacing: editor.spacing
			windowX: artworkPage.x + x
			viewWidth: editor.width
			RaisedButton {
				id: replaceButton
				objectName: "replaceArtwork"
				readonly property int fittedSize: controls.fittedButtonTextSize(text, Theme.fontFamily,
					Theme.buttonFontSize, shapes.faceRect, false, Theme.interfaceBold)
				height: editor.buttonHeight
				text: editor.narrow ? "Replace" : "Replace artwork"
				textSize: editor.buttonTextSize
				enabled: editor.tabsEnabled && !metadata.readOnly
				windowX: artworkButtons.contentWindowX + x
				viewWidth: editor.width
				onClicked: editor.chooseArtwork()
			}
			RaisedButton {
				id: removeArtworkButton
				objectName: "removeArtwork"
				readonly property int fittedSize: controls.fittedButtonTextSize(text, Theme.fontFamily,
					Theme.buttonFontSize, shapes.faceRect, false, Theme.interfaceBold)
				height: editor.buttonHeight
				text: editor.narrow ? "Remove" : "Remove all artwork"
				textSize: editor.buttonTextSize
				enabled: editor.tabsEnabled && !metadata.readOnly
				windowX: artworkButtons.contentWindowX + x
				viewWidth: editor.width
				onClicked: metadata.removeArtwork()
			}
		}
	}

	// ---- All tags: a hint, the tag table and the tag buttons ----
	Item {
		id: tagsPage
		objectName: "tagsPage"
		visible: editor.pagesShown && tabBar.currentIndex === 2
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
		PagedRow {
			id: tagButtons
			x: 0
			y: tagsPage.buttonsTop
			width: tagsPage.width
			height: editor.buttonHeight
			spacing: editor.spacing
			windowX: tagsPage.x + x
			viewWidth: editor.width
			RaisedButton {
				id: addTagButton
				objectName: "addTag"
				readonly property int fittedSize: controls.fittedButtonTextSize(text, Theme.fontFamily,
					Theme.buttonFontSize, shapes.faceRect, false, Theme.interfaceBold)
				height: editor.buttonHeight
				text: editor.narrow ? "Add" : "Add tag"
				textSize: editor.buttonTextSize
				enabled: editor.tabsEnabled && !metadata.readOnly
				windowX: tagButtons.contentWindowX + x
				viewWidth: editor.width
				onClicked: editor.editTag("")
			}
			RaisedButton {
				id: editTagButton
				objectName: "editTag"
				readonly property int fittedSize: controls.fittedButtonTextSize(text, Theme.fontFamily,
					Theme.buttonFontSize, shapes.faceRect, false, Theme.interfaceBold)
				height: editor.buttonHeight
				text: editor.narrow ? "Edit" : "Edit tag"
				textSize: editor.buttonTextSize
				enabled: editor.tabsEnabled && !metadata.readOnly
				windowX: tagButtons.contentWindowX + x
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
				height: editor.buttonHeight
				text: editor.narrow ? "Remove" : "Remove tag"
				textSize: editor.buttonTextSize
				enabled: editor.tabsEnabled && !metadata.readOnly
				windowX: tagButtons.contentWindowX + x
				viewWidth: editor.width
				onClicked: {
					if (tagTable.currentKey !== "")
						metadata.removeTag(tagTable.currentKey)
				}
			}
		}
	}
	// Each text button's own fitted size, for the drive's checks of the shared size.
	readonly property var fittedSizes: ({tabs: tabBar.fittedSize, cancel: cancelButton.fittedSize, save: saveButton.fittedSize,
		replace: replaceButton.fittedSize, removeArtwork: removeArtworkButton.fittedSize, addTag: addTagButton.fittedSize,
		editTag: editTagButton.fittedSize, removeTag: removeTagButton.fittedSize})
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
