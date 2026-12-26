import QtQuick

// snap_scroll.SnapPager: page scrolling for a row of buttons. Only whole buttons show; a page starts at one button and
// holds every following one that fits completely, and an arrow takes its width from the row only while there is
// somewhere to go on its side. Extents are [left, right] pairs in row coordinates. The row's place glides on a
// critically damped spring (SpringScroll: frequency 10, settled within 0.5 px and 4 px/s, steps of at most 50 ms).
Item {
	id: pager
	visible: false
	property var extents: []
	property real room: 0
	property real arrow: 0
	property int start: 0
	property int end: 0
	property real leftArrow: 0
	property real rightArrow: 0
	// The spring: where the row sits on screen, its scroll less the room the left arrow takes.
	property real springValue: 0
	property real springTarget: 0
	property real springVelocity: 0
	readonly property bool moving: spring.running
	readonly property real springFrequency: 10
	readonly property real settleDistance: 0.5
	readonly property real settleSpeed: 4
	readonly property real longestStep: 0.05
	// The row's buttons in the extents' order. OverflowControls.refresh's grow_widget: on a layout that isn't
	// animated (a resize), with the scroll at rest, the buttons now on the page that were not on screen before spring
	// up from flat (each item's popUp). Before is the page the row last rested on; nothing pops on the first layout
	// while its holder or window shows, as Python's on_screen is empty while the row is hidden.
	property var items: []
	property var restingItems: []
	readonly property var pageItems: pager.extents.length > 0 ? pager.items.slice(pager.start, pager.end) : pager.items
	readonly property bool holderShown: pager.parent !== null && pager.parent.visible && pager.Window.window !== null
		&& pager.Window.window.visible
	function popNewcomers(animate) {
		if (!pager.holderShown) {
			pager.restingItems = []
			return
		}
		if (pager.moving)
			return
		const page = pager.pageItems
		if (!animate && pager.restingItems.length > 0) {
			for (const item of page)
				if (!pager.restingItems.includes(item) && typeof item.popUp === "function")
					item.popUp()
		}
		pager.restingItems = page
	}
	onMovingChanged: if (!pager.moving && pager.holderShown) pager.restingItems = pager.pageItems

	// The scroll as drawn, counted from just right of the left arrow (as leftArrow - offset places it).
	readonly property real offset: pager.springValue + pager.leftArrow
	readonly property real target: pager.offsetOf(pager.start)
	// (Nothing while the extents and the page are being set one after the other.)
	readonly property real pageWidth: pager.end < 1 || pager.end > pager.extents.length || pager.start >= pager.end ? 0
		: pager.extents[pager.end - 1][1] - pager.extents[pager.start][0]
	readonly property bool paging: pager.leftArrow > 0 || pager.rightArrow > 0
	// The scroll of the last page (maximum).
	readonly property real maximum: pager.extents.length > 0 ? pager.offsetOf(pager.page(pager.extents.length - 1)[0]) : 0

	function runEnd(first, width) {
		let last = first + 1
		while (last < pager.extents.length && pager.extents[last][1] - pager.extents[first][0] <= width)
			++last
		return last
	}
	// page: [start, end, left arrow, right arrow] for a page starting at the given button.
	function page(first) {
		const count = pager.extents.length
		if (count === 0 || pager.extents[count - 1][1] - pager.extents[0][0] <= pager.room)
			return [0, count, 0, 0]
		first = Math.max(0, Math.min(first, count - 1))
		let left = first > 0 ? pager.arrow : 0
		const last = pager.runEnd(first, pager.room - left)
		if (last < count)
			return [first, pager.runEnd(first, pager.room - left - pager.arrow), left, pager.arrow]
		while (first > 0) {
			const margin = first > 1 ? pager.arrow : 0
			if (pager.extents[count - 1][1] - pager.extents[first - 1][0] > pager.room - margin)
				break
			--first
			left = margin
		}
		return [first, count, left, 0]
	}
	function offsetOf(first) {
		return pager.extents.length > 0 ? pager.extents[first][0] - pager.extents[0][0] : 0
	}
	function update(newExtents, newRoom, newArrow, animate) {
		pager.extents = newExtents
		pager.room = newRoom
		pager.arrow = newArrow
		const placed = pager.page(pager.start)
		pager.start = placed[0]
		pager.end = placed[1]
		pager.leftArrow = placed[2]
		pager.rightArrow = placed[3]
		// The arrow comes and goes at once, so springing the scroll alone would make every button hop sideways by the
		// arrow's width as it appears or leaves.
		const goal = pager.offsetOf(pager.start) - pager.leftArrow
		if (animate || spring.running)
			pager.glide(goal)
		else if (pager.springValue !== goal)
			pager.jump(goal)
		pager.popNewcomers(animate)
	}
	function scroll(direction) {
		if (direction > 0 && pager.rightArrow > 0)
			pager.start = pager.end
		else if (direction < 0 && pager.start > 0)
			pager.start = pager.pageEndingAt(pager.start)
		else
			return
		pager.update(pager.extents, pager.room, pager.arrow, true)
	}
	function reveal(index) {
		if (index < 0 || index >= pager.extents.length || (pager.start <= index && index < pager.end))
			return
		pager.start = index < pager.start ? index : pager.pageEndingAt(index + 1)
		pager.update(pager.extents, pager.room, pager.arrow, true)
	}
	function pageEndingAt(last) {
		const width = pager.room - 2 * pager.arrow
		let first = last - 1
		while (first > 0 && pager.extents[last - 1][1] - pager.extents[first - 1][0] <= width)
			--first
		return first
	}
	function reset() {
		pager.start = 0
		pager.update(pager.extents, pager.room, pager.arrow, false)
	}

	function jump(value) {
		spring.stop()
		pager.springTarget = value
		pager.springVelocity = 0
		pager.springValue = value
	}
	function glide(value) {
		pager.springTarget = value
		if (!spring.running)
			spring.start()
	}
	// SpringScroll.step with damping 1: the exact critically damped step over the elapsed time.
	FrameAnimation {
		id: spring
		running: false
		onTriggered: {
			const elapsed = Math.min(pager.longestStep, spring.frameTime)
			const frequency = pager.springFrequency
			let distance = pager.springValue - pager.springTarget
			const decay = Math.exp(-frequency * elapsed)
			const pull = pager.springVelocity + frequency * distance
			distance = (distance + pull * elapsed) * decay
			let velocity = (pager.springVelocity - frequency * pull * elapsed) * decay
			if (Math.abs(distance) < pager.settleDistance && Math.abs(velocity) < pager.settleSpeed) {
				spring.stop()
				distance = velocity = 0
			}
			pager.springVelocity = velocity
			pager.springValue = pager.springTarget + distance
		}
	}
}
