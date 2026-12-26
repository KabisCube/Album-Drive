import QtQuick
import QtQuick.Shapes

// themes.ThemedButton in the 'chunky' theme: a raised face whose body leans away from the window's middle, its
// shadow, and a main.transport_icon drawing or its text. Pressed, the face sits down flat on its base. A disabled
// button's face is darker (paint_control); its icon keeps its colour (update_transport_icons).
Item {
	id: button
	// An icon (main.transport_icon), or else text (the button text font, shrunk to fit its room, centred).
	property string iconName: ""
	property string text: ""
	property int textSize: Theme.buttonFontSize
	// themeRole 'highlight': the face in the highlight colour and the icon in the accent colour.
	property bool highlighted: false
	// The transport buttons' shorter paint rect (button_paint_rect).
	property bool centerFlatFace: false
	// Set by the holder: where the button's left edge is in the window, and the window's width.
	required property real windowX
	required property real viewWidth
	signal clicked()

	// themes.NUMERIC_DEFAULTS['button_icon_size']; the sidebar's settings and search buttons use search_icon_size.
	property real iconSize: 28
	// main.transport_icon draws in a 32-unit square.
	readonly property real iconUnits: 32
	// paint_control: the body is the face colour darker by this; disabled_text_color darkens a disabled face.
	readonly property int bodyDarkerPercent: 125
	readonly property int disabledDarkerPercent: 120

	// QPushButton.isDown: held, with the pointer still over the button, or by Space while it has the focus.
	readonly property bool down: (mouse.pressed && mouse.containsMouse) || button.keyHeld
	// QPushButton's focus (Qt.StrongFocus): Tab and a press both give it the focus; Space (and Enter) click it. The
	// holder turns it off where Python's button takes no focus (Qt.NoFocus).
	property bool takesFocus: true
	activeFocusOnTab: button.takesFocus
	property bool keyHeld: false
	onActiveFocusChanged: if (!button.activeFocus) button.keyHeld = false
	Keys.onPressed: (event) => {
		KeyboardFocus.handleTab(button, event)
		if (!event.accepted)
			KeyboardFocus.toward(button, event)
		if (button.isClickKey(event.key) && !event.isAutoRepeat) {
			button.keyHeld = true
			event.accepted = true
			// QAbstractButton.pressed (Space, and Enter's click): ThemedButton clicks.
			Sounds.button()
		}
	}
	Keys.onReleased: (event) => {
		if (button.isClickKey(event.key) && !event.isAutoRepeat && button.keyHeld) {
			button.keyHeld = false
			event.accepted = true
			button.clicked()
		}
	}
	function isClickKey(key) {
		return key === Qt.Key_Space || key === Qt.Key_Return || key === Qt.Key_Enter
	}
	// themes.ColorSwatch: a button whose face shows a colour (swatchColor), with no text; transparent for none.
	property color swatchColor: "transparent"
	readonly property bool isSwatch: button.swatchColor.a > 0
	// The button's own face and text colours (ThemedButton's faceColor and faceTextColor properties, as the recap
	// sets them from its page's artwork); transparent for the theme's. A face of its own draws as highlighted.
	property color ownFaceColor: "transparent"
	property color ownTextColor: "transparent"
	readonly property bool hasOwnFace: button.ownFaceColor.a > 0
	readonly property bool hasOwnText: button.ownTextColor.a > 0
	readonly property color faceColor: button.isSwatch ? button.swatchColor
		: button.hasOwnFace ? button.ownFaceColor
		: button.highlighted ? Theme.highlight : Theme.accent
	readonly property color shownFaceColor: button.enabled ? button.faceColor
		: controls.darker(button.faceColor, button.disabledDarkerPercent)
	readonly property color iconColor: button.highlighted ? Theme.accent : Theme.backgroundAccent
	// The deepest the button may be (Python's maxThickness): no cap unless its holder sets one.
	property real maxDepth: Infinity
	readonly property var shapes: (controls.revision, controls.button(button.windowX, button.width, button.height, button.viewWidth,
		button.down, button.centerFlatFace, button.iconSize, button.maxDepth, thicknessPop.growth))

	// thickness_growth: a button the layout hid pops in flat when it shows again and springs up to its thickness
	// (ui_depth x the growth); one that goes is simply gone. As remember_layout_hide decides, it pops when it was
	// hidden itself or with a small row holding it (no taller than SMALL_ROW_HEIGHT or SMALL_ROW_CONTROLS buttons),
	// not when a page or the window it is on shows.
	readonly property real smallRowHeight: 160
	readonly property int smallRowControls: 3
	ThicknessPop { id: thicknessPop }
	readonly property real popGrowth: thicknessPop.growth
	// grow_widget: springs up from flat now (a paged row's newcomer).
	function popUp() {
		if (button.visible)
			thicknessPop.start()
	}
	property bool hiddenByLayout: false
	// The hidden item the button went with: the topmost one not shown whose parent is (the button itself when it
	// was hidden alone). Read once the hide has run through every item.
	function noteHide() {
		if (button.visible)
			return
		let hidden = button
		while (hidden.parent !== null && !hidden.parent.visible)
			hidden = hidden.parent
		const root = button.Window.contentItem
		if (hidden.parent === null || hidden === root)
			return
		const rowLimit = Math.max(button.smallRowHeight, button.smallRowControls * button.height)
		button.hiddenByLayout = hidden === button || hidden.height <= rowLimit
	}
	onVisibleChanged: {
		if (!button.visible) {
			thicknessPop.settle()
			Qt.callLater(button.noteHide)
		} else if (button.hiddenByLayout) {
			button.hiddenByLayout = false
			if (button.Window.window !== null && button.Window.window.visible)
				thicknessPop.start()
		}
	}
	Component.onCompleted: if (!button.visible) Qt.callLater(button.noteHide)

	FilledPath { pathData: button.shapes.shadow; fill: controls.shadowColor(Theme.background) }
	FilledPath { pathData: button.shapes.body; fill: controls.darker(button.shownFaceColor, button.bodyDarkerPercent) }
	FilledPath { pathData: button.shapes.face; fill: button.shownFaceColor }

	Item {
		x: button.shapes.iconRect.x
		y: button.shapes.iconRect.y
		width: button.iconUnits
		height: button.iconUnits
		transform: Scale {
			xScale: button.shapes.iconRect.width / button.iconUnits
			yScale: button.shapes.iconRect.height / button.iconUnits
		}
		Repeater {
			model: button.iconName !== "" ? controls.icon(button.iconName) : []
			delegate: Shape {
				id: piece
				required property var modelData
				preferredRendererType: Shape.CurveRenderer
				ShapePath {
					fillColor: piece.modelData.filled ? button.iconColor : "transparent"
					fillRule: piece.modelData.fillRule
					strokeColor: piece.modelData.strokeWidth > 0 ? button.iconColor : "transparent"
					strokeWidth: piece.modelData.strokeWidth
					capStyle: ShapePath.RoundCap
					joinStyle: ShapePath.RoundJoin
					PathSvg { path: piece.modelData.svg }
				}
			}
		}
	}

	// ThemedButton.paintEvent's text: draw_centered_text in button_text_rect(face), in the button text colour (a
	// disabled one's darker, disabled_text_color); a highlighted button's in the accent (button_text_color with
	// highlighted), darker too when disabled.
	// Text of its own is drawn as it is, also when disabled (QColor(face_text_color)).
	readonly property color textColor: button.hasOwnText ? button.ownTextColor
		: button.highlighted || button.hasOwnFace ? Theme.accent : Theme.backgroundAccent
	readonly property bool showsText: button.text !== "" && !button.isSwatch
	// No layout makes a text button narrower than this: its text and the least padding (the user's design).
	readonly property real leastWidth: button.showsText
		? controls.leastButtonWidth(button.text, Theme.fontFamily, button.textSize, Theme.interfaceBold) : 0
	readonly property var drawnText: button.showsText ? controls.buttonText(button.text, Theme.fontFamily, button.textSize,
		button.shapes.faceRect, false, Theme.interfaceBold) : null
	FilledPath {
		pathData: button.drawnText !== null ? button.drawnText.path : undefined
		fill: button.enabled || button.hasOwnText ? button.textColor
			: controls.darker(button.textColor, button.disabledDarkerPercent)
	}

	// The part the arrows between controls line up across (KeyboardFocus.toward): the face, not the headroom and
	// shadow the item reaches into.
	readonly property rect arrowFace: button.shapes.faceRect
	// The keyboard focus: under the text, or under the icon (the swatch's face has neither: under its middle half).
	readonly property real swatchUnderlineShare: 0.5
	readonly property real faceBottomGap: 2
	FocusUnderline {
		visible: KeyboardFocus.shows(button)
		readonly property rect face: button.shapes.faceRect
		start: button.drawnText !== null ? button.drawnText.inkLeft
			: button.iconName !== "" ? button.shapes.iconRect.x
			: face.x + face.width * (1 - button.swatchUnderlineShare) / 2
		span: button.drawnText !== null ? button.drawnText.inkWidth
			: button.iconName !== "" ? button.shapes.iconRect.width : face.width * button.swatchUnderlineShare
		lineBottom: button.drawnText !== null ? button.drawnText.lineBottom
			: button.iconName !== "" ? button.shapes.iconRect.y + button.shapes.iconRect.height : Infinity
		floor: face.y + face.height - button.faceBottomGap
		color: button.isSwatch ? Theme.backgroundAccent : button.drawnText !== null ? button.textColor : button.iconColor
	}

	// False lets presses through to what is behind (WA_TransparentForMouseEvents), without the disabled look.
	property bool interactive: true
	MouseArea {
		id: mouse
		anchors.fill: parent
		enabled: button.interactive
		onPressed: {
			Sounds.button()
			if (button.takesFocus)
				KeyboardFocus.press(button)
		}
		onClicked: button.clicked()
	}
}
