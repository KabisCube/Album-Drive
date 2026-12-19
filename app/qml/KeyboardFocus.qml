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
	// What every control (and the window's holder of last resort) does with Tab and Backtab. Backtab comes as
	// Key_Backtab, with Shift held.
	function handleTab(item, event) {
		if (event.key !== Qt.Key_Tab && event.key !== Qt.Key_Backtab)
			return
		event.accepted = true
		keyboardFocus.move(item, event.key === Qt.Key_Tab && !(event.modifiers & Qt.ShiftModifier))
	}
}
