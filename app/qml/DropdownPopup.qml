import QtQuick

// ThemedComboBox's popup: a raised panel in the panel colour holding the options, one per row, the hovered one (or
// else the chosen one) underlined in the accent colour. It opens below the dropdown's raised underside and drops out
// from behind it on a spring (SpringScroll); a press anywhere outside closes it, and that press goes no further.
// It fills the window, so the panel can be drawn over everything and the outside presses caught.
Item {
	id: popup
	// The dropdown it belongs to (a SortDropdown): its options, chosen index, place and face.
	property SortDropdown dropdown: null
	readonly property bool open: popup.visible
	signal chosen(int index)
	visible: false

	// themes: CONTROL_HEADROOM, BUTTON_SHADOW; position_popup's room around the rows (CONTROL_HEADROOM + 16 +
	// 2 * BUTTON_SHADOW) and the rows' room around the text (DropdownDelegate.sizeHint), the rows' padding (6) and
	// the text's inset in its row (DropdownDelegate.paint).
	readonly property int controlHeadroom: 12
	readonly property int buttonShadow: 9
	readonly property int panelRoom: popup.controlHeadroom + 16 + 2 * popup.buttonShadow
	readonly property int rowTextRoom: 18
	readonly property int rowPadding: 6
	readonly property int textInset: 10
	// paint_underline: three pixels thick, its ends rounded faster than a groove (UNDERLINE_ROUNDNESS_SCALE); and the
	// panel's body shade (paint_control).
	readonly property int underlineThickness: 3
	readonly property real underlineRoundness: 40 / 32
	readonly property int bodyDarkerPercent: 125

	readonly property var options: popup.dropdown !== null ? popup.dropdown.options : []
	readonly property int textSize: popup.dropdown !== null ? popup.dropdown.textSize : Theme.buttonFontSize
	readonly property var metrics: controls.fontMetrics(Theme.fontFamily, popup.textSize, Theme.interfaceBold)
	readonly property int rowHeight: popup.metrics.height + popup.rowTextRoom
	readonly property real depth: (controls.revision, controls.surfaceDepth())

	// position_popup: as wide as the dropdown and tall enough for every row, below it unless there is more room
	// above. (Python measures the room on the screen; here the popup stays inside the window.)
	readonly property point origin: {
		popup.width; popup.height; popup.visible
		return popup.dropdown !== null ? popup.dropdown.mapToItem(popup, 0, 0) : Qt.point(0, 0)
	}
	readonly property real panelWidth: popup.dropdown !== null ? popup.dropdown.width : 0
	readonly property int desiredHeight: popup.rowHeight * popup.options.length + popup.panelRoom + Math.round(popup.depth)
	readonly property rect ownFace: popup.dropdown !== null ? popup.dropdown.face : Qt.rect(0, 0, 0, 0)
	readonly property real roomBelow: popup.height - (popup.origin.y + (popup.dropdown?.height ?? 0))
	readonly property real roomAbove: popup.origin.y
	readonly property bool opensUp: popup.roomBelow < popup.desiredHeight && popup.roomBelow < popup.roomAbove
	readonly property int panelHeight: Math.max(1, Math.min(popup.desiredHeight,
		popup.opensUp ? popup.roomAbove : popup.roomBelow))
	readonly property var shapes: (controls.revision, controls.button(popup.origin.x, popup.panelWidth, popup.panelHeight, popup.width,
		false, false, 0))
	readonly property rect panelFace: popup.shapes.faceRect
	// The edge the panel drops out of: the dropdown's raised underside (so the panel's rounded top corners are never
	// cut off), or its face's top when it opens upward; the panel's face meets it.
	readonly property real edge: popup.opensUp ? popup.origin.y + Math.round(popup.ownFace.y)
		: popup.origin.y + Math.round(popup.ownFace.y + popup.ownFace.height + popup.depth)
	readonly property real restingTop: popup.opensUp ? popup.edge - Math.round(popup.panelFace.y + popup.panelFace.height)
		: popup.edge - Math.round(popup.panelFace.y)
	// The panel's lean (control_offset), read back from where its face sits in its paint rect.
	readonly property real leanX: popup.controlHeadroom - popup.panelFace.x
	readonly property real leanY: popup.buttonShadow + popup.controlHeadroom - popup.panelFace.y
	// position_popup's layout margins: opening downward the top gets the raised underside's depth too, so the
	// borders read equal.
	readonly property real balance: popup.opensUp ? 0 : popup.depth
	readonly property rect list: {
		const padding = popup.rowPadding + popup.controlHeadroom
		const left = Math.round(padding - popup.leanX)
		const top = Math.round(padding - popup.leanY + popup.balance) + popup.buttonShadow
		const right = Math.round(padding + popup.leanX)
		const bottom = Math.round(popup.rowPadding + popup.leanY) + popup.buttonShadow
		return Qt.rect(left, top, Math.max(0, popup.panelWidth - left - right),
			Math.max(0, popup.panelHeight - top - bottom))
	}

	// ThemedComboBox.drop: the share of the panel's height still hidden behind the edge, 1 when it opens, sprung to 0.
	property real drop: 0
	property real dropVelocity: 0
	// DROPDOWN_SPRING_FREQUENCY and _DAMPING, SpringScroll's settle limits, its largest step (s) and substep (s).
	readonly property real springFrequency: 18
	readonly property real springDamping: 0.65
	readonly property real settleDistance: 0.002
	readonly property real settleSpeed: 0.03
	readonly property real longestStep: 0.05
	readonly property real substep: 0.004
	readonly property int millisecondsPerSecond: 1000

	// The row under the pointer, -1 for none.
	property int hoveredRow: -1

	function show() {
		if (popup.dropdown === null || popup.options.length === 0)
			return
		// ThemedComboBox.showPopup: the list opening clicks.
		if (!popup.visible)
			Sounds.button()
		popup.hoveredRow = -1
		popup.drop = 1
		popup.dropVelocity = 0
		popup.visible = true
		spring.restart()
		popup.forceActiveFocus(Qt.PopupFocusReason)
	}
	function hide() {
		spring.stop()
		popup.visible = false
		// The focus goes back to the dropdown, as Qt gives it back to the combo box when its list closes.
		if (popup.dropdown !== null && popup.activeFocus)
			popup.dropdown.forceActiveFocus(Qt.PopupFocusReason)
	}

	// The list's keys (QListView in the combo's popup): Up and Down move the underline from the chosen option, Home
	// and End to the ends; Enter, Return and Space choose; Escape, F4 and Alt+Up close it. Tab stays in the list.
	// Every key goes to the open list first, as it does to Qt's popup: Escape and Space close or choose here and
	// never reach the settings' Cancel shortcut or the main window's play/pause.
	Keys.onShortcutOverride: (event) => event.accepted = true
	Keys.onPressed: (event) => {
		event.accepted = true
		const last = popup.options.length - 1
		const from = popup.hoveredRow >= 0 ? popup.hoveredRow : (popup.dropdown?.currentIndex ?? 0)
		switch (event.key) {
		case Qt.Key_Up:
			if (event.modifiers & Qt.AltModifier)
				popup.hide()
			else
				popup.hoveredRow = Math.max(0, from - 1)
			break
		case Qt.Key_Down: popup.hoveredRow = Math.min(last, from + 1); break
		case Qt.Key_Home: case Qt.Key_PageUp: popup.hoveredRow = 0; break
		case Qt.Key_End: case Qt.Key_PageDown: popup.hoveredRow = last; break
		case Qt.Key_Return: case Qt.Key_Enter: case Qt.Key_Space:
			popup.hide()
			popup.chosen(from)
			break
		case Qt.Key_Escape: case Qt.Key_F4: popup.hide(); break
		default: event.accepted = event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab
		}
	}

	// SpringScroll.step with damping under 1: substeps of the elapsed time.
	FrameAnimation {
		id: spring
		running: false
		onTriggered: {
			const elapsed = Math.min(popup.longestStep, spring.frameTime)
			const steps = Math.max(1, Math.ceil(elapsed / popup.substep))
			let distance = popup.drop
			let velocity = popup.dropVelocity
			for (let step = 0; step < steps; ++step) {
				const acceleration = -popup.springFrequency * popup.springFrequency * distance
					- 2 * popup.springDamping * popup.springFrequency * velocity
				velocity += acceleration * elapsed / steps
				distance += velocity * elapsed / steps
			}
			if (Math.abs(distance) < popup.settleDistance && Math.abs(velocity) < popup.settleSpeed) {
				distance = velocity = 0
				spring.stop()
			}
			popup.drop = distance
			popup.dropVelocity = velocity
		}
	}

	// A press outside the panel closes it and is used up (WA_NoMouseReplay).
	MouseArea {
		anchors.fill: parent
		acceptedButtons: Qt.AllButtons
		onPressed: popup.hide()
		onWheel: (wheel) => wheel.accepted = true
	}

	// Only what is past the edge shows: the panel comes out from behind the dropdown.
	Item {
		id: reveal
		x: 0
		y: popup.opensUp ? 0 : popup.edge
		width: popup.width
		height: popup.opensUp ? popup.edge : Math.max(0, popup.height - popup.edge)
		clip: true

		Item {
			id: panel
			x: popup.origin.x
			y: popup.restingTop + (popup.opensUp ? 1 : -1) * Math.round(popup.drop * popup.panelHeight) - reveal.y
			width: popup.panelWidth
			height: popup.panelHeight

			FilledPath { pathData: popup.shapes.shadow; fill: controls.shadowColor(Theme.background) }
			FilledPath { pathData: popup.shapes.body; fill: controls.darker(Theme.panel, popup.bodyDarkerPercent) }
			FilledPath { pathData: popup.shapes.face; fill: Theme.panel }

			Item {
				x: popup.list.x
				y: popup.list.y
				width: popup.list.width
				height: popup.list.height
				clip: true

				Repeater {
					model: popup.options
					delegate: Item {
						id: row
						required property var modelData
						required property int index
						y: row.index * popup.rowHeight
						width: parent.width
						height: popup.rowHeight
						readonly property bool underlined: popup.hoveredRow >= 0 ? popup.hoveredRow === row.index
							: popup.dropdown !== null && popup.dropdown.currentIndex === row.index
						// DropdownDelegate.paint: the text inset in its row, elided, in the text colour.
						readonly property real textWidth: Math.max(0, row.width - 2 * popup.textInset)

						Text {
							id: label
							x: popup.textInset
							width: row.textWidth
							height: row.height
							verticalAlignment: Text.AlignVCenter
							elide: Text.ElideRight
							text: row.modelData.label
							color: Theme.text
							font.family: Theme.fontFamily
							font.pixelSize: popup.textSize
							font.bold: Theme.interfaceBold
						}
						// paint_underline at min(rect.bottom() - 3, rect.center().y() + font height / 2 + 1), on whole
						// pixels (QRect's bottom and centre round down).
						Rectangle {
							visible: row.underlined
							readonly property int rectBottom: row.height - 1
							readonly property int rectCenter: Math.floor(rectBottom / 2)
							readonly property real lineY: Math.min(rectBottom - popup.underlineThickness,
								rectCenter + popup.metrics.height / 2 + 1)
							x: popup.textInset
							y: Math.round(lineY - popup.underlineThickness / 2)
							width: Math.round(Math.min(row.textWidth, label.implicitWidth))
							height: popup.underlineThickness
							radius: (controls.revision, controls.grooveRadius(width, height, popup.underlineRoundness))
							color: Theme.accent
						}
					}
				}

				MouseArea {
					anchors.fill: parent
					hoverEnabled: true
					// QListView.indexAt: below the last row there is no row, and the chosen one is underlined.
					onPositionChanged: (mouse) => {
						const index = Math.floor(mouse.y / popup.rowHeight)
						popup.hoveredRow = index >= 0 && index < popup.options.length ? index : -1
					}
					onExited: popup.hoveredRow = -1
					onClicked: (mouse) => {
						const index = Math.floor(mouse.y / popup.rowHeight)
						if (index >= 0 && index < popup.options.length) {
							popup.hide()
							popup.chosen(index)
						}
					}
				}
			}
			// The panel's face takes its own presses, so they don't close it.
			MouseArea {
				z: -1
				x: popup.panelFace.x
				y: popup.panelFace.y
				width: popup.panelFace.width
				height: popup.panelFace.height
			}
		}
	}
}
