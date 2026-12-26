import QtQuick
import "SettingsCatalog.js" as Catalog

// One settings page's form (theme_settings.SettingsPage with its SettingsFormLayout): section headings across the form,
// each row's label in the label column beside its control (wide), or above it across the form (narrow:
// QFormLayout.WrapAllRows), every second section on a shaded band.
// The rows come from SettingsCatalog; the window (host) reads and saves their values and runs their actions.
Item {
	id: form
	// SettingsWindow: value, setValue, isDefault, rowEnabled, resetShown, reset, rowText, comboOptions, swatchColor, runAction,
	// actionEnabled, openDropdown, buttonTextSize, labelColumnWidth, verticalSpacing.
	required property var host
	// The page's sections ({title, rows}), the rows the search leaves.
	required property var sections
	// Where the form's left edge is in the window, and the window's width (for the controls' lean).
	required property real windowX
	required property real viewWidth
	// prepare_pages' narrow layout (the window decides it).
	property bool narrow: false
	// The settings' search: the labels, lines and headings holding it are search results, each marked with the
	// wiggle after its last line (as the file browser's; the user's request). The label column's gap past the widest
	// label (24) and the field gap leave it room, so no text gives up width for it.
	property string filter: ""
	readonly property bool filtering: !folderSearch.textMatches("", form.filter)
	function matches(text) { return form.filtering && folderSearch.textMatches(text, form.filter) }
	component ResultWiggle: SearchWiggle {
		required property Text label
		visible: form.matches(label.text)
		nameEnd: label.x + label.lastLineEnd
		rowMiddle: label.y + Math.floor(label.lastLineMiddle - 0.5)
	}
	// A searchable text: where its last line ends and its middle, for the wiggle.
	component ResultText: Text {
		property real lastLineEnd: 0
		property real lastLineMiddle: 0
		onLineLaidOut: (line) => {
			if (!line.isLast)
				return
			lastLineEnd = line.x + line.implicitWidth
			lastLineMiddle = line.y + line.height / 2
		}
	}

	// SettingsFormLayout: margins 16 (8 at the sides when narrow), horizontal spacing 16, SETTING_INDENT (none when
	// narrow); SECTION_GAP between sections.
	readonly property real margin: 16
	readonly property real narrowSideMargin: 8
	readonly property real fieldGap: 16
	readonly property real indent: 16
	readonly property real sectionGap: 20
	// CONTROL_MAX_WIDTH; the slider's value label (SLIDER_VALUE_WIDTH) and the reset button's room beside a control
	// (wrap_setting_reset's spacing 4 and SettingResetButton's 48 x 54).
	readonly property real controlMaxWidth: 300
	readonly property real sliderValueWidth: 84
	readonly property real resetSpacing: 4
	// SettingResetButton.sizeHint: a square of 24 at the button scale (at least 20) with the headroom and shadows;
	// its icon stays 20.
	readonly property real controlHeadroom: 12
	readonly property real buttonShadow: 9
	readonly property real resetBase: 24
	readonly property real resetLeast: 20
	readonly property real resetSquare: Math.max(form.resetLeast, Theme.scaledButton(form.resetBase))
	readonly property real resetWidth: form.resetSquare + 2 * form.controlHeadroom
	readonly property real resetHeight: form.resetSquare + form.controlHeadroom + 2 * form.buttonShadow
	readonly property real resetIconSize: 20
	// The controls' heights at button_scale 1: ThemedButton and ThemedComboBox (44 + headroom + two shadows),
	// ChunkyCheckBox (36 + headroom + shadow), NumericSlider (its row; the ThemeSlider in it is 48 tall, centred) and
	// ColorSwatch's width (120 + the headroom on both sides).
	// ThemedButton and ThemedComboBox: a face of 44 at the button scale with the headroom and shadows; the check box
	// as ChunkyCheckBox.sizeHint (36 at the scale, or the text's height and 6, with the headroom and a shadow).
	readonly property real buttonFaceBase: 44
	readonly property real checkBoxBase: 36
	readonly property real checkTextRoom: 6
	readonly property real buttonHeight: Theme.scaledButton(form.buttonFaceBase) + form.controlHeadroom
		+ 2 * form.buttonShadow
	readonly property real checkHeight: Math.max(Theme.scaledButton(form.checkBoxBase),
		form.metrics.height + form.checkTextRoom) + form.controlHeadroom + form.buttonShadow
	// NumericSlider: as tall as its ThemeSlider (setMinimumHeight 48); a resettable row is as tall as its reset
	// button when that is taller (at button size 44: 54), and the slider is centred in it.
	readonly property real sliderHeight: 48
	readonly property real swatchWidth: 144
	// SettingsPage.paintEvent: the band's inset from the page's sides, its reach above and below the section, its
	// corner radius and its shade (black, or white on a dark page, at this alpha; dark below this lightness).
	readonly property real bandInset: 8
	readonly property real bandReach: 6
	readonly property real bandRadius: 8
	readonly property real bandAlpha: 14 / 255
	readonly property real darkPageLightness: 0.45
	// The label's box as Qt lays it out beside a one-line field (measured in the Python app's dump: 36 px tall,
	// centred on the field, its text centred in it).
	readonly property real labelBoxHeight: 36
	readonly property int disabledDarkerPercent: 120

	readonly property var metrics: controls.fontMetrics(Theme.fontFamily, Theme.mainFontSize, Theme.interfaceBold)
	readonly property real sideMargin: form.narrow ? form.narrowSideMargin : form.margin
	readonly property real labelLeft: form.sideMargin + (form.narrow ? 0 : form.indent)
	// Narrow, every label is as wide as the form inside its margins (label_width) and the field starts under it.
	readonly property real labelWidth: form.narrow ? Math.max(0, form.width - 2 * form.sideMargin)
		: form.host.labelColumnWidth
	readonly property real fieldLeft: form.narrow ? form.labelLeft
		: form.labelLeft + form.host.labelColumnWidth + form.fieldGap
	readonly property real fieldColumn: Math.max(0, form.width - form.sideMargin - form.fieldLeft)
	readonly property real textWidth: Math.max(0, form.width - form.sideMargin - form.labelLeft)
	readonly property real headingWidth: Math.max(0, form.width - 2 * form.sideMargin)
	// fit_narrow_combo: narrow, a combo beside a reset button is as wide as its shown option needs (at least 160), and
	// at most the label's width less 64 and CONTROL_MAX_WIDTH.
	readonly property real narrowComboLeast: 160
	readonly property real narrowComboTrim: 64
	readonly property real narrowComboRoom: Math.max(0, form.labelWidth - form.narrowComboTrim)
	// The space QFormLayout keeps between rows, and narrow between a label and its field.
	readonly property real rowGap: Math.max(0, form.host.verticalSpacing)

	// bold: a heading's (SettingsSectionLabel's font-weight: bold); otherwise the interface font's weight.
	function textHeight(text, size, width, bold) {
		return controls.wrappedTextHeight(text, Theme.fontFamily, size, width, bold ?? Theme.interfaceBold)
	}
	function rowText(row) {
		return form.host.rowText(row.textId, form.narrow ? form.textWidth : 0)
	}
	function labelText(row) {
		if (row.kind === "note")
			return form.host.rowText(row.noteId, 0)
		return row.labelId !== undefined ? form.host.rowText(row.labelId, 0) : (row.label ?? "")
	}
	// The control's height, its field's (with a reset button, the taller of the two; wide, a note's text beside it
	// counts too), and the row's: narrow, the label's wrapped height and the row gap above the field.
	function fieldHeight(row) {
		switch (row.kind) {
		case "check": return form.checkHeight
		case "slider": return form.sliderHeight
		case "text": return form.textHeight(form.rowText(row), Theme.mainFontSize, form.textWidth)
		default: return form.buttonHeight
		}
	}
	function fieldRowHeight(row) {
		let height = form.fieldHeight(row)
		if (row.resettable)
			height = Math.max(height, form.resetHeight)
		if (row.kind === "note" && !form.narrow)
			height = Math.max(height, form.textHeight(form.labelText(row), Theme.mainFontSize, form.labelWidth))
		return height
	}
	function labelHeight(row) {
		return form.textHeight(form.labelText(row), Theme.mainFontSize, form.labelWidth)
	}
	function fieldTop(row) {
		return form.narrow && row.kind !== "text" ? form.labelHeight(row) + form.rowGap : 0
	}
	function rowHeight(row) {
		return form.fieldTop(row) + form.fieldRowHeight(row)
	}
	// SettingsFormLayout.setGeometry, wide: the label's box moved so its centre is the field's (the control, or the
	// row holding it and its reset button), QRect centres on whole pixels.
	function labelBoxTop(row, rowTop) {
		const fieldTop = rowTop + form.fieldTop(row)
		return fieldTop + Math.floor((form.fieldRowHeight(row) - 1) / 2) - Math.floor((form.labelBoxHeight - 1) / 2)
	}

	// SettingsFormLayout.setGeometry and row_offsets: rows one under another with the vertical spacing between them;
	// a negative spacing pulls each row up over the one before (at most to 1 px of it), except after a heading or a
	// section gap, before a gap and before a line of text (a QLabel).
	// The page's entries in order (section gaps, headings and rows), made again only when the sections change, so
	// a resize moves the rows rather than making them again.
	readonly property var entries: {
		const entries = []
		for (let index = 0; index < form.sections.length; ++index) {
			const section = form.sections[index]
			if (index > 0)
				entries.push({type: "gap"})
			// A section without a title (the page's Restore defaults) has no heading.
			if (section.title !== "")
				entries.push({type: "heading", section: index, title: section.title})
			for (const row of section.rows)
				entries.push({type: "row", section: index, row: row})
		}
		return entries
	}
	readonly property var layout: {
		const spacing = form.host.verticalSpacing
		const gap = Math.max(0, spacing)
		const items = form.entries.map(entry => {
			const height = entry.type === "gap" ? form.sectionGap + gap
				: entry.type === "heading" ? form.textHeight(entry.title, Theme.settingsHeadingFontSize, form.headingWidth, true)
				: form.rowHeight(entry.row)
			return Object.assign({height: height}, entry)
		})
		let top = form.margin
		for (let index = 0; index < items.length; ++index) {
			const item = items[index]
			item.top = top
			const next = items[index + 1]
			const keepsDistance = item.type !== "row" || next === undefined || next.type === "gap"
				|| (next.type === "row" && next.row.kind === "text" && !next.row.widget)
			// row_offsets: no overlap when the rows wrap.
			const overlap = keepsDistance || form.narrow ? 0
				: Math.max(Math.min(0, spacing), Math.min(0, 1 - item.height))
			top += item.height + gap + overlap
		}
		const bottom = items.length > 0 ? items[items.length - 1].top + items[items.length - 1].height : 0
		// The bands: every second section, from its heading to its last row.
		const bands = []
		for (let index = 1; index < form.sections.length; index += 2) {
			if (form.sections[index].title === "")
				continue
			const members = items.filter(item => item.section === index)
			if (members.length === 0)
				continue
			const first = members[0].top
			const last = members[members.length - 1]
			bands.push({top: first - form.bandReach, height: last.top + last.height - first + 2 * form.bandReach})
		}
		return {items: items, bands: bands, height: bottom + form.margin}
	}
	implicitHeight: form.layout.height
	// scroll_snap.layout_bands: every row, heading and gap as [top, bottom, faceTop, faceBottom], the face leaving out
	// the shadow room controls keep above (BUTTON_SHADOW + CONTROL_HEADROOM, less the face's FACE_DEPTH) and below.
	readonly property real faceDepth: 4
	// The stats (StatsView.scroll_bands) are a line of text whose band is all face.
	readonly property var snapBands: form.layout.items.map(item => {
		const bottom = item.top + item.height
		if (item.type === "row" && item.row.widget)
			return [item.top, bottom, item.top, bottom]
		const faceTop = Math.min(item.top + form.buttonShadow + form.controlHeadroom - form.faceDepth, bottom)
		return [item.top, bottom, faceTop, Math.max(faceTop, bottom - form.buttonShadow + form.faceDepth)]
	})

	// SettingsPage.paintEvent: the page on the panel base.
	Rectangle {
		anchors.fill: parent
		color: Theme.panel
	}
	readonly property color bandColor: Theme.panel.hslLightness < form.darkPageLightness
		? Qt.rgba(1, 1, 1, form.bandAlpha) : Qt.rgba(0, 0, 0, form.bandAlpha)
	Repeater {
		model: form.layout.bands
		delegate: Rectangle {
			required property var modelData
			x: form.bandInset
			y: modelData.top
			width: form.width - 2 * form.bandInset
			height: modelData.height
			radius: form.bandRadius
			color: form.bandColor
		}
	}

	// The page's halftone fades (ScrollEdgeFade, painted on its background by paint_scroll_background): over the bands
	// and under the rows, at the top and bottom of the part in view while the page can scroll that way.
	property real viewTop: 0
	property real viewHeight: form.height
	property real fadeHeight: 24
	property real scrollMaximum: 0
	EdgeFade {
		y: form.viewTop
		width: form.width
		height: form.fadeHeight
		atBottom: false
		shown: form.viewTop > 0
		color: Theme.panel
	}
	EdgeFade {
		y: form.viewTop + form.viewHeight - form.fadeHeight
		width: form.width
		height: form.fadeHeight
		atBottom: true
		shown: form.viewTop < form.scrollMaximum
		color: Theme.panel
	}

	Repeater {
		model: form.entries
		delegate: Item {
			id: entry
			required property int index
			required property var modelData
			readonly property var row: modelData.row ?? null
			readonly property var placed: form.layout.items[entry.index]
			y: entry.placed?.top ?? 0
			width: form.width
			height: entry.placed?.height ?? 0

			// SettingsSectionLabel: the heading, its text centred down its box.
			ResultText {
				id: heading
				visible: entry.modelData.type === "heading"
				x: form.sideMargin
				width: form.headingWidth
				height: entry.height
				verticalAlignment: Text.AlignVCenter
				wrapMode: Text.WordWrap
				text: entry.modelData.title ?? ""
				color: Theme.text
				font.family: Theme.fontFamily
				font.pixelSize: Theme.settingsHeadingFontSize
				font.bold: true
			}
			ResultWiggle {
				label: heading
				visible: heading.visible && form.matches(heading.text)
			}

			// Not sized here: a Loader with a size stretches its item to it, and each row sizes itself.
			Loader {
				active: entry.row !== null
				sourceComponent: {
					if (entry.row === null)
						return null
					switch (entry.row.kind) {
					case "text": return textRow
					default: return controlRow
					}
				}
				property var row: entry.row
				property real rowHeight: entry.height
			}
		}
	}

	// A line of text across the form, word-wrapped.
	Component {
		id: textRow
		Item {
			readonly property var row: parent.row
			readonly property real rowHeight: parent.rowHeight
			ResultText {
				id: lineText
				x: form.labelLeft
				width: form.textWidth
				height: parent.rowHeight
				verticalAlignment: Text.AlignVCenter
				wrapMode: Text.WordWrap
				text: form.rowText(parent.row)
				color: Theme.text
				font.family: Theme.fontFamily
				font.pixelSize: Theme.mainFontSize
				font.bold: Theme.interfaceBold
			}
			ResultWiggle { label: lineText }
		}
	}

	// A label in the label column and its control beside it, with the reset button at the field column's end.
	Component {
		id: controlRow
		Item {
			id: line
			readonly property var row: parent.row
			readonly property real controlHeight: form.fieldHeight(line.row)
			// The field's room: the whole row when wide, under the label when narrow.
			readonly property real fieldTop: form.fieldTop(line.row)
			readonly property real fieldHeight: form.fieldRowHeight(line.row)
			readonly property real controlTop: line.fieldTop + Math.floor((line.fieldHeight - line.controlHeight) / 2)
			height: parent.rowHeight
			width: form.width

			// QFormLayout: the label's box centred on the field (QRect centres, whole pixels), its text centred in it;
			// a note wraps in the label column. Narrow, the label (word-wrapped across the form) is at the row's top.
			readonly property bool isNote: line.row.kind === "note"
			readonly property string labelText: form.labelText(line.row)
			readonly property real labelTextHeight: line.isNote ? form.textHeight(line.labelText, Theme.mainFontSize,
				form.labelWidth) : form.metrics.height
			ResultText {
				id: rowLabel
				x: form.labelLeft
				y: form.narrow ? 0
					: line.isNote ? line.controlTop + Math.floor((line.controlHeight - line.labelTextHeight) / 2)
					: form.labelBoxTop(line.row, 0) + Math.floor((form.labelBoxHeight - line.labelTextHeight) / 2)
				width: form.labelWidth
				wrapMode: Text.WordWrap
				text: line.labelText
				// A setting's label is disabled with its control (option_labels; notes are not), and then drawn
				// in OPTIONDIM, the text colour darker (disabled_text_color).
				readonly property bool dimmed: !line.isNote && !form.host.rowEnabled(line.row)
				color: dimmed ? controls.darker(Theme.text, form.disabledDarkerPercent) : Theme.text
				font.family: Theme.fontFamily
				font.pixelSize: Theme.mainFontSize
				font.bold: Theme.interfaceBold
			}
			ResultWiggle { label: rowLabel }

			// Each row makes only its own control (and its reset button when it has one), not every kind hidden.
			// ThemedButton (buttons and the note's button): as wide as the field column allows, up to the most.
			Loader {
				id: buttonLoader
				active: line.row.kind === "button" || line.row.kind === "note"
				sourceComponent: Component {
					RaisedButton {
						x: form.fieldLeft
						y: line.controlTop
						// Never narrower than its text (the user's design).
						width: Math.max(leastWidth, Math.min(form.controlMaxWidth, form.fieldColumn))
						height: form.buttonHeight
						text: form.host.actionText(line.row)
							?? (form.host.shortTexts && line.row.shortText !== undefined ? line.row.shortText : (line.row.text ?? ""))
						textSize: form.host.buttonTextSize
						enabled: form.host.rowEnabled(line.row)
						windowX: form.windowX + x
						viewWidth: form.viewWidth
						onClicked: form.host.runAction(line.row.action, line.row)
					}
				}
			}

			Loader {
				id: checkLoader
				active: line.row.kind === "check"
				sourceComponent: Component {
					ChunkyCheckBox {
						x: form.fieldLeft
						y: line.controlTop
						width: implicitWidth
						height: form.checkHeight
						checked: line.row.kind === "check" && form.host.value(line.row)
						windowX: form.windowX + x
						viewWidth: form.viewWidth
						onToggled: (checked) => form.host.setValue(line.row, checked)
					}
				}
			}

			// NumericSlider: the ThemeSlider and its value label beside it, in the room the reset button leaves.
			Loader {
				id: sliderLoader
				active: line.row.kind === "slider"
				sourceComponent: Component {
					Item {
						x: form.fieldLeft
						y: line.controlTop
						width: Math.max(0, form.fieldColumn - form.resetSpacing - form.resetWidth)
						height: form.sliderHeight
						readonly property var steps: line.row.kind === "slider" ? form.host.sliderSteps(line.row)
							: ({minimum: 0, maximum: 0, position: 0, singleStep: 1})
						VolumeSlider {
							enabled: form.host.rowEnabled(line.row)
							x: 0
							y: 0
							width: Math.max(0, parent.width - form.sliderValueWidth)
							height: form.sliderHeight
							minimum: parent.steps.minimum
							maximum: parent.steps.maximum
							value: parent.steps.position
							singleStep: parent.steps.singleStep
							// Space, Return or Enter to change it with the arrows (the user's design).
							editToChange: true
							windowX: form.windowX + form.fieldLeft
							viewWidth: form.viewWidth
							onMoved: (value) => form.host.setSliderPosition(line.row, value)
						}
						Text {
							x: parent.width - form.sliderValueWidth
							width: form.sliderValueWidth
							height: form.sliderHeight
							verticalAlignment: Text.AlignVCenter
							text: line.row.kind === "slider" ? Catalog.valueText(line.row, form.host.value(line.row)) : ""
							color: Theme.text
							font.family: Theme.fontFamily
							font.pixelSize: Theme.mainFontSize
							font.bold: Theme.interfaceBold
						}
					}
				}
			}

			// ThemedComboBox: beside a reset button as wide as its text needs (narrow: fit_narrow_combo), else as wide
			// as the field column allows; at most CONTROL_MAX_WIDTH.
			Loader {
				id: comboLoader
				active: line.row.kind === "combo"
				sourceComponent: Component {
					SortDropdown {
						id: dropdown
						x: form.fieldLeft
						y: line.controlTop
						options: line.row.kind === "combo" ? form.host.comboOptions(line.row.optionsId) : []
						currentIndex: {
							if (line.row.kind !== "combo")
								return 0
							const current = form.host.comboValue(line.row)
							const index = dropdown.options.findIndex(option => option.value === current)
							return Math.max(0, index)
						}
						// ThemedComboBox.minimumSizeHint, as SortDropdown sizes itself.
						width: !line.row.resettable ? Math.min(form.controlMaxWidth, form.fieldColumn)
							: form.narrow ? Math.min(Math.max(form.narrowComboLeast, dropdown.currentTextWidth),
								form.narrowComboRoom, form.controlMaxWidth)
							: Math.min(form.controlMaxWidth, dropdown.hintWidth)
						height: form.buttonHeight
						enabled: form.host.rowEnabled(line.row)
						textSize: Math.min(form.host.buttonTextSize, dropdown.fittedTextSize)
						windowX: form.windowX + x
						viewWidth: form.viewWidth
						onPopupRequested: form.host.openDropdown(dropdown, line.row)
						onStepped: (index) => {
							if (line.row.key !== "")
								form.host.setValue(line.row, dropdown.options[index].value)
						}
					}
				}
			}

			Loader {
				id: swatchLoader
				active: line.row.kind === "swatch"
				sourceComponent: Component {
					RaisedButton {
						x: form.fieldLeft
						y: line.controlTop
						width: form.swatchWidth
						height: form.buttonHeight
						swatchColor: line.row.kind === "swatch" ? form.host.swatchColor(line.row) : "transparent"
						enabled: form.host.rowEnabled(line.row)
						windowX: form.windowX + x
						viewWidth: form.viewWidth
						onClicked: form.host.chooseColor(line.row)
					}
				}
			}

			// SettingResetButton: kept in its place while hidden (retainSizeWhenHidden), shown while its row is enabled
			// and the value differs from its default (update_reset_buttons).
			Loader {
				id: resetLoader
				active: line.row.resettable === true
				sourceComponent: Component {
					RaisedButton {
						visible: form.host.resetShown(line.row)
						x: form.fieldLeft + form.fieldColumn - form.resetWidth
						y: line.fieldTop + Math.floor((line.fieldHeight - form.resetHeight) / 2)
						width: form.resetWidth
						height: form.resetHeight
						iconName: "reset"
						iconSize: form.resetIconSize
						windowX: form.windowX + x
						viewWidth: form.viewWidth
						onClicked: form.host.reset(line.row)
					}
				}
			}

			// The controls' tooltips (over them, so a disabled one still shows its own), a check box's on its label too.
			readonly property string tip: form.host.rowTip(line.row)
			ToolTipArea { target: buttonLoader.item; text: line.tip }
			ToolTipArea { target: checkLoader.item; text: line.tip }
			ToolTipArea { target: line.row.kind === "check" ? rowLabel : null; text: line.tip }
			ToolTipArea { target: sliderLoader.item; text: line.tip }
			ToolTipArea { target: comboLoader.item; text: line.tip }
			ToolTipArea { target: swatchLoader.item; text: line.tip }
			ToolTipArea { target: resetLoader.item; text: form.host.resetTip(line.row, line.labelText) }
		}
	}
}
