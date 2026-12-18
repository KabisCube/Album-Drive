import QtQuick

// The underline under the text (or icon) of the control holding the keyboard focus, drawn as themes.paint_underline
// draws the folder list's chosen folder's: 3 px thick, its ends rounded faster than a groove
// (UNDERLINE_ROUNDNESS_SCALE), its middle 1 px below the bottom of the text's line, but never lower than floor. The
// user's design (2026-12-18): the Python app has no visible focus mark on its raised controls.
Rectangle {
	id: underline
	// Set by the control: where the underline starts across, its span, the bottom of the text's line (or the icon's bottom), the
	// lowest the underline's bottom may reach, and the colour (the control's text or icon colour).
	property real start: 0
	property real span: 0
	property real lineBottom: 0
	property real floor: Infinity
	readonly property int thickness: 3
	readonly property real roundness: 40 / 32
	// FolderNameDelegate.paint: the line's middle sits this far below the font's line.
	readonly property int dropBelowLine: 1
	readonly property real middleY: Math.min(underline.lineBottom + underline.dropBelowLine,
		underline.floor - underline.thickness / 2)

	visible: false
	x: Math.round(underline.start)
	y: controls.pythonRound(underline.middleY - underline.thickness / 2)
	width: Math.round(underline.span)
	height: underline.thickness
	radius: (controls.revision, controls.grooveRadius(underline.width, underline.height, underline.roundness))
}
