import QtQuick

// RaisedToolTips.show in this window: the text on the dropdown list's raised panel (RaisedLabel, paint_raised_panel)
// in the text colour and the interface font, word-wrapped at TOOLTIP_MAX_WIDTH, by the pointer (TOOLTIP_OFFSET),
// kept inside the window (Python keeps it on the screen: its tooltip is a window of its own) and above the pointer
// when it would go past the bottom. Laid over everything in the window; it takes no pointer.
Item {
	id: tip
	anchors.fill: parent
	z: 1000000
	readonly property bool shown: ToolTips.owner !== null && ToolTips.owner.Window.window === tip.Window.window
	visible: tip.shown

	readonly property point offset: Qt.point(10, 18)
	readonly property int maxTextWidth: 360
	readonly property int aboveGap: 4
	// RaisedLabel.PADDING; fit_face's probe (200 x 100, BUTTON_SHADOW, CONTROL_HEADROOM): the margins around the
	// text are the probe face's insets and the padding. QLabel's own room past the text (setFixedWidth's + 4).
	readonly property int horizontalPadding: 14
	readonly property int verticalPadding: 8
	readonly property real probeWidth: 200
	readonly property real probeHeight: 100
	readonly property int buttonShadow: 9
	readonly property int controlHeadroom: 12
	readonly property int labelRoom: 4
	readonly property int bodyDarkerPercent: 125

	readonly property int fontSize: Theme.mainFontSize
	readonly property int textWidth: tip.shown ? controls.wrappedTextWidth(ToolTips.text, Theme.fontFamily,
		tip.fontSize, tip.maxTextWidth, Theme.interfaceBold) : 0
	readonly property real depth: controls.depth
	// fit_face measures its probe against the label's own width (control_offset of the probe's middle in the
	// label): the face leans by this much, which moves the text off the middle. The width it settles on with the
	// same text is used (the Python app's depends on the tooltip shown before).
	readonly property real settledWidth: tip.textWidth + 2 * (tip.controlHeadroom + tip.horizontalPadding) + tip.labelRoom
	readonly property real lean: Math.max(-1, Math.min(1, 1 - tip.probeWidth / Math.max(1, tip.settledWidth))) * tip.depth
	readonly property int leftMargin: Math.round(tip.controlHeadroom - tip.lean + tip.horizontalPadding)
	readonly property int rightMargin: Math.round(tip.controlHeadroom + tip.lean + tip.horizontalPadding)
	readonly property int topMargin: Math.round(tip.buttonShadow + tip.controlHeadroom - tip.depth + tip.verticalPadding)
	readonly property int bottomMargin: Math.round(tip.probeHeight - (tip.probeHeight - tip.buttonShadow - tip.depth)
		+ tip.verticalPadding)
	readonly property int labelWidth: tip.textWidth + tip.leftMargin + tip.rightMargin + tip.labelRoom
	readonly property int contentWidth: tip.labelWidth - tip.leftMargin - tip.rightMargin
	readonly property int labelHeight: tip.topMargin + tip.bottomMargin + (tip.shown ? controls.wrappedTextHeight(
		ToolTips.text, Theme.fontFamily, tip.fontSize, tip.contentWidth, Theme.interfaceBold) : 0)
	// screen.right() and bottom(): the last pixel's column and row.
	readonly property real labelX: Math.max(0, Math.min(ToolTips.windowPoint.x + tip.offset.x, tip.width - 1 - tip.labelWidth))
	readonly property real labelY: {
		const below = ToolTips.windowPoint.y + tip.offset.y
		return below + tip.labelHeight > tip.height - 1 ? ToolTips.windowPoint.y - tip.labelHeight - tip.aboveGap : below
	}
	// paint_raised_panel: paint_control on button_paint_rect, the label being a window of its own (no lean sideways).
	readonly property var shapes: (controls.revision, controls.button(0, tip.labelWidth, tip.labelHeight, tip.labelWidth,
		false, false, 0))

	Item {
		x: Math.round(tip.labelX)
		y: Math.round(tip.labelY)
		width: tip.labelWidth
		height: tip.labelHeight
		FilledPath { pathData: tip.shapes.shadow; fill: controls.shadowColor(Theme.background) }
		FilledPath { pathData: tip.shapes.body; fill: controls.darker(Theme.panel, tip.bodyDarkerPercent) }
		FilledPath { pathData: tip.shapes.face; fill: Theme.panel }
		Text {
			x: tip.leftMargin
			y: tip.topMargin
			width: tip.contentWidth
			wrapMode: Text.WordWrap
			text: ToolTips.text
			color: Theme.text
			font.family: Theme.fontFamily
			font.pixelSize: tip.fontSize
			font.bold: Theme.interfaceBold
		}
	}
}
