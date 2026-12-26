import QtQuick

// The album header on the title bar (overflow_controls.OverflowControls with the album count): the count on the left.
// The album size control and the sort dropdown that Python keeps on the right of it are in the album grid's
// right-click menu instead (the user's design), so the header is only the count, and the title bar keeps its own
// height with it (the user's choice: Python's bar is as tall as its controls).
Item {
	id: header
	// The library's opacity (set_album_backdrop_opacity), which the count follows.
	property real fade: 1
	// The gap the holder leaves before the window buttons' faces (the user's choice).
	readonly property int controlGap: 8

	// While no folder is open: the holder's note on the saved library being reached (open_library_when_reachable).
	property string libraryNote: ""
	// main: the count label's text, in its 'muted' style (the secondary font size, the text colour).
	// While scanning: "Scanning folders…" until the first album folder is found, then main.scan_progress's count.
	readonly property string countText: albums.scanning
		? (albums.scanFound > 0 ? "Scanning… " + albums.scanFound + " album folders found" : "Scanning folders…")
		: albums.folder === "" ? (header.libraryNote !== "" ? header.libraryNote : "No folder selected")
		: albums.count > 0 ? albums.count + " albums" : "No music found."
	readonly property int countWidth: controls.textAdvance(header.countText, Theme.fontFamily, Theme.mainFontSize, Theme.interfaceBold)
	readonly property bool countShown: header.width >= header.countWidth
	// The count's ink (its tight bounding box) is centred between the header's top and its bottom, so it sits in the
	// middle of the bar the holder spans with it (the user's choice), whatever the font's line spacing.
	readonly property rect countInk: countMetrics.tightBoundingRect(header.countText)

	FontMetrics {
		id: countMetrics
		font: countLabel.font
	}

	Text {
		id: countLabel
		visible: header.countShown
		opacity: header.fade
		width: header.countWidth
		// The line's top is its ascent above the baseline, and the ink starts countInk.y (negative) from the baseline.
		y: (header.height - header.countInk.height) / 2 - (countMetrics.ascent + header.countInk.y)
		text: header.countText
		color: Theme.text
		font.family: Theme.fontFamily
		font.pixelSize: Theme.mainFontSize
		font.bold: Theme.interfaceBold
	}
}
