import QtQuick

// A row of text buttons sharing its width. While every button's share holds its text (its leastWidth) the shares
// are equal, as the Python app's rows split them. Otherwise each gets its least width and the room left over in
// equal parts; and when even the least widths don't fit, the row pages between scroll arrows (SnapPager,
// TabScrollButton, as OverflowControls does), only whole buttons showing, the one the keyboard focus reaches paged
// into view. No button is ever narrower than its text (the user's design).
// Packed (the settings window's action row, layout_actions) the buttons keep their own widths (a button's hintWidth,
// never under its least) at the row's right end, the first at its left when firstAtLeft (Back); when those do not fit
// they take their least widths, and page when even those do not.
// The buttons are its children; each takes windowX: row.contentWindowX + x.
Item {
	id: row
	default property alias buttons: content.data
	required property real windowX
	required property real viewWidth
	property real spacing: 6
	property bool packed: false
	property bool firstAtLeft: false

	readonly property real controlHeadroom: 12
	// OverflowControls.arrow_width: round(32 at the button scale) and a headroom on both sides.
	readonly property real arrowFaceRoom: 32
	readonly property real arrowWidth: Theme.scaledButton(row.arrowFaceRoom) + 2 * row.controlHeadroom

	readonly property var shown: {
		const items = []
		for (let index = 0; index < content.children.length; ++index)
			if (content.children[index].visible && content.children[index].leastWidth !== undefined)
				items.push(content.children[index])
		return items
	}
	readonly property var leastWidths: row.shown.map(item => item.leastWidth ?? 0)
	// Equal shares on whole pixels (cellLeft / cellWidth).
	function shareLeft(index, count) {
		const share = (row.width - (count - 1) * row.spacing) / count
		return Math.round(index * (share + row.spacing))
	}
	function shareWidth(index, count) {
		const share = (row.width - (count - 1) * row.spacing) / count
		return Math.round(index * (share + row.spacing) + share) - row.shareLeft(index, count)
	}
	readonly property var hintWidths: row.shown.map(item => Math.max(item.leastWidth ?? 0, item.hintWidth ?? 0))
	// Widths one after another from x 0, the spacing between.
	function runExtents(widths) {
		const placed = []
		let x = 0
		for (const width of widths) {
			placed.push([x, x + width])
			x += width + row.spacing
		}
		return placed
	}
	function runWidth(widths) {
		return widths.reduce((sum, width) => sum + width, 0) + Math.max(0, widths.length - 1) * row.spacing
	}
	readonly property var packedExtents: {
		const widths = row.runWidth(row.hintWidths) <= row.width ? row.hintWidths : row.leastWidths
		const placed = row.runExtents(widths)
		const total = row.runWidth(widths)
		if (total > row.width)
			return placed
		// At the right end; the first at the left.
		const shift = row.width - total
		return placed.map((extent, index) => index === 0 && row.firstAtLeft ? extent
			: [extent[0] + shift, extent[1] + shift])
	}
	readonly property var extents: {
		const count = row.leastWidths.length
		if (count === 0)
			return []
		if (row.packed)
			return row.packedExtents
		const equal = row.leastWidths.every((least, index) => row.shareWidth(index, count) >= least)
		if (equal)
			return row.leastWidths.map((least, index) => [row.shareLeft(index, count),
				row.shareLeft(index, count) + row.shareWidth(index, count)])
		const leastTotal = row.leastWidths.reduce((sum, least) => sum + least, 0) + (count - 1) * row.spacing
		const extra = Math.max(0, row.width - leastTotal) / count
		const placed = []
		let x = 0
		for (let index = 0; index < count; ++index) {
			const right = Math.round(x + row.leastWidths[index] + extra)
			placed.push([Math.round(x), right])
			x = right + row.spacing
		}
		return placed
	}
	SnapPager {
		id: pager
		items: row.shown
	}
	// grow_widget on a row inside a row: every button in it springs up.
	function popUp() {
		for (const item of row.shown)
			if (typeof item.popUp === "function")
				item.popUp()
	}
	readonly property alias pager: pager
	function layout(animate) {
		pager.update(row.extents, row.width, row.arrowWidth, animate)
	}
	onExtentsChanged: {
		row.layout(false)
		row.place()
	}
	onWidthChanged: row.layout(false)
	Component.onCompleted: row.layout(false)

	// The page the buttons show through: from the left arrow to the page's end (or the right arrow) while paging.
	readonly property real viewportLeft: pager.paging ? pager.leftArrow : 0
	readonly property real viewportWidth: !pager.paging ? row.width
		: Math.max(1, Math.min(pager.pageWidth, row.width - pager.rightArrow - pager.leftArrow))
	readonly property real contentX: pager.paging ? -Math.round(pager.offset) - (row.extents.length > 0 ? row.extents[0][0] : 0) : 0
	readonly property real contentWindowX: row.windowX + row.viewportLeft + row.contentX

	// Placing the buttons on their extents.
	onShownChanged: Qt.callLater(row.place)
	function place() {
		const items = row.shown
		for (let index = 0; index < items.length && index < row.extents.length; ++index) {
			items[index].x = row.extents[index][0]
			items[index].width = row.extents[index][1] - row.extents[index][0]
		}
	}

	// reveal_focus: a button the keyboard focus reaches is paged into view.
	readonly property Item focusedItem: Window.activeFocusItem
	onFocusedItemChanged: {
		if (!pager.paging || row.focusedItem === null)
			return
		const index = row.shown.findIndex(item => row.isAncestor(item, row.focusedItem))
		if (index >= 0) {
			pager.reveal(index)
			row.layout(true)
		}
	}
	function isAncestor(ancestor, item) {
		for (let parent = item; parent !== null; parent = parent.parent)
			if (parent === ancestor)
				return true
		return false
	}

	Item {
		id: viewport
		x: row.viewportLeft
		width: row.viewportWidth
		height: row.height
		clip: pager.paging
		Item {
			id: content
			x: row.contentX
			height: row.height
		}
	}
	TabScrollButton {
		objectName: "scrollControlsLeft"
		direction: -1
		takesFocus: false
		x: 0
		width: row.arrowWidth
		height: row.height
		shown: pager.leftArrow > 0
		accessibleName: "Scroll controls left"
		windowX: row.windowX + x
		viewWidth: row.viewWidth
		onClicked: { pager.scroll(-1); row.layout(true) }
	}
	TabScrollButton {
		objectName: "scrollControlsRight"
		direction: 1
		takesFocus: false
		x: row.width - width
		width: row.arrowWidth
		height: row.height
		shown: pager.rightArrow > 0
		accessibleName: "Scroll controls right"
		windowX: row.windowX + x
		viewWidth: row.viewWidth
		onClicked: { pager.scroll(1); row.layout(true) }
	}
}
