import QtQuick

// theme_settings.ThemeSettingsDialog, as far as it is ported: the Settings window with its tab column on the frame's
// left band, the General page in the frame's opening and Cancel and OK below it. The page holds the Music library
// section's Root folder row: Choose opens the folder picker, the choice shows at once (queue_preview), OK keeps it
// and Cancel goes back to the library it opened with (done). The other tabs, sections and rows are not ported yet,
// so they are not shown; nor are the compact and narrow layouts (the window is kept wide enough for the wide one).
FramedWindow {
	id: settings
	// The music library as the window opens: what Cancel goes back to.
	property string originalRoot: ""
	property string originalFolder: ""
	// The root being shown (theme_settings' library_folder).
	property string libraryFolder: ""
	// ButtonTextSizing: the size the app's text buttons share, and the largest at which this window's fit.
	property int buttonTextSize: Theme.buttonFontSize
	readonly property int fittedTextSize: Math.min(generalTab.fittedSize, chooseButton.fittedSize,
		cancelButton.fittedSize, okButton.fittedSize)
	// queue_preview and done: the library to show now, while the window is open and after it closes.
	signal libraryPreviewed(string root, string folder)

	title: "Settings"
	darkBase: true
	// The dump's size (theme_settings at 1040 x 680).
	width: 1040
	height: 680
	minimumWidth: settings.compactBelowWidth
	footerTop: settings.actionsTop - settings.actionFrameGap
	leftColumnRight: settings.tabColumnRight
	rightColumnLeft: settings.width - settings.stripWidth

	function open(root, folder) {
		settings.originalRoot = root
		settings.originalFolder = folder
		settings.libraryFolder = root
		settings.show()
		settings.raise()
		settings.requestActivate()
	}
	onRejected: {
		if (settings.libraryFolder !== settings.originalRoot)
			settings.libraryPreviewed(settings.originalRoot, settings.originalFolder)
	}
	// keyPressEvent: Escape closes the window keeping the changes; Android's Back drops them.
	Shortcut {
		sequences: [StandardKey.Cancel]
		enabled: Qt.platform.os !== "android"
		onActivated: settings.accept()
	}
	Shortcut {
		sequence: "Back"
		onActivated: settings.reject()
	}

	// window_frame.FRAME_BAND; TAB_COLUMN_PADDING and ACTION_FRAME_GAP (both FRAME_BAND); the page strip's width
	// (ScrollStrip: the scroll bar's 60); the form's margins (16), SETTING_INDENT, its horizontal spacing (16) and
	// CONTROL_MAX_WIDTH; the button spacing in the action row (6).
	readonly property real tabColumnPadding: settings.frameBand
	readonly property real actionFrameGap: settings.frameBand
	readonly property real stripWidth: 60
	readonly property real formMargin: 16
	readonly property real settingIndent: 16
	readonly property real fieldGap: 16
	readonly property real controlMaxWidth: 300
	readonly property real actionSpacing: 6
	// themes.ThemedButton.sizeHint: the text's advance at the default button font size (button_font_metrics) and 40
	// (at button_scale 1), two headrooms across; 44, a headroom and two shadows down.
	readonly property real buttonTextRoom: 40
	readonly property real controlHeadroom: 12
	readonly property real buttonShadow: 9
	readonly property real buttonFaceHeight: 44
	readonly property real buttonHeight: settings.buttonFaceHeight + settings.controlHeadroom + 2 * settings.buttonShadow
	function buttonWidth(text) {
		return controls.textAdvance(text, Theme.fontFamily, Theme.buttonFontSize) + settings.buttonTextRoom
			+ 2 * settings.controlHeadroom
	}
	// The tab column is as wide as its widest button: in the Python app that is Restore defaults, which is not
	// ported yet, so the column keeps the width that button gives it.
	readonly property real tabButtonWidth: Math.min(settings.controlMaxWidth, settings.buttonWidth("Restore defaults"))
	readonly property real tabColumnRight: settings.contentLeft + settings.tabButtonWidth + 2 * settings.tabColumnPadding
	// label_column_width: the widest label of every settings page with LABEL_COLUMN_GAP, at most
	// SETTING_LABEL_WIDTH. Those labels are not ported yet, so this is the width they give it, measured from the
	// Python app (reference-app/dialog-probe/dump.jsonl: 233).
	readonly property real labelColumnWidth: 233
	// update_compact: a page narrower than COMPACT_PAGE_MIN_WIDTH shows the tabs and the page one at a time, which is
	// not ported; the window stays wider than that.
	readonly property real compactPageMinWidth: 420
	readonly property real compactBelowWidth: settings.tabColumnRight + settings.compactPageMinWidth + settings.stripWidth

	// The action row: the frame's footer, a frame band above the window's bottom; its buttons as wide as the widest
	// one's size hint, at the row's right end.
	readonly property real actionsTop: settings.height - settings.actionFrameGap - settings.buttonHeight
	readonly property real actionWidth: Math.max(settings.buttonWidth("Cancel"), settings.buttonWidth("OK"))

	// The page: the frame's opening, from the tab column to the page strip, below the title bar to the footer.
	readonly property rect page: Qt.rect(settings.tabColumnRight, settings.titleBarHeight,
		settings.width - settings.stripWidth - settings.tabColumnRight,
		settings.actionsTop - settings.actionFrameGap - settings.titleBarHeight)

	RaisedButton {
		id: generalTab
		objectName: "tab-General"
		readonly property int fittedSize: controls.fittedButtonTextSize(text, Theme.fontFamily, Theme.buttonFontSize,
			shapes.faceRect, false)
		x: settings.contentLeft + settings.tabColumnPadding
		y: settings.titleBarHeight
		width: settings.tabButtonWidth
		height: settings.buttonHeight
		text: "General"
		textSize: settings.buttonTextSize
		// mark_current_tab: the open tab stands out.
		highlighted: true
		windowX: x
		viewWidth: settings.width
	}

	// SettingsPage: the page on the panel base, its form inside the form margins.
	Rectangle {
		objectName: "page"
		x: settings.page.x
		y: settings.page.y
		width: settings.page.width
		height: settings.page.height
		color: Theme.panel
		clip: true

		readonly property real formLeft: settings.formMargin
		readonly property real formWidth: width - 2 * settings.formMargin
		readonly property real rowLeft: formLeft + settings.settingIndent
		// QLabel.sizeHint: the text's bounding rect (one line of the heading font).
		readonly property real sectionHeight: controls.wrappedTextHeight("Music library", Theme.fontFamily,
			Theme.headingFontSize, formWidth)
		readonly property real rootRowTop: settings.formMargin + sectionHeight
		readonly property string currentlyText: "Currently: " + folderListing.shownPath(settings.libraryFolder)
		readonly property real currentlyWidth: formLeft + formWidth - rowLeft

		// SettingsSectionLabel: the section's heading.
		Text {
			objectName: "section"
			x: parent.formLeft
			y: settings.formMargin
			width: parent.formWidth
			height: parent.sectionHeight
			verticalAlignment: Text.AlignVCenter
			text: "Music library"
			color: Theme.text
			font.family: Theme.fontFamily
			font.pixelSize: Theme.headingFontSize
			font.bold: true
		}
		// The Root folder row: its label in the label column, centred on the row, and Choose beside it. QPainter's
		// drawText centres a line of the font's height (QFontMetrics, a pixel less than Text's own line) on the row.
		Text {
			objectName: "rootLabel"
			x: parent.rowLeft
			y: parent.rootRowTop
				+ (settings.buttonHeight - controls.fontMetrics(Theme.fontFamily, Theme.mainFontSize).height) / 2
			width: settings.labelColumnWidth
			wrapMode: Text.WordWrap
			text: "Root folder"
			color: Theme.text
			font.family: Theme.fontFamily
			font.pixelSize: Theme.mainFontSize
			font.bold: true
		}
		RaisedButton {
			id: chooseButton
			objectName: "choose"
			readonly property int fittedSize: controls.fittedButtonTextSize(text, Theme.fontFamily,
				Theme.buttonFontSize, shapes.faceRect, false)
			x: parent.rowLeft + settings.labelColumnWidth + settings.fieldGap
			y: parent.rootRowTop
			width: settings.controlMaxWidth
			height: settings.buttonHeight
			text: "Choose"
			textSize: settings.buttonTextSize
			windowX: settings.page.x + x
			viewWidth: settings.width
			onClicked: settings.chooseLibrary()
		}
		// The library label: the root folder, word-wrapped across the form.
		Text {
			objectName: "currently"
			x: parent.rowLeft
			y: parent.rootRowTop + settings.buttonHeight
			width: parent.currentlyWidth
			height: controls.wrappedTextHeight(text, Theme.fontFamily, Theme.mainFontSize, width)
			verticalAlignment: Text.AlignVCenter
			wrapMode: Text.WordWrap
			text: parent.currentlyText
			color: Theme.text
			font.family: Theme.fontFamily
			font.pixelSize: Theme.mainFontSize
			font.bold: true
		}
	}

	RaisedButton {
		id: cancelButton
		objectName: "cancel"
		readonly property int fittedSize: controls.fittedButtonTextSize(text, Theme.fontFamily, Theme.buttonFontSize,
			shapes.faceRect, false)
		x: okButton.x - settings.actionSpacing - width
		y: settings.actionsTop
		width: settings.actionWidth
		height: settings.buttonHeight
		text: "Cancel"
		textSize: settings.buttonTextSize
		windowX: x
		viewWidth: settings.width
		onClicked: settings.reject()
	}
	RaisedButton {
		id: okButton
		objectName: "ok"
		readonly property int fittedSize: controls.fittedButtonTextSize(text, Theme.fontFamily, Theme.buttonFontSize,
			shapes.faceRect, false)
		x: settings.width - settings.contentRight - width
		y: settings.actionsTop
		width: settings.actionWidth
		height: settings.buttonHeight
		text: "OK"
		textSize: settings.buttonTextSize
		highlighted: true
		windowX: x
		viewWidth: settings.width
		onClicked: settings.accept()
	}

	// choose_library: the folder picker, from the shown library (or the music folder).
	property FolderPicker picker: null
	function chooseLibrary() {
		if (settings.picker !== null)
			return
		settings.picker = pickerComponent.createObject(null, {
			appFrame: settings.appFrame,
			transientParent: settings,
			startFolder: folderListing.pickerStart(settings.libraryFolder)
		})
		settings.picker.show()
	}
	Component {
		id: pickerComponent
		FolderPicker {
			onChosen: (folder) => {
				settings.libraryFolder = folder
				settings.libraryPreviewed(folder, folder)
			}
			onAccepted: settings.forgetPicker()
			onRejected: settings.forgetPicker()
		}
	}
	function forgetPicker() {
		settings.picker.destroy()
		settings.picker = null
	}
}
