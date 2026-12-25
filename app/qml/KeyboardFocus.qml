pragma Singleton
import QtQuick

// Keyboard focus, which the Python app leaves to Qt's widgets: Tab and Backtab move it along the focus chain (the
// controls with activeFocusOnTab, in the order they are made), and the control holding it shows so with an underline
// under its text or icon (FocusUnderline; Python's ThemedButton.keyboard_focus: focus that came by Tab, Backtab or a
// shortcut). A press with the pointer gives a control the focus without the underline (mousePressEvent clears
// keyboard_focus). The rewrite moves the focus itself rather than leaving it to Qt Quick, which does not say why an
// item has the focus.
QtObject {
	id: keyboardFocus
	// True while the focus last came by key; a press with the pointer on a control clears it.
	property bool byKeys: false
	// The page over the window while one is open (the settings, FramedPage): Tab and Backtab stay inside it, as they
	// stayed inside Python's settings dialog. A window of its own opened over it (a picker) is not held by it.
	property Item trap: null
	// A walk round the chain stops after this many items, in case it never comes back to where it started.
	readonly property int longestWalk: 10000
	// The focus moved by key to item: a scrolled view holding it brings it into sight.
	signal moved(Item item)

	// Whether item is the control that shows the keyboard focus.
	function shows(item) {
		return keyboardFocus.byKeys && item.activeFocus
	}
	function inside(outer, item) {
		for (let ancestor = item; ancestor !== null; ancestor = ancestor.parent)
			if (ancestor === outer)
				return true
		return false
	}
	// The item's topmost ancestor: its window's content item, so two items share a window when they share it.
	function topmost(item) {
		let top = item
		while (top.parent !== null)
			top = top.parent
		return top
	}
	// Whether the trap holds item's window, and item is outside it.
	function trapped(item) {
		return keyboardFocus.trap !== null && keyboardFocus.topmost(keyboardFocus.trap) === keyboardFocus.topmost(item)
			&& !keyboardFocus.inside(keyboardFocus.trap, item)
	}
	// Tab (forward) or Backtab from item: the next control along the chain that is not kept out by the trap, if there
	// is one.
	function move(item, forward) {
		let next = item
		for (let step = 0; step < keyboardFocus.longestWalk; ++step) {
			next = next.nextItemInFocusChain(forward)
			if (next === null || next === item)
				return
			if (!keyboardFocus.trapped(next)) {
				keyboardFocus.byKeys = true
				next.forceActiveFocus(forward ? Qt.TabFocusReason : Qt.BacktabFocusReason)
				keyboardFocus.moved(next)
				return
			}
		}
	}
	// A press with the pointer on item, which takes the focus (Qt.StrongFocus) without the underline.
	function press(item) {
		keyboardFocus.byKeys = false
		item.forceActiveFocus(Qt.MouseFocusReason)
	}
	// The arrows between controls (the user's design, 2026-12-19; the Python app has none): an arrow a control has no
	// use for (or one at the edge of a list or the grid) moves the focus to the nearest stop of the focus chain that
	// way. A stop lined up with the focused part (its range across overlapping) comes first, then the nearest along;
	// between equals, the one whose left (or top) edge lines up best, so Down from the file browser goes to the play
	// button under its left edge. Left and Right go only to a stop lined up; Up and Down to one within 45 degrees,
	// else to the nearest wholly that way. Inside a page or menu over the window (trap) only its own stops count
	// (stopsBeside), and Left and Right fall back too. The right-click menu steps its rows itself (ContextMenu).
	// sourceRect: the focused part (a row, an album), in the item's coordinates; the whole item when left out.
	readonly property real crossWeight: 2
	function arrowStep(event) {
		const modifiers = Qt.ShiftModifier | Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier
		if (event.modifiers & modifiers)
			return null
		switch (event.key) {
		case Qt.Key_Left: return Qt.point(-1, 0)
		case Qt.Key_Right: return Qt.point(1, 0)
		case Qt.Key_Up: return Qt.point(0, -1)
		case Qt.Key_Down: return Qt.point(0, 1)
		}
		return null
	}
	function isArrow(event) { return keyboardFocus.arrowStep(event) !== null }
	function shownOnScreen(item) {
		for (let ancestor = item; ancestor !== null; ancestor = ancestor.parent)
			if (!ancestor.visible || ancestor.opacity === 0)
				return false
		return item.enabled
	}
	// The stops of the focus chain other than item (in its window, outside no trap).
	function stopsBeside(item) {
		const stops = []
		let next = item
		for (let step = 0; step < keyboardFocus.longestWalk; ++step) {
			next = next.nextItemInFocusChain(true)
			if (next === null || next === item)
				break
			if (keyboardFocus.topmost(next) === keyboardFocus.topmost(item) && !keyboardFocus.trapped(next)
					&& keyboardFocus.shownOnScreen(next))
				stops.push(next)
		}
		return stops
	}
	// How far apart two ranges are (0 when they overlap).
	function rangeGap(start, length, otherStart, otherLength) {
		return Math.max(0, otherStart - (start + length), start - (otherStart + otherLength))
	}
	function toward(item, event, sourceRect) {
		const step = keyboardFocus.arrowStep(event)
		if (step === null)
			return false
		// Inside a page over the window (the settings) its column of tabs sits beside its rows, so Left and Right may
		// fall back as Up and Down do; in the window, where the bands are rows, they may not.
		const inPage = keyboardFocus.trap !== null
		const part = sourceRect ?? Qt.rect(0, 0, item.width, item.height)
		const source = item.mapToItem(null, part.x, part.y, part.width, part.height)
		// Left and Right line stops up by their faces where they have one (arrowFace: a button's item reaches past its
		// face, into its headroom and shadow, which would line it up with the file browser just above it).
		const faceOf = (control, whole) => {
			const face = control.arrowFace
			return face === undefined ? whole : control.mapToItem(null, face.x, face.y, face.width, face.height)
		}
		const sourceFace = (sourceRect ?? null) === null ? faceOf(item, source) : source
		const across = step.x !== 0
		let best = null
		let bestScore = null
		// Up and Down's fallback, when nothing is lined up or within 45 degrees: the nearest stop wholly that way (the
		// user's choice: with nothing playing, the greyed out media buttons take no focus and Down from the file
		// browser goes to the volume slider). Left and Right have none: they stay in their band of the window.
		let fallback = null
		let fallbackScore = Infinity
		for (const stop of keyboardFocus.stopsBeside(item)) {
			const rect = stop.mapToItem(null, 0, 0, stop.width, stop.height)
			// That way: the stop's middle is beyond the source's edge that way (a control's item reaches past its face,
			// into its headroom and shadow, so its edge may overlap the source's a little). The gap along the arrow
			// between the edges, 0 where they overlap.
			const middleX = rect.x + rect.width / 2
			const middleY = rect.y + rect.height / 2
			const beyond = step.x > 0 ? middleX > source.x + source.width : step.x < 0 ? middleX < source.x
				: step.y > 0 ? middleY > source.y + source.height : middleY < source.y
			if (!beyond)
				continue
			const along = Math.max(0, step.x > 0 ? rect.x - (source.x + source.width)
				: step.x < 0 ? source.x - (rect.x + rect.width)
				: step.y > 0 ? rect.y - (source.y + source.height)
				: source.y - (rect.y + rect.height))
			const stopFace = faceOf(stop, rect)
			const crossGap = across ? keyboardFocus.rangeGap(sourceFace.y, sourceFace.height, stopFace.y, stopFace.height)
				: keyboardFocus.rangeGap(source.x, source.width, rect.x, rect.width)
			// Left and Right go only to a stop lined up with the source (its band of the window: Right from the grid's
			// top right album does not drop to the volume slider, nor Left from the volume slider rise to the file
			// browser). Up and Down take one not lined up within 45 degrees of the arrow (no further across than along).
			if (crossGap > (across ? 0 : along)) {
				const wholly = step.y > 0 ? rect.y >= source.y + source.height
					: step.y < 0 ? rect.y + rect.height <= source.y
					: inPage && (step.x > 0 ? rect.x >= source.x + source.width : rect.x + rect.width <= source.x)
				const distance = along + keyboardFocus.crossWeight * crossGap
				if (wholly && distance < fallbackScore) {
					fallback = stop
					fallbackScore = distance
				}
				continue
			}
			const alignment = across ? Math.abs(rect.y - source.y) : Math.abs(rect.x - source.x)
			const score = [crossGap > 0 ? 1 : 0, along + keyboardFocus.crossWeight * crossGap, alignment]
			const better = bestScore === null || score[0] < bestScore[0]
				|| (score[0] === bestScore[0] && (score[1] < bestScore[1]
					|| (score[1] === bestScore[1] && score[2] < bestScore[2])))
			if (better) {
				best = stop
				bestScore = score
			}
		}
		if (best === null)
			best = fallback
		if (best === null)
			return false
		event.accepted = true
		keyboardFocus.byKeys = true
		best.forceActiveFocus(Qt.OtherFocusReason)
		keyboardFocus.moved(best)
		return true
	}
	// What every control (and the window's holder of last resort) does with Tab and Backtab. Backtab comes as
	// Key_Backtab, with Shift held.
	function handleTab(item, event) {
		if (event.key !== Qt.Key_Tab && event.key !== Qt.Key_Backtab)
			return
		event.accepted = true
		keyboardFocus.move(item, event.key === Qt.Key_Tab && !(event.modifiers & Qt.ShiftModifier))
	}
}
