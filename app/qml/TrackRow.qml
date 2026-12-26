import QtQuick
import QtQuick.Shapes

// One track in the booklet's list (TrackNumberDelegate and TrackTitleDelegate): its number with its ink a line gap
// from the left, on whole device pixels, then its title, elided. Selected: a ring around the number. Playing: a play
// triangle in place of the number. No background either way.
Item {
	id: row
	required property string number
	required property string title
	required property int numberWidth
	required property int lineGap
	required property int fontSize
	required property color color
	required property bool selected
	required property bool playing
	// The list's keyboard focus is on this track (TrackTable's keys, the user's addition): its title is underlined.
	property bool keyFocus: false
	// A search result (the open album's search): its title gives up the wiggle's room and the wiggle follows it, in
	// the accent as the file browser's.
	property bool matched: false
	signal clicked()
	signal doubleClicked()

	// The number's ink (QFontMetricsF.tightBoundingRect), placed as TrackNumberDelegate.paint places it: its left a
	// line gap in, its middle on the row's, its pen origin rounded to device pixels. The number always fits its
	// column (the column is fitted to the widest number), so it is never shrunk.
	readonly property var ink: controls.textInk(row.number, Theme.fontFamily, row.fontSize)
	// The window's device pixels (Screen's ratio is the screen's own, 2 on a screen scaled to 1.5).
	readonly property real pixelRatio: row.Window.window !== null ? row.Window.window.devicePixelRatio : 1
	readonly property real originX: Math.round((row.lineGap - row.ink.x) * row.pixelRatio) / row.pixelRatio
	readonly property real originY: Math.round((row.height / 2 - (row.ink.y + row.ink.height / 2)) * row.pixelRatio)
		/ row.pixelRatio
	readonly property real inkCenterX: row.originX + row.ink.x + row.ink.width / 2
	readonly property real inkCenterY: row.originY + row.ink.y + row.ink.height / 2

	// The selection ring: a 3 px pen, as big as the row's content allows and clear of the column's sides (the
	// column's right is its last pixel, as QRect.right is).
	readonly property real ringPen: 3
	readonly property real ringMargin: 2
	readonly property real rowContentMinimum: 44
	readonly property real rowTextPadding: 12
	readonly property real ringRadius: Math.min(Math.max(row.rowContentMinimum, row.ink.fontHeight + row.rowTextPadding) / 2 - row.ringPen,
		row.height / 2 - row.ringPen, row.inkCenterX - row.ringMargin, row.numberWidth - 1 - row.inkCenterX - row.ringMargin)

	Text {
		visible: !row.playing
		x: row.originX
		y: row.originY - baselineOffset
		text: row.number
		color: row.color
		font.family: Theme.fontFamily
		font.pixelSize: row.fontSize
	}
	// drawEllipse with a 3 px pen: the pen straddles the radius.
	Rectangle {
		visible: row.selected
		width: 2 * row.ringRadius + row.ringPen
		height: width
		radius: width / 2
		x: row.inkCenterX - width / 2
		y: row.inkCenterY - height / 2
		color: "transparent"
		border.width: row.ringPen
		border.color: row.color
		antialiasing: true
	}
	Shape {
		visible: row.playing
		preferredRendererType: Shape.CurveRenderer
		ShapePath {
			strokeWidth: 1.5
			strokeColor: row.color
			fillColor: row.color
			joinStyle: ShapePath.RoundJoin
			capStyle: ShapePath.RoundCap
			startX: row.inkCenterX - 3; startY: row.inkCenterY - 5
			PathLine { x: row.inkCenterX + 5; y: row.inkCenterY }
			PathLine { x: row.inkCenterX - 3; y: row.inkCenterY + 5 }
			PathLine { x: row.inkCenterX - 3; y: row.inkCenterY - 5 }
		}
	}
	// TrackTitleDelegate: the rest of the row less half a line gap on the right, left-aligned, centred down.
	Text {
		id: titleText
		x: row.numberWidth
		width: Math.max(0, row.width - row.numberWidth - Math.round(row.lineGap / 2) - (row.matched ? wiggle.room : 0))
		height: row.height
		verticalAlignment: Text.AlignVCenter
		elide: Text.ElideRight
		text: row.title
		color: row.color
		font.family: Theme.fontFamily
		font.pixelSize: row.fontSize
	}

	SearchWiggle {
		id: wiggle
		visible: row.matched
		nameEnd: titleText.x + Math.min(titleText.width,
			controls.elidedTextAdvance(row.title, Theme.fontFamily, row.fontSize, titleText.width, false))
		rowMiddle: Math.floor((row.height - 1) / 2)
	}

	// FolderNameDelegate.paint's gap: the underline's bottom stays this far above the row's.
	readonly property int underlineBottomGap: 2
	FocusUnderline {
		visible: row.keyFocus
		start: titleText.x
		span: Math.min(titleText.width, controls.textAdvance(row.title, Theme.fontFamily, row.fontSize, false))
		// The title's one line, centred down the row.
		lineBottom: (row.height + titleText.contentHeight) / 2
		floor: row.height - row.underlineBottomGap
		color: row.color
	}

	MouseArea {
		id: rowPress
		anchors.fill: parent
		// Not the lift of a swipe (a list at its end leaves the touch to the row).
		onClicked: (mouse) => {
			if (!TouchPress.swipeEnded(rowPress.mapToItem(null, mouse.x, mouse.y)))
				row.clicked()
		}
		onDoubleClicked: row.doubleClicked()
	}
}
