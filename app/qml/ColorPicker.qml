import QtQuick
import QtQuick.Shapes

// color_picker.ColorPickerDialog: a window of its own (the user's choice, as the Python app's dialog) for choosing a
// colour: the colour it opened with and the new one side by side, a field of saturation (across) and brightness
// (down) in the chosen hue, sliders for the hue and the red, green and blue channels with their values, and the
// colour as hexadecimal text. Everything but Cancel and "Use color" scrolls when the window is too short. Use color
// gives the new colour (picked).
FramedWindow {
	id: picker
	required property color initialColor
	signal picked(color color)

	// ScreenFit(self, 510, max(590, content height)): the content height is measured before the frame's margins are
	// added, so with the app's frame the body scrolls a little at the size it opens at, as it does in Python.
	readonly property real openWidth: 510
	readonly property real leastOpenHeight: 590
	fitWidth: picker.openWidth
	fitHeight: Math.max(picker.leastOpenHeight, picker.layoutMargin + picker.bodyHint + picker.spacing + picker.buttonHeight
		+ picker.layoutMargin)

	// The layouts: the window's margins (12) and spacing (Fusion's 6), the body's margins (8) and spacing (12), the
	// form's spacing (8) and the value labels' least width (44).
	readonly property real layoutMargin: 12
	readonly property real spacing: 6
	readonly property real bodyMargin: 8
	readonly property real bodySpacing: 12
	// Between a preview's label and its swatch: none, so only the swatch's own headroom is left above its face (the
	// user's change; the Python app keeps the body's 12 here as well).
	readonly property real previewLabelGap: 0
	readonly property real formSpacing: 8
	readonly property real valueWidth: 44
	readonly property real buttonHeight: Theme.scaledButton(Theme.buttonFaceBase) + Theme.controlHeadroom + 2 * Theme.buttonShadow
	// ColorField's least size (it takes the room the body has to spare), the ThemeSlider's height in a row, and the
	// hex field's (QLineEdit with 11 px padding).
	readonly property real fieldLeastHeight: 190
	readonly property real sliderHeight: 48
	readonly property real hexHeight: 44
	// themes.SCROLLBAR_STYLE's scroll bar (60 wide, its groove 12 from its ends and 6 from its sides), QScrollArea's
	// single step (20 px) and ScrollEdgeFade's height.
	readonly property real scrollBarWidth: 60
	readonly property real grooveEnd: 12
	readonly property real grooveSide: 6
	readonly property real scrollSingleStep: 20
	readonly property real fadeHeight: 24

	// QLabel's size hint, and QFormLayout's label height: no taller than 7/4 of its hint, at the row's top.
	readonly property var metrics: controls.fontMetrics(Theme.fontFamily, Theme.mainFontSize, Theme.interfaceBold)
	readonly property real labelHint: controls.wrappedTextHeight("Hue", Theme.fontFamily, Theme.mainFontSize,
		picker.width, Theme.interfaceBold)
	readonly property real formLabelHeight: Math.floor(picker.labelHint * 7 / 4)
	readonly property var channels: [{key: "hue", label: "Hue", maximum: 359}, {key: "red", label: "Red", maximum: 255},
		{key: "green", label: "Green", maximum: 255}, {key: "blue", label: "Blue", maximum: 255}]
	readonly property real labelColumn: Math.max(...picker.channels.concat([{label: "Hex color"}])
		.map(channel => controls.labelWidth(channel.label, Theme.fontFamily, Theme.mainFontSize, Theme.interfaceBold)))
	readonly property real formHeight: picker.channels.length * (picker.sliderHeight + picker.formSpacing)
		+ picker.hexHeight
	// The body's size hint: the previews' labels and swatches, the field at its least, the form.
	readonly property real bodyHint: 2 * picker.bodyMargin + picker.labelHint + picker.previewLabelGap + picker.buttonHeight
		+ picker.bodySpacing + picker.fieldLeastHeight + picker.bodySpacing + picker.formHeight

	// ---- The colour (set_color, choose_field, change_channel, edit_hex) ----
	property color chosen: picker.initialColor
	// The hue kept while the colour has none (grey), and the field's saturation and brightness.
	property real hue: Math.max(0, picker.initialColor.hsvHue)
	property real saturation: picker.initialColor.hsvSaturation
	property real brightness: picker.initialColor.hsvValue
	property bool hexValid: true
	readonly property int degrees: 360
	readonly property int lastDegree: 359
	// QColor's 16-bit channels as red() and the others give them: the 16-bit value over 257, rounded half up
	// (checked against QColor for every 16-bit value).
	readonly property int channelSteps: 65535
	readonly property int wideStepsPerByte: 257
	function channel8(fraction) {
		return Math.floor(Math.round(fraction * picker.channelSteps) / picker.wideStepsPerByte + 0.5)
	}
	function channelValue(key) {
		switch (key) {
		case "hue": return Math.min(picker.lastDegree, Math.round(picker.hue * picker.degrees))
		case "red": return picker.channel8(picker.chosen.r)
		case "green": return picker.channel8(picker.chosen.g)
		case "blue": return picker.channel8(picker.chosen.b)
		}
		return 0
	}
	function setColor(color, updateHex) {
		picker.chosen = color
		if (color.hsvHue >= 0)
			picker.hue = color.hsvHue
		picker.saturation = color.hsvSaturation
		picker.brightness = color.hsvValue
		if (updateHex !== false)
			hexField.text = picker.hexName(color)
		picker.hexValid = true
	}
	// QColor.name(): #rrggbb from the 8-bit channels.
	function hexName(color) {
		const pair = (fraction) => ("0" + picker.channel8(fraction).toString(16)).slice(-2)
		return "#" + pair(color.r) + pair(color.g) + pair(color.b)
	}
	function chooseField(saturation, brightness) {
		picker.setColor(Qt.hsva(picker.hue, saturation, brightness, 1))
	}
	readonly property int channelMaximum: 255
	function changeChannel(key, value) {
		if (key === "hue") {
			picker.hue = value / picker.degrees
			picker.setColor(Qt.hsva(picker.hue, picker.saturation, picker.brightness, 1))
			return
		}
		// QColor.setRed and the others: a colour that is not RGB (from the hue or the field) is first rebuilt from
		// its 8-bit channels; every RGB colour here (from hex text or a channel) already has whole 8-bit channels,
		// so the 8-bit channels are kept either way (checked against QColor).
		const color = picker.chosen
		const channel = (fraction) => picker.channel8(fraction) / picker.channelMaximum
		const scaled = value / picker.channelMaximum
		picker.setColor(Qt.rgba(key === "red" ? scaled : channel(color.r), key === "green" ? scaled : channel(color.g),
			key === "blue" ? scaled : channel(color.b), 1))
	}
	function editHex(text) {
		const valid = /^#?[0-9a-fA-F]{6}$/.test(text)
		picker.hexValid = valid
		if (valid)
			picker.setColor(Qt.color("#" + text.replace(/^#/, "")), false)
	}
	function use() {
		picker.picked(picker.chosen)
		picker.accept()
	}
	// QDialog's default button (accept_button.setDefault): Return where nothing else takes it presses Use color,
	// while it is enabled.
	function useByDefault(event) {
		event.accepted = true
		if (picker.hexValid)
			picker.use()
	}
	Component.onCompleted: hexField.text = picker.hexName(picker.chosen)

	title: "Choose color"
	modality: Qt.ApplicationModal
	Shortcut {
		sequences: [StandardKey.Cancel, "Back"]
		onActivated: picker.reject()
	}

	readonly property real left: picker.contentLeft + picker.layoutMargin
	readonly property real innerWidth: Math.max(0, picker.width - picker.left - picker.contentRight - picker.layoutMargin)
	readonly property real top: picker.contentTop + picker.layoutMargin
	readonly property real actionsTop: picker.height - picker.contentBottom - picker.layoutMargin - picker.buttonHeight
	readonly property real viewHeight: Math.max(0, picker.actionsTop - picker.spacing - picker.top)
	// QScrollArea (widgetResizable): the body is at least its hint tall; the bar shows only when it does not fit.
	readonly property bool scrolls: picker.bodyHint > picker.viewHeight
	readonly property real bodyWidth: Math.max(0, picker.innerWidth - (picker.scrolls ? picker.scrollBarWidth : 0))
	readonly property real bodyHeight: Math.max(picker.bodyHint, picker.viewHeight)
	readonly property int scrollMaximum: Math.max(0, Math.ceil(picker.bodyHeight - picker.viewHeight))
	property int scroll: 0
	function scrollTo(value) {
		picker.scroll = Math.max(0, Math.min(picker.scrollMaximum, Math.round(value)))
	}
	onScrollMaximumChanged: picker.scrollTo(picker.scroll)

	// A QLabel's own background: the app's style sheet gives every QWidget the window's background (BASE_STYLE's
	// QWidget rule), so a label hides the scroll fades' dots across its whole rect.
	component LabelBackground: Rectangle {
		color: Theme.background
	}

	Item {
		id: view
		objectName: "body"
		x: picker.left
		y: picker.top
		width: picker.bodyWidth
		height: picker.viewHeight
		clip: true

		// ScrollEdgeShadows' fades (background_only): the dots are painted on the scroll area's background, under the
		// labels, swatches, field and sliders.
		EdgeFade {
			width: view.width
			height: Math.min(picker.fadeHeight, Math.floor(view.height / 4))
			atBottom: false
			shown: picker.scroll > 0
			color: Theme.background
		}
		EdgeFade {
			readonly property real fadeHeight: Math.min(picker.fadeHeight, Math.floor(view.height / 4))
			y: view.height - fadeHeight
			width: view.width
			height: fadeHeight
			atBottom: true
			shown: picker.scroll < picker.scrollMaximum
			color: Theme.background
		}
		Item {
			id: body
			y: -picker.scroll
			width: view.width
			height: picker.bodyHeight
			readonly property real innerLeft: picker.bodyMargin
			readonly property real innerWidth: Math.max(0, body.width - 2 * picker.bodyMargin)
			// The previews: two equal columns, each a label over a swatch.
			readonly property real columnWidth: Math.max(0, (body.innerWidth - picker.bodySpacing) / 2)
			readonly property real swatchTop: picker.bodyMargin + picker.labelHint + picker.previewLabelGap
			readonly property real fieldTop: body.swatchTop + picker.buttonHeight + picker.bodySpacing
			readonly property real fieldHeight: body.height - (picker.bodyHint - picker.fieldLeastHeight)
			readonly property real formTop: body.fieldTop + body.fieldHeight + picker.bodySpacing
			readonly property real formFieldLeft: body.innerLeft + picker.labelColumn + picker.formSpacing

			Repeater {
				model: [{label: "Current", original: true}, {label: "New", original: false}]
				delegate: Item {
					id: preview
					required property var modelData
					required property int index
					x: body.innerLeft + Math.round(preview.index * (body.columnWidth + picker.bodySpacing))
					width: Math.round(body.columnWidth)
					LabelBackground {
						y: picker.bodyMargin
						width: preview.width
						height: picker.labelHint
					}
					Text {
						objectName: "previewLabel-" + preview.index
						y: picker.bodyMargin + Math.floor((picker.labelHint - picker.metrics.height) / 2)
							+ picker.metrics.ascent - baselineOffset
						text: preview.modelData.label
						color: Theme.text
						font.family: Theme.fontFamily
						font.pixelSize: Theme.mainFontSize
						font.bold: Theme.interfaceBold
					}
					RaisedButton {
						objectName: "swatch-" + preview.index
						y: body.swatchTop
						width: preview.width
						height: picker.buttonHeight
						swatchColor: preview.modelData.original ? picker.initialColor : picker.chosen
						takesFocus: false
						interactive: false
						windowX: view.x + preview.x
						viewWidth: picker.width
					}
				}
			}

			ColorField {
				id: colorField
				objectName: "field"
				x: body.innerLeft
				y: body.fieldTop
				width: body.innerWidth
				height: body.fieldHeight
				hue: picker.hue
				saturation: picker.saturation
				brightness: picker.brightness
				onChanged: (saturation, brightness) => picker.chooseField(saturation, brightness)
			}
			ToolTipArea {
				target: colorField
				text: "Click or drag to choose saturation and brightness. Hue and RGB can also be adjusted with the keyboard."
			}

			Repeater {
				model: picker.channels
				delegate: Item {
					id: channelRow
					required property var modelData
					required property int index
					y: body.formTop + channelRow.index * (picker.sliderHeight + picker.formSpacing)
					width: body.width
					height: picker.sliderHeight
					readonly property int value: picker.channelValue(channelRow.modelData.key)
					LabelBackground {
						x: body.innerLeft
						width: controls.labelWidth(channelRow.modelData.label, Theme.fontFamily, Theme.mainFontSize, Theme.interfaceBold)
						height: picker.formLabelHeight
					}
					LabelBackground {
						x: body.innerLeft + body.innerWidth - picker.valueWidth
						width: picker.valueWidth
						height: picker.sliderHeight
					}
					Text {
						objectName: "label-" + channelRow.modelData.key
						x: body.innerLeft
						y: Math.floor((picker.formLabelHeight - picker.metrics.height) / 2) + picker.metrics.ascent
							- baselineOffset
						text: channelRow.modelData.label
						color: Theme.text
						font.family: Theme.fontFamily
						font.pixelSize: Theme.mainFontSize
						font.bold: Theme.interfaceBold
					}
					VolumeSlider {
						objectName: "slider-" + channelRow.modelData.key
						x: body.formFieldLeft
						width: Math.max(0, body.innerLeft + body.innerWidth - picker.valueWidth - picker.formSpacing - x)
						height: picker.sliderHeight
						minimum: 0
						maximum: channelRow.modelData.maximum
						value: channelRow.value
						windowX: view.x + x
						viewWidth: picker.width
						onMoved: (value) => picker.changeChannel(channelRow.modelData.key, value)
						Keys.onReturnPressed: (event) => picker.useByDefault(event)
						Keys.onEnterPressed: (event) => picker.useByDefault(event)
					}
					Text {
						objectName: "value-" + channelRow.modelData.key
						x: body.innerLeft + body.innerWidth - picker.valueWidth
						width: picker.valueWidth
						y: Math.floor((picker.sliderHeight - picker.metrics.height) / 2) + picker.metrics.ascent
							- baselineOffset
						horizontalAlignment: Text.AlignRight
						text: channelRow.value + (channelRow.modelData.key === "hue" ? "°" : "")
						color: Theme.text
						font.family: Theme.fontFamily
						font.pixelSize: Theme.mainFontSize
						font.bold: Theme.interfaceBold
					}
				}
			}

			Item {
				readonly property real rowTop: body.formTop + picker.channels.length * (picker.sliderHeight
					+ picker.formSpacing)
				LabelBackground {
					x: body.innerLeft
					y: parent.rowTop
					width: controls.labelWidth("Hex color", Theme.fontFamily, Theme.mainFontSize, Theme.interfaceBold)
					height: picker.formLabelHeight
				}
				Text {
					objectName: "hexLabel"
					x: body.innerLeft
					y: parent.rowTop + Math.floor((picker.formLabelHeight - picker.metrics.height) / 2)
						+ picker.metrics.ascent - baselineOffset
					text: "Hex color"
					color: Theme.text
					font.family: Theme.fontFamily
					font.pixelSize: Theme.mainFontSize
					font.bold: Theme.interfaceBold
				}
				ThemedField {
					id: hexField
					objectName: "hex"
					x: body.formFieldLeft
					y: parent.rowTop
					width: Math.max(0, body.innerLeft + body.innerWidth - x)
					height: picker.hexHeight
					// Its own style sheet: rounded as corner_radius(8).
					radius: (controls.revision, controls.cornerRadius(8, Infinity, Infinity))
					placeholderText: "#RRGGBB"
					onTextEdited: picker.editHex(hexField.text)
					onAccepted: { if (picker.hexValid) picker.use() }
				}
			}
		}

		WheelSteps {
			value: picker.scroll
			maximum: picker.scrollMaximum
			singleStep: picker.scrollSingleStep
			pageStep: Math.max(1, picker.viewHeight)
			onScrollRequested: (value) => picker.scrollTo(value)
		}
	}
	TrackScrollBar {
		objectName: "scrollBar"
		visible: picker.scrolls
		x: view.x + view.width
		y: view.y
		width: picker.scrollBarWidth
		height: view.height
		windowX: x
		value: picker.scroll
		maximum: picker.scrollMaximum
		pageStep: Math.max(1, picker.viewHeight)
		grooveTop: picker.grooveEnd
		grooveBottom: picker.grooveEnd
		grooveSide: picker.grooveSide
		surface: Theme.background
		accent: Theme.accent
		railAccent: Theme.backgroundAccent
		onMoved: (value) => picker.scrollTo(value)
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
	RaisedButton {
		objectName: "cancel"
		x: picker.left + picker.cellLeft(0, 2)
		y: picker.actionsTop
		width: picker.cellWidth(0, 2)
		height: picker.buttonHeight
		text: "Cancel"
		windowX: x
		viewWidth: picker.width
		onClicked: picker.reject()
	}
	RaisedButton {
		objectName: "use"
		x: picker.left + picker.cellLeft(1, 2)
		y: picker.actionsTop
		width: picker.cellWidth(1, 2)
		height: picker.buttonHeight
		text: "Use color"
		enabled: picker.hexValid
		windowX: x
		viewWidth: picker.width
		onClicked: picker.use()
	}
}
