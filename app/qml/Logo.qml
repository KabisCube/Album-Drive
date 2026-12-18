import QtQuick

// themes.ChunkyBrand on the window frame: the app's name in raised lettering, its extrusion darker below the
// letters and its shadow under both. Drawn only inside its own rect, as the Python app's widget paints it.
Item {
	id: logo
	// Where the lettering's middle is, across this item (ChunkyBrand.lettering_center).
	required property real letteringCenter
	// The lettering: the app's name, or a page's title written the same way (the settings).
	property string name: "Album Drive"
	// lettering_pixmap: the extrusion is the lettering's colour this much darker.
	readonly property int extrusionDarkerPercent: 150

	readonly property var shapes: (controls.revision, controls.logo(logo.name, Theme.fontFamily, Theme.logoFontSize))
	readonly property rect bounds: logo.shapes.bounds
	// lettering_span: the top of the lettering, the bottom of its extrusion and of its shadow, in this item; and the
	// middle of background_rect, which the settings button lines up with.
	readonly property real letteringTop: logo.shapes.originY + logo.bounds.y
	readonly property real letteringBottom: logo.letteringTop + logo.bounds.height + logo.shapes.depth
	readonly property real shadowBottom: logo.letteringBottom + logo.shapes.shadowOffsetY
	readonly property real backgroundMiddle: logo.shapes.backgroundHeight / 2
	clip: true

	Item {
		x: logo.letteringCenter - (logo.bounds.x + logo.bounds.width / 2)
		y: logo.shapes.originY
		FilledPath { pathData: logo.shapes.shadow; fill: controls.shadowColor(Theme.background) }
		FilledPath { pathData: logo.shapes.body; fill: controls.darker(Theme.highlight, logo.extrusionDarkerPercent) }
		FilledPath { pathData: logo.shapes.face; fill: Theme.highlight }
	}
}
