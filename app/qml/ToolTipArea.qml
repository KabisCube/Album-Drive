import QtQuick

// A control's tooltip (QWidget.setToolTip). Its HoverHandler goes onto the control (target) itself: hover reaches an
// item's handlers and then only its ancestors, never the siblings under it (QQuickDeliveryAgent's hover delivery), so
// a handler laid over the control would take the control's own hover away. On the control it watches the pointer
// beside the control's own handlers, and a disabled control still shows its tooltip (HoverHandler.enabled: hover
// goes on reaching a disabled parent, for tooltips), as the settings' "Set by dynamic theming". No text: no tooltip.
Item {
	id: area
	property Item target: null
	property string text: ""
	readonly property bool shown: area.target !== null && area.target.visible

	HoverHandler {
		id: hover
		// Never left without an item: a handler with no parent item is no longer owned by anything.
		parent: area.target !== null ? area.target : area
		// Entering counts as a move (the point may change before hovered does, or not at all).
		onPointChanged: area.pointerMoved()
		onHoveredChanged: {
			if (hover.hovered)
				area.pointerMoved()
			else
				ToolTips.left(area)
		}
	}
	function pointerMoved() {
		if (hover.hovered && area.shown && area.text !== "")
			ToolTips.moved(area, area.target.mapToItem(null, hover.point.position.x, hover.point.position.y))
	}
	onShownChanged: if (!area.shown) ToolTips.left(area)
	onTargetChanged: ToolTips.left(area)
	Component.onDestruction: ToolTips.left(area)
}
