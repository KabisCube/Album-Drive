import QtQuick

// themes.ChunkyTabBar: a row of tabs drawn as raised buttons side by side (paint_tab), each as wide as its text in the
// button font and its room (tabSizeHint), the current one in the highlight colour with accent text, the others in the
// accent with the button text colour. A press makes a tab current (mousePressEvent).
// Not ported yet: paging the tabs with the scroll arrows (SnapPager, TabScrollButton) when they do not fit, and the
// tab sound.
Item {
	id: bar
	property var tabs: []
	property int currentIndex: 0
	// ButtonTextSizing: the size the window's text buttons share; fittedSize is the largest at which every tab fits.
	property int textSize: Theme.buttonFontSize
	required property real windowX
	required property real viewWidth

	// tabSizeHint: the text's advance in the button font plus 36 at the button scale, and the control headroom on
	// both sides across; 50 at the scale, a headroom and twice (BUTTON_SHADOW - 3) down. tab_face_rect: the tab's rect less 3 on the
	// left, 5 on the right and BUTTON_SHADOW above and below, lifted by half a headroom.
	readonly property real controlHeadroom: 12
	readonly property real buttonShadow: 9
	readonly property real tabTextRoom: 36
	readonly property real tabFaceHeight: 50
	readonly property real tabShadowTrim: 3
	readonly property real faceInsetLeft: 3
	readonly property real faceInsetRight: 5
	readonly property int bodyDarkerPercent: 125
	// paint_control darkens a disabled control's colour (disabled_text_color), and button_text_color the current
	// tab's text.
	readonly property int disabledDarkerPercent: 120
	readonly property real tabHeight: Theme.scaledButton(bar.tabFaceHeight) + bar.controlHeadroom
		+ 2 * (bar.buttonShadow - bar.tabShadowTrim)
	function tabWidth(text) {
		return Theme.scaledButton(controls.textAdvance(text, Theme.fontFamily, Theme.defaultButtonFontSize, Theme.interfaceBold)
			+ bar.tabTextRoom) + 2 * bar.controlHeadroom
	}
	readonly property var tabLefts: {
		const lefts = []
		let x = 0
		for (const text of bar.tabs) {
			lefts.push(x)
			x += bar.tabWidth(text)
		}
		return lefts
	}
	function faceRect(index) {
		return Qt.rect(bar.faceInsetLeft, bar.buttonShadow - bar.controlHeadroom / 2,
			bar.tabWidth(bar.tabs[index]) - bar.faceInsetLeft - bar.faceInsetRight, bar.tabHeight - 2 * bar.buttonShadow)
	}
	readonly property int fittedSize: {
		let size = Theme.buttonFontSize
		for (let index = 0; index < bar.tabs.length; ++index) {
			const face = (controls.revision, controls.controlIn(bar.faceRect(index), bar.windowX + bar.tabLefts[index], bar.viewWidth,
				false)).faceRect
			size = Math.min(size, controls.fittedButtonTextSize(bar.tabs[index], Theme.fontFamily,
				Theme.buttonFontSize, face, false, Theme.interfaceBold))
		}
		return size
	}

	// QTabBar's keys (keyPressEvent): Left and Right make the tab beside the current one current. Tab gives the bar the
	// focus (Qt.TabFocus); a press does not.
	activeFocusOnTab: true
	Keys.onPressed: (event) => {
		KeyboardFocus.handleTab(bar, event)
		if (event.accepted)
			return
		const step = event.key === Qt.Key_Left ? -1 : event.key === Qt.Key_Right ? 1 : 0
		if (step === 0)
			return
		event.accepted = true
		const previous = bar.currentIndex
		bar.currentIndex = Math.max(0, Math.min(bar.tabs.length - 1, bar.currentIndex + step))
		// ChunkyTabBar.keyPressEvent: a key that changes the tab clicks.
		if (bar.currentIndex !== previous)
			Sounds.button()
	}
	readonly property real faceBottomGap: 2

	implicitWidth: bar.tabs.length > 0 ? bar.tabLefts[bar.tabs.length - 1] + bar.tabWidth(bar.tabs[bar.tabs.length - 1]) : 0
	implicitHeight: bar.tabHeight

	Repeater {
		model: bar.tabs
		delegate: Item {
			id: tab
			required property string modelData
			required property int index
			objectName: "tab-" + modelData
			readonly property bool selected: tab.index === bar.currentIndex
			readonly property color faceColor: bar.enabled ? (tab.selected ? Theme.highlight : Theme.accent)
				: controls.darker(tab.selected ? Theme.highlight : Theme.accent, bar.disabledDarkerPercent)
			readonly property var shapes: (controls.revision, controls.controlIn(bar.faceRect(tab.index), bar.windowX + x, bar.viewWidth,
				false))
			x: bar.tabLefts[tab.index]
			width: bar.tabWidth(tab.modelData)
			height: bar.tabHeight

			FilledPath { pathData: tab.shapes.shadow; fill: controls.shadowColor(Theme.background) }
			FilledPath { pathData: tab.shapes.body; fill: controls.darker(tab.faceColor, bar.bodyDarkerPercent) }
			FilledPath { pathData: tab.shapes.face; fill: tab.faceColor }
			// draw_centered_text with fit, clipped to the face: the current tab's in button_text_color(highlighted),
			// the accent; the others' in the button text colour.
			readonly property var drawnText: controls.buttonText(tab.modelData, Theme.fontFamily, bar.textSize,
				tab.shapes.faceRect, false, Theme.interfaceBold)
			readonly property color textColor: !tab.selected ? Theme.backgroundAccent
				: bar.enabled ? Theme.accent : controls.darker(Theme.accent, bar.disabledDarkerPercent)
			FilledPath {
				pathData: tab.drawnText.path
				fill: tab.textColor
			}
			// The keyboard focus: under the current tab's text.
			FocusUnderline {
				visible: tab.selected && KeyboardFocus.shows(bar)
				start: tab.drawnText.inkLeft
				span: tab.drawnText.inkWidth
				lineBottom: tab.drawnText.lineBottom
				floor: tab.shapes.faceRect.y + tab.shapes.faceRect.height - bar.faceBottomGap
				color: tab.textColor
			}
			MouseArea {
				anchors.fill: parent
				// play_tab_sound: a press on a tab clicks.
				onPressed: {
					Sounds.button()
					bar.currentIndex = tab.index
				}
			}
		}
	}
}
