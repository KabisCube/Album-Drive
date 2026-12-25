import QtQuick

// A right-click menu's rows where the menu is taller than its window (the user's choice: the rows scroll by finger or
// wheel, with the edge fades of the other scrolling lists, and the search bar stays put). Lay it over the part of the
// panel that scrolls; what goes in it keeps the holder's coordinates (originY is where this area's top is in them).
// While everything fits nothing scrolls, nothing is cut and no fade shows, so a menu that fits is as it was.
Item {
	id: area
	// This area's top in the holder's coordinates, which the rows are laid out in.
	required property real originY
	// How far down the rows reach, from this area's top.
	required property real contentHeight
	// The surface under the rows, for the fades' dots.
	required property color color
	default property alias content: rows.data
	property real position: 0
	readonly property real maximum: Math.max(0, Math.ceil(area.contentHeight - area.height))
	readonly property bool scrolls: area.maximum > 0
	// What one wheel step scrolls (QScrollArea's single step, as the other hand-made scroll areas), and the fades' most
	// height (ScrollEdgeFade's), at most a quarter of the area.
	readonly property real singleStep: 20
	readonly property real largestFadeHeight: 24
	readonly property real fadeHeight: Math.min(area.largestFadeHeight, Math.floor(area.height / 4))

	clip: area.scrolls
	onMaximumChanged: area.scrollTo(area.position)
	function scrollTo(value) {
		area.position = Math.max(0, Math.min(area.maximum, Math.round(value)))
	}
	// Scrolls the least that shows the span (holder coordinates) whole, as far as it fits.
	function reveal(top, bottom) {
		const shownTop = area.originY + area.position
		if (top < shownTop)
			area.scrollTo(top - area.originY)
		else if (bottom > shownTop + area.height)
			area.scrollTo(bottom - area.originY - area.height)
	}

	Item {
		id: rows
		y: -area.originY - area.position
		width: area.width
		height: area.originY + area.contentHeight
	}
	WheelSteps {
		enabled: area.scrolls
		value: area.position
		maximum: area.maximum
		singleStep: area.singleStep
		pageStep: Math.max(1, area.height)
		onScrollRequested: (value) => area.scrollTo(value)
	}
	TouchFlick {
		position: area.position
		maximum: area.maximum
		onMoved: (value) => area.scrollTo(value)
	}
	EdgeFade {
		width: area.width
		height: area.fadeHeight
		atBottom: false
		shown: area.scrolls && area.position > 0
		color: area.color
	}
	EdgeFade {
		y: area.height - area.fadeHeight
		width: area.width
		height: area.fadeHeight
		atBottom: true
		shown: area.scrolls && area.position < area.maximum
		color: area.color
	}
}
