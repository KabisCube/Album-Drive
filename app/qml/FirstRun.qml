import QtQuick
import "SettingsCatalog.js" as Catalog

// first_run.FirstRunDialog: the first time setup, three steps in a scroll area above Back and Next. The music library
// (the root to browse), the colours (a dynamic theme of a brightness, or a fixed theme), and the buttons' thickness,
// roundness and sound. Each choice shows at once in the app (preview_choice, preview_buttons); Start listening keeps
// them (accept), and closing the window puts back what was there before (reject).
FramedWindow {
	id: setup
	title: "First time setup — Album Drive"

	// The colour choice checked as the window opens (Settings preselects the current theme's), and whether that choice
	// stands for the colours there now (keep_current_colors), so keeping it changes nothing.
	property string startChoice: "any"
	property bool keepsCurrentColors: false

	// ScreenFit(self, 900, 680).
	fitWidth: 900
	fitHeight: 680

	// update_layout: below NARROW_WIDTH the buttons' texts are short, the colour columns stack and the form's labels
	// go above their sliders.
	readonly property bool narrow: setup.width < setup.narrowWidth

	// The layouts: the dialog's margins (12) and the actions' spacing (6, as every box layout's here), the body's
	// spacing (10), the colour columns' (14), a card's margins (10), the gap between a card's check box and its caption
	// (CARD_TEXT_GAP) and the caption's indent (CONTROL_HEADROOM).
	readonly property real layoutMargin: 12
	readonly property real spacing: 6
	readonly property real bodySpacing: 10
	readonly property real columnSpacing: 14
	readonly property real cardMargin: 10
	readonly property real cardTextGap: 4
	readonly property real captionIndent: Theme.controlHeadroom
	// The cards' example pictures, and the scroll bar as SCROLLBAR_STYLE sets it (60 wide, its groove 12 from its ends
	// and 6 from its sides; a wheel notch scrolls QApplication.wheelScrollLines single steps of QScrollArea's 20 px).
	readonly property real exampleSide: setup.narrow ? 72 : 104
	readonly property real scrollBarWidth: 60
	readonly property int grooveEnd: 12
	readonly property int grooveSide: 6
	readonly property real scrollStep: 20

	// The steps, in their order (the colours page is inserted second).
	readonly property int libraryStep: 0
	readonly property int colorsStep: 1
	readonly property int buttonsStep: 2
	readonly property int stepCount: 3
	property int step: setup.libraryStep
	readonly property var headings: ["Choose your music library", "", "Make it feel right"]
	// The colours step has neither heading nor reminder.
	readonly property bool showsHeading: setup.step !== setup.colorsStep
	readonly property string reminderText: setup.step === setup.buttonsStep
		? "Change button shape in Settings → Style and sound volume in Settings → Audio."
		: "Find saved themes in Settings → Style."

	// ---- The texts' heights (QLabel.heightForWidth) ----
	function textHeight(text, pixelSize, bold, width) {
		return controls.wrappedTextHeight(text, Theme.fontFamily, pixelSize, Math.max(1, width), bold)
	}
	function plainHeight(text, width) {
		return setup.textHeight(text, Theme.mainFontSize, Theme.interfaceBold, width)
	}
	readonly property var textMetrics: controls.fontMetrics(Theme.fontFamily, Theme.mainFontSize, Theme.interfaceBold)

	// ---- The library ----
	property string libraryFolder: appSettings.libraryRoot
	readonly property string libraryExplanation: "Choose your music library root. This is the root folder where you "
		+ "store your music, with artist and album folders inside."
	// wrappable_path: an invisible break after every separator, so the path wraps between folders.
	readonly property string libraryText: setup.libraryFolder !== ""
		? folderListing.shownPath(setup.libraryFolder).replace(/([\/\\])/g, "$1\u200b")
		: "No folder selected. You can choose one later in settings."
	property FolderPicker picker: null
	function chooseLibrary() {
		if (setup.picker !== null)
			return
		setup.picker = pickerComponent.createObject(null, {appFrame: setup.appFrame, transientParent: setup,
			startFolder: folderListing.pickerStart(setup.libraryFolder)})
		setup.picker.show()
	}
	Component {
		id: pickerComponent
		// choose_music_directory's title.
		FolderPicker {
			title: "Choose music library root"
			onChosen: (folder) => setup.libraryFolder = folder
			onAccepted: setup.forgetPicker()
			onRejected: setup.forgetPicker()
		}
	}
	function forgetPicker() {
		if (setup.picker === null)
			return
		setup.picker.destroy()
		setup.picker = null
	}

	// ---- The colours ----
	// The options: the dynamic theme's brightnesses and the two fixed themes (first_run.FIXED_THEMES, Theme's
	// fixedThemes).
	readonly property var dynamicChoices: [
		{mode: "any", title: "best fit", caption: "Use what fits the album art."},
		{mode: "dark", title: "dark", caption: "Favor darker colors."},
		{mode: "light", title: "light", caption: "Favor lighter colors."}]
	readonly property var fixedChoices: [
		{mode: "fixed_dark", title: "dark", caption: "Warm, dark colors."},
		{mode: "fixed_light", title: "light", caption: "Soft, light colors."}]
	readonly property string fixedPrefix: "fixed_"
	readonly property string dynamicHint: "Let Album Drive change theme colors to match the playing album."
	readonly property string fixedHint: "You can manually tune the colors in the Settings"
	property string choice: "any"
	// The keys a colour choice sets (THEME_CHOICE_KEYS: the theme's colours, the saved theme chosen and the dynamic
	// theme's two), as they were when the window opened (original_theme).
	readonly property var themeKeys: Object.values(Theme.colorKeys).concat(["selected_color_theme",
		"artwork_theme_enabled", "artwork_theme_mode"])
	readonly property var buttonKeys: ["ui_thickness", "corner_roundness", "button_sound_volume"]
	property var originals: ({})
	function takeOriginals() {
		const originals = {}
		for (const key of setup.themeKeys.concat(setup.buttonKeys))
			originals[key] = {present: appSettings.contains(key), value: appSettings.value(key)}
		setup.originals = originals
	}
	function restore(keys) {
		for (const key of keys) {
			const original = setup.originals[key]
			if (original.present)
				appSettings.setValue(key, original.value)
			else
				appSettings.remove(key)
		}
	}
	// choice_colors: the colours a choice brings, none for the one kept as it was. Best fit takes the system's fixed
	// theme, the dynamic dark and light the fixed one of their brightness.
	function choiceColors(mode) {
		if (setup.keepsCurrentColors && mode === setup.startChoice)
			return null
		const base = mode === "any" ? Theme.systemTheme() : mode.replace(setup.fixedPrefix, "")
		return Theme.fixedThemes[base] ?? null
	}
	// store_choice_colors: a choice's colours with no saved theme chosen, and whether the theme follows the album art
	// in which brightness; a choice without colours puts back the theme there was.
	function storeChoice() {
		const colors = setup.choiceColors(setup.choice)
		if (colors === null) {
			setup.restore(setup.themeKeys)
			return
		}
		for (const key in colors)
			appSettings.setValue(key, colors[key])
		appSettings.setValue("selected_color_theme", "")
		setup.storeChoiceMode()
	}
	function storeChoiceMode() {
		appSettings.setValue("artwork_theme_enabled", !setup.choice.startsWith(setup.fixedPrefix))
		appSettings.setValue("artwork_theme_mode", setup.choice.replace(setup.fixedPrefix, ""))
	}
	// preview_choice: a card checked shows its colours in the app at once.
	property bool previewing: false
	function pick(mode) {
		if (setup.choice === mode)
			return
		setup.choice = mode
		setup.previewing = true
		setup.storeChoice()
	}

	// ---- The buttons ----
	// The sliders (NumericSlider): Button thickness in steps of 25 % shown in px (display_scale .04), Corner roundness
	// and Button sound volume in %; their defaults are NUMERIC_DEFAULTS'.
	readonly property var buttonRows: [
		{key: "ui_thickness", label: "Button thickness", fallback: 100, low: 0, high: 300, step: 25, suffix: " px",
			scale: 0.04},
		{key: "corner_roundness", label: "Corner roundness", fallback: 32, low: 0, high: 100, step: 1, suffix: " %"},
		{key: "button_sound_volume", label: "Button sound volume", fallback: 100, low: 0, high: 100, step: 1,
			suffix: " %"}]
	function rowValue(row) {
		return Math.trunc(Number(appSettings.value(row.key, row.fallback)))
	}
	readonly property real sliderHeight: 48
	readonly property real sliderValueWidth: 84
	readonly property string buttonsExplanation: "Choose how your buttons look and sound."
	readonly property string buttonsHint: "0 px makes buttons flat and silent. Set volume to 0% to mute clicks."
	// QFormLayout: the label column as wide as the widest label, the field past it and the spacing. A label beside its
	// taller slider gets the least of the slider's height and 7/4 of its own (top-aligned, its text centred in it).
	// Narrow (WrapAllRows), each label is above its slider.
	function labelHintWidth(text) {
		return controls.labelWidth(text, Theme.fontFamily, Theme.mainFontSize, Theme.interfaceBold)
	}
	readonly property real formLabelWidth: Math.max(...setup.buttonRows.map(row => setup.labelHintWidth(row.label)))
	readonly property real formLabelHeight: setup.plainHeight(setup.buttonRows[0].label,
		setup.labelHintWidth(setup.buttonRows[0].label))
	readonly property int formLabelStretchNumerator: 7
	readonly property int formLabelStretchDenominator: 4
	readonly property real formLabelBoxHeight: Math.min(setup.sliderHeight,
		Math.floor(setup.formLabelHeight * setup.formLabelStretchNumerator / setup.formLabelStretchDenominator))
	readonly property real formFieldLeft: setup.narrow ? 0 : setup.formLabelWidth + setup.spacing
	readonly property real formRowHeight: setup.narrow ? setup.formLabelHeight + setup.spacing + setup.sliderHeight
		: Math.max(setup.formLabelBoxHeight, setup.sliderHeight)
	readonly property real formHeight: setup.buttonRows.length * setup.formRowHeight
		+ (setup.buttonRows.length - 1) * setup.spacing

	// ThemedButton: its height, and its sizeHint's width (also its least).
	readonly property real buttonHeight: Theme.scaledButton(Theme.buttonFaceBase) + Theme.controlHeadroom
		+ 2 * Theme.buttonShadow
	readonly property real buttonTextRoom: 40
	// ThemedButton.sizeHint's width, or the text's least width at the size it is drawn at when that is wider (a
	// small button size or a larger button text scale): no button is narrower than its text (the user's design).
	function buttonWidth(text) {
		return Math.max(Theme.scaledButton(controls.textAdvance(text, Theme.fontFamily, Theme.buttonFontSize, true)
			+ setup.buttonTextRoom) + 2 * Theme.controlHeadroom,
			controls.leastButtonWidth(text, Theme.fontFamily, Theme.buttonFontSize, Theme.interfaceBold))
	}

	// ---- The layout ----
	readonly property real left: setup.contentLeft + setup.layoutMargin
	readonly property real right: setup.width - setup.contentRight - setup.layoutMargin
	readonly property real top: setup.contentTop + setup.layoutMargin
	readonly property real bottom: setup.height - setup.contentBottom - setup.layoutMargin
	readonly property real actionsTop: setup.bottom - setup.buttonHeight
	readonly property real areaWidth: Math.max(0, setup.right - setup.left)
	readonly property real areaHeight: Math.max(0, setup.actionsTop - setup.spacing - setup.top)

	// The colour columns: side by side sharing the width, or stacked; a card's picture, then its check box above its
	// caption (the picture centred on them, or they on it).
	function columnWidths(width) {
		if (setup.narrow)
			return [width, width]
		// QBoxLayout gives an odd pixel to the first (measured at 901 wide).
		const first = Math.ceil((width - setup.columnSpacing) / 2)
		return [first, Math.max(0, width - setup.columnSpacing - first)]
	}
	function cardTextWidth(columnWidth) {
		return Math.max(0, columnWidth - 2 * setup.cardMargin - setup.exampleSide - setup.spacing)
	}
	// ChunkyCheckBox.sizeHint's height, as every card's box has it.
	readonly property real checkHeight: checkSizer.implicitHeight
	ChunkyCheckBox {
		id: checkSizer
		visible: false
		windowX: 0
		viewWidth: 0
	}
	function cardTextHeight(choice, columnWidth) {
		return setup.checkHeight + setup.cardTextGap
			+ setup.plainHeight(choice.caption, setup.cardTextWidth(columnWidth) - setup.captionIndent)
	}
	function cardHeight(choice, columnWidth) {
		return 2 * setup.cardMargin + Math.max(setup.exampleSide, setup.cardTextHeight(choice, columnWidth))
	}
	function columnHeight(hint, choices, columnWidth) {
		let height = setup.textHeight("Dynamic colors", Theme.settingsHeadingFontSize, true, columnWidth)
			+ setup.spacing + setup.plainHeight(hint, columnWidth)
		for (const choice of choices)
			height += setup.spacing + setup.cardHeight(choice, columnWidth)
		return height
	}
	// Each step's least height across a width.
	function pageHeight(step, width) {
		if (step === setup.libraryStep)
			return setup.plainHeight(setup.libraryExplanation, width) + setup.spacing + setup.buttonHeight + setup.spacing
				+ setup.plainHeight(setup.libraryText, width)
		if (step === setup.colorsStep) {
			const widths = setup.columnWidths(width)
			const dynamic = setup.columnHeight(setup.dynamicHint, setup.dynamicChoices, widths[0])
			const fixed = setup.columnHeight(setup.fixedHint, setup.fixedChoices, widths[1])
			return setup.narrow ? dynamic + setup.columnSpacing + fixed : Math.max(dynamic, fixed)
		}
		return setup.plainHeight(setup.buttonsExplanation, width) + setup.spacing + setup.formHeight + setup.spacing
			+ setup.buttonHeight + setup.spacing + setup.plainHeight(setup.buttonsHint, width)
	}
	// The body's least height: the step's label, the heading, the page and the reminder.
	function bodyHeight(width) {
		let height = setup.plainHeight("Step 1 of 3", width) + setup.bodySpacing + setup.pageHeight(setup.step, width)
		if (setup.showsHeading)
			height += setup.textHeight(setup.headings[setup.step], Theme.headingFontSize, Theme.interfaceBold, width)
				+ setup.bodySpacing + setup.bodySpacing + setup.plainHeight(setup.reminderText, width)
		return height
	}
	// QScrollArea with a resizable widget: the scroll bar shows (and takes its width) when the body does not fit.
	readonly property bool needsBar: Theme.scrollBars && setup.bodyHeight(setup.areaWidth) > setup.areaHeight
	readonly property real viewWidth: setup.needsBar ? Math.max(0, setup.areaWidth - setup.scrollBarWidth)
		: setup.areaWidth
	readonly property real contentHeight: Math.max(setup.areaHeight, setup.bodyHeight(setup.viewWidth))
	readonly property real scrollMaximum: Math.max(0, Math.round(setup.contentHeight - setup.areaHeight))
	property real scroll: 0
	function scrollTo(value) {
		setup.scroll = Math.max(0, Math.min(setup.scrollMaximum, value))
	}
	onScrollMaximumChanged: setup.scrollTo(setup.scroll)

	// set_step: a step starts at its top.
	function setStep(index) {
		setup.step = index
		setup.scroll = 0
	}
	// advance: Next, and past the last step accept.
	function advance() {
		if (setup.step < setup.stepCount - 1)
			setup.setStep(setup.step + 1)
		else
			setup.accept()
	}
	function goBack() {
		setup.setStep(Math.max(0, setup.step - 1))
	}

	Component.onCompleted: {
		setup.replace()
		setup.takeOriginals()
		setup.choice = setup.startChoice
	}
	// accept: the colours, the library when it is a folder, the buttons (already saved as they moved), and that the
	// setup is done.
	onAccepted: {
		setup.storeChoice()
		setup.storeChoiceMode()
		appSettings.setValue("selected_color_theme", "")
		if (setup.libraryFolder !== "" && folderListing.isFolder(setup.libraryFolder)) {
			appSettings.libraryRoot = setup.libraryFolder
			appSettings.lastFolder = setup.libraryFolder
		}
		appSettings.setValue("welcome_complete", true)
		appSettings.sync()
		setup.forgetPicker()
	}
	// reject: the buttons as they were, and the theme too once a choice has shown.
	onRejected: {
		setup.restore(setup.buttonKeys)
		if (setup.previewing)
			setup.restore(setup.themeKeys)
		setup.forgetPicker()
	}

	// QDialog's keys: Escape rejects; Enter presses the default button (Next) unless a button has the focus, which
	// presses itself.
	Shortcut {
		sequences: [StandardKey.Cancel, "Back"]
		onActivated: setup.reject()
	}
	Shortcut {
		sequences: ["Return", "Enter"]
		// A slider takes Enter itself (to change it with the arrows, the user's design).
		enabled: !(setup.activeFocusItem instanceof RaisedButton) && !(setup.activeFocusItem instanceof VolumeSlider)
			&& setup.picker === null
		onActivated: setup.advance()
	}

	// QLabel: as tall as its lines and a pixel (heightForWidth), which QPainter centres in it as lines of the font's
	// height (QFontMetrics, a pixel less than Text's own line), so they start half a pixel down, on the device pixel
	// Theme.paintedLineOffset finds.
	readonly property real labelSlack: 1
	function lineOffset(item, offset) {
		return Theme.paintedLineOffset(item.mapToItem(null, 0, 0).y, offset, setup.devicePixelRatio)
	}
	// Bumped once the layout has settled after anything moves the labels, for them to find their place again.
	property int placeRevision: 0
	function replace() {
		Qt.callLater(() => setup.placeRevision++)
	}
	onWidthChanged: setup.replace()
	onHeightChanged: setup.replace()
	onStepChanged: setup.replace()
	onScrollChanged: setup.replace()
	onDevicePixelRatioChanged: setup.replace()
	component Label: Text {
		id: label
		property real textSize: Theme.mainFontSize
		property bool textBold: Theme.interfaceBold
		height: setup.textHeight(text, textSize, textBold, width)
		topPadding: (setup.placeRevision, setup.lineOffset(label, setup.labelSlack / 2))
		wrapMode: Text.Wrap
		textFormat: Text.PlainText
		color: Theme.text
		font.family: Theme.fontFamily
		font.pixelSize: textSize
		font.bold: textBold
	}

	// ---- The scroll area ----
	Item {
		id: area
		objectName: "scrollArea"
		x: setup.left
		y: setup.top
		width: setup.areaWidth
		height: setup.areaHeight
		Item {
			id: view
			objectName: "viewport"
			width: setup.viewWidth
			height: area.height
			clip: true
			Item {
				id: body
				objectName: "body"
				y: -setup.scroll
				width: view.width
				height: setup.contentHeight
				readonly property real pageTop: setup.showsHeading ? heading.y + heading.height + setup.bodySpacing
					: heading.y
				readonly property real pageBottom: setup.showsHeading
					? body.height - setup.bodySpacing - reminder.height : body.height

				Label {
					id: stepLabel
					objectName: "stepLabel"
					width: body.width
					text: "Step " + (setup.step + 1) + " of " + setup.stepCount
				}
				Label {
					id: heading
					objectName: "heading"
					visible: setup.showsHeading
					y: stepLabel.height + setup.bodySpacing
					width: body.width
					textSize: Theme.headingFontSize
					text: setup.headings[setup.step]
				}

				// The library: its explanation, the button choosing it and where it is.
				Item {
					id: libraryPage
					objectName: "libraryPage"
					visible: setup.step === setup.libraryStep
					y: body.pageTop
					width: body.width
					height: body.pageBottom - body.pageTop
					Label {
						id: libraryExplanation
						objectName: "libraryExplanation"
						width: parent.width
						text: setup.libraryExplanation
					}
					RaisedButton {
						id: libraryButton
						objectName: "libraryButton"
						y: libraryExplanation.height + setup.spacing
						width: parent.width
						height: setup.buttonHeight
						text: setup.narrow ? "Browse" : "Choose music folder"
						windowX: setup.left + x
						viewWidth: setup.width
						onClicked: setup.chooseLibrary()
					}
					Label {
						objectName: "libraryLabel"
						y: libraryButton.y + libraryButton.height + setup.spacing
						width: parent.width
						text: setup.libraryText
					}
				}

				// The colours: the dynamic column and the fixed one, each a heading, a hint and its cards.
				Item {
					id: colorsPage
					objectName: "colorsPage"
					visible: setup.step === setup.colorsStep
					y: body.pageTop
					width: body.width
					height: body.pageBottom - body.pageTop
					readonly property var widths: setup.columnWidths(width)
					ColorColumn {
						objectName: "dynamicColumn"
						width: colorsPage.widths[0]
						headingText: "Dynamic colors"
						hint: setup.dynamicHint
						choices: setup.dynamicChoices
					}
					ColorColumn {
						objectName: "fixedColumn"
						x: setup.narrow ? 0 : colorsPage.widths[0] + setup.columnSpacing
						y: setup.narrow ? setup.columnHeight(setup.dynamicHint, setup.dynamicChoices, colorsPage.widths[0])
							+ setup.columnSpacing : 0
						width: colorsPage.widths[1]
						headingText: "Fixed colors"
						hint: setup.fixedHint
						choices: setup.fixedChoices
					}
				}

				// The buttons: the explanation, the form, a button to try and the hint.
				Item {
					id: buttonsPage
					objectName: "buttonsPage"
					visible: setup.step === setup.buttonsStep
					y: body.pageTop
					width: body.width
					height: body.pageBottom - body.pageTop
					Label {
						id: buttonsExplanation
						objectName: "buttonsExplanation"
						width: parent.width
						text: setup.buttonsExplanation
					}
					Repeater {
						model: setup.buttonRows
						delegate: Item {
							id: formRow
							required property var modelData
							required property int index
							readonly property var row: formRow.modelData
							readonly property real factor: Catalog.sliderFactor(formRow.row)
							readonly property int value: (appSettings.revision, setup.rowValue(formRow.row))
							// The volume is for nothing when the buttons are flat (preview_buttons).
							readonly property bool usable: formRow.row.key !== "button_sound_volume"
								|| (appSettings.revision, setup.rowValue(setup.buttonRows[0])) > 0
							y: buttonsExplanation.height + setup.spacing + formRow.index * (setup.formRowHeight + setup.spacing)
							width: buttonsPage.width
							height: setup.formRowHeight
							Text {
								id: formLabel
								objectName: "formLabel"
								width: setup.labelHintWidth(formRow.row.label)
								height: setup.narrow ? setup.formLabelHeight : setup.formLabelBoxHeight
								topPadding: (setup.placeRevision,
									setup.lineOffset(formLabel, (height - setup.textMetrics.height) / 2))
								text: formRow.row.label
								color: Theme.text
								font.family: Theme.fontFamily
								font.pixelSize: Theme.mainFontSize
								font.bold: Theme.interfaceBold
							}
							VolumeSlider {
								objectName: "formSlider"
								x: setup.formFieldLeft
								y: setup.narrow ? setup.formLabelHeight + setup.spacing : 0
								width: Math.max(0, formRow.width - setup.formFieldLeft - setup.sliderValueWidth)
								height: setup.sliderHeight
								enabled: formRow.usable
								minimum: controls.pythonRound(formRow.row.low * formRow.factor)
								maximum: controls.pythonRound(formRow.row.high * formRow.factor)
								value: Math.max(minimum, Math.min(maximum, controls.pythonRound(formRow.value * formRow.factor)))
								// NumericSlider: setSingleStep(max(1, round(step * factor))).
								singleStep: Math.max(1, controls.pythonRound(formRow.row.step * formRow.factor))
								// Space, Return or Enter to change it with the arrows (the user's design).
								editToChange: true
								windowX: setup.left + x
								viewWidth: setup.width
								onMoved: (position) => appSettings.setValue(formRow.row.key, Math.trunc(position / formRow.factor))
							}
							Text {
								id: formValue
								objectName: "formValue"
								x: formRow.width - setup.sliderValueWidth
								y: setup.narrow ? setup.formLabelHeight + setup.spacing : 0
								width: setup.sliderValueWidth
								height: setup.sliderHeight
								topPadding: (setup.placeRevision,
									setup.lineOffset(formValue, (height - setup.textMetrics.height) / 2))
								text: Catalog.valueText(formRow.row, formRow.value)
								color: Theme.text
								font.family: Theme.fontFamily
								font.pixelSize: Theme.mainFontSize
								font.bold: Theme.interfaceBold
							}
						}
					}
					RaisedButton {
						id: tryButton
						objectName: "tryButton"
						readonly property real formBottom: buttonsExplanation.height + setup.spacing + setup.formHeight
						x: Math.floor((parent.width - width) / 2)
						y: tryButton.formBottom + setup.spacing
						width: setup.buttonWidth(text)
						height: setup.buttonHeight
						text: "Try a button"
						windowX: setup.left + x
						viewWidth: setup.width
					}
					Label {
						objectName: "buttonsHint"
						y: tryButton.y + tryButton.height + setup.spacing
						width: parent.width
						text: setup.buttonsHint
					}
				}

				Label {
					id: reminder
					objectName: "reminder"
					visible: setup.showsHeading
					y: body.height - height
					width: body.width
					text: setup.reminderText
				}
			}

			// No edge fades: Python's (ScrollEdgeFade, background_only) are painted on the viewport and the body
			// before the body paints itself over them, so they never show here (measured: shown at full opacity, no
			// dots in the picture).
			WheelSteps {
				value: setup.scroll
				maximum: setup.scrollMaximum
				singleStep: setup.scrollStep
				pageStep: view.height
				onScrollRequested: (value) => setup.scrollTo(value)
			}
			TouchFlick {
				position: setup.scroll
				maximum: setup.scrollMaximum
				onMoved: (value) => setup.scrollTo(value)
			}
		}
		TrackScrollBar {
			objectName: "scrollBar"
			visible: setup.needsBar
			x: view.width
			width: setup.scrollBarWidth
			height: area.height
			windowX: area.x + x
			value: Math.round(setup.scroll)
			maximum: setup.scrollMaximum
			pageStep: Math.round(area.height)
			grooveTop: setup.grooveEnd
			grooveBottom: setup.grooveEnd
			grooveSide: setup.grooveSide
			surface: Theme.background
			accent: Theme.accent
			railAccent: Theme.backgroundAccent
			onMoved: (value) => setup.scrollTo(value)
		}
		// QScrollArea.focusNextPrevChild: a control Tab gives the focus to is scrolled into sight (ensureWidgetVisible,
		// with its default 50 px margins).
		readonly property real focusMargin: 50
		Connections {
			target: KeyboardFocus
			function onMoved(item) {
				if (!KeyboardFocus.inside(body, item))
					return
				const top = item.mapToItem(body, 0, 0).y
				const bottom = top + item.height
				if (top < setup.scroll + area.focusMargin)
					setup.scrollTo(top - area.focusMargin)
				else if (bottom > setup.scroll + area.height - area.focusMargin)
					setup.scrollTo(bottom - area.height + area.focusMargin)
			}
		}
	}

	// A colour column: its heading (settingsSection), its hint and a card for each choice.
	component ColorColumn: Item {
		id: column
		property string headingText
		property string hint
		property var choices: []
		height: setup.columnHeight(column.hint, column.choices, column.width)
		Label {
			id: columnHeading
			objectName: "columnHeading"
			width: column.width
			textSize: Theme.settingsHeadingFontSize
			textBold: true
			text: column.headingText
		}
		Label {
			id: columnHint
			objectName: "columnHint"
			y: columnHeading.height + setup.spacing
			width: column.width
			text: column.hint
		}
		Repeater {
			model: column.choices
			delegate: ColorCard {
				required property var modelData
				required property int index
				choice: modelData
				y: {
					let top = columnHint.y + columnHint.height + setup.spacing
					for (let before = 0; before < index; ++before)
						top += setup.cardHeight(column.choices[before], column.width) + setup.spacing
					return top
				}
				width: column.width
			}
		}
	}

	// ColorChoice (compact): the example picture (centred on the row) beside the check box with its caption under it
	// (at the row's top); a press anywhere on the card clicks and checks it.
	component ColorCard: Item {
		id: card
		property var choice
		objectName: "card_" + card.choice.mode
		height: setup.cardHeight(card.choice, card.width)
		readonly property real textHeight: setup.cardTextHeight(card.choice, card.width)
		readonly property real rowHeight: Math.max(setup.exampleSide, card.textHeight)
		MouseArea {
			anchors.fill: parent
			cursorShape: Qt.PointingHandCursor
			onPressed: {
				Sounds.button()
				setup.pick(card.choice.mode)
			}
		}
		Image {
			objectName: "example"
			x: setup.cardMargin
			y: setup.cardMargin + Math.floor((card.rowHeight - setup.exampleSide) / 2)
			width: setup.exampleSide
			height: setup.exampleSide
			// FirstRunExamples (FirstRunExamples::kName).
			source: "image://firstrunexample/" + card.choice.mode + "/" + setup.exampleSide + "/"
				+ String(Theme.background).replace("#", "")
			smooth: true
			cache: true
		}
		ChunkyCheckBox {
			objectName: "check"
			x: setup.cardMargin + setup.exampleSide + setup.spacing
			y: setup.cardMargin
			width: setup.cardTextWidth(card.width)
			height: setup.checkHeight
			text: card.choice.title
			placeRevision: setup.placeRevision
			checked: setup.choice === card.choice.mode
			windowX: setup.left + card.mapToItem(body, 0, 0).x + x
			viewWidth: setup.width
			onToggled: (checked) => {
				if (checked)
					setup.pick(card.choice.mode)
			}
		}
		// The caption's left margin is inside it (setContentsMargins).
		Label {
			objectName: "caption"
			x: setup.cardMargin + setup.exampleSide + setup.spacing
			y: setup.cardMargin + setup.checkHeight + setup.cardTextGap
			width: setup.cardTextWidth(card.width)
			height: setup.plainHeight(text, width - setup.captionIndent)
			leftPadding: setup.captionIndent
			text: card.choice.caption
		}
	}

	// Back (from the second step) and Next: Skip for now while no library is chosen on the first step, Start
	// listening on the last (the default button, highlighted).
	RaisedButton {
		id: backButton
		objectName: "back"
		visible: setup.step > 0
		x: setup.left
		y: setup.actionsTop
		width: setup.buttonWidth(text)
		height: setup.buttonHeight
		text: "Back"
		windowX: x
		viewWidth: setup.width
		onClicked: setup.goBack()
	}
	RaisedButton {
		id: nextButton
		objectName: "next"
		x: setup.right - width
		y: setup.actionsTop
		width: setup.buttonWidth(text)
		height: setup.buttonHeight
		text: setup.step === setup.stepCount - 1 ? (setup.narrow ? "Start" : "Start listening")
			: setup.step === setup.libraryStep && setup.libraryFolder === "" ? (setup.narrow ? "Skip" : "Skip for now")
			: "Next"
		highlighted: true
		windowX: x
		viewWidth: setup.width
		onClicked: setup.advance()
	}
}
