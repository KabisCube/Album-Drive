import QtQuick

// themes.ChunkyBrand on the window frame: the app's name in raised lettering, its extrusion darker below the
// letters and its shadow under both. Drawn only inside its own rect, as the Python app's widget paints it.
Item {
	id: logo
	// Where the lettering's middle is, across this item (ChunkyBrand.lettering_center).
	required property real letteringCenter
	// The lettering: the app's name, or a page's title written the same way (the settings).
	property string name: "Album Drive"
	// Set instead of centring it: where the lettering's left edge goes, across this item (a page's title starts where
	// the app's name does, the user's design).
	property real letteringLeft: NaN
	// Set instead of centring it down: where the lettering's baseline goes, down this item (a page's title stands on
	// the app's name's line, the user's design; centring its own letters would drop it for its descenders).
	property real baselineY: NaN
	readonly property real shownBaseline: isNaN(logo.baselineY) ? logo.shapes.originY : logo.baselineY
	// Drawn only inside its own rect, as ChunkyBrand paints; a page's title draws whole.
	property bool clipped: true
	// lettering_pixmap: the extrusion is the lettering's colour this much darker.
	readonly property int extrusionDarkerPercent: 150

	readonly property var shapes: (controls.revision, controls.logo(logo.name, Theme.fontFamily, Theme.logoFontSize))
	readonly property rect bounds: logo.shapes.bounds
	// lettering_span: the top of the lettering, the bottom of its extrusion and of its shadow, in this item; and the
	// middle of background_rect, which the settings button lines up with.
	readonly property real letteringTop: logo.shownBaseline + logo.bounds.y
	readonly property real letteringBottom: logo.letteringTop + logo.bounds.height + logo.shapes.depth
	readonly property real shadowBottom: logo.letteringBottom + logo.shapes.shadowOffsetY
	readonly property real backgroundMiddle: logo.shapes.backgroundHeight / 2
	// Where the lettering's left edge is drawn, across this item.
	readonly property real inkLeft: isNaN(logo.letteringLeft) ? logo.letteringCenter - logo.bounds.width / 2
		: logo.letteringLeft
	clip: logo.clipped
	// Off the app's frame (the system's window frame): ChunkyBrand paints its own raised background, in the logo
	// background colour (brandLineColor, which follows the theme's background), rounded from 6.
	property bool raised: false
	property real windowX: 0
	property real viewWidth: 0
	readonly property int raisedRounding: 6
	readonly property int bodyDarkerPercent: 125
	readonly property var surface: (controls.revision, controls.raisedSurface(Qt.rect(0, 0, logo.width,
		logo.shapes.backgroundHeight), logo.windowX, logo.viewWidth, logo.raisedRounding))
	FilledPath {
		visible: logo.raised
		pathData: logo.surface.body
		fill: controls.darker(Theme.background, logo.bodyDarkerPercent)
	}
	FilledPath { visible: logo.raised; pathData: logo.surface.face; fill: Theme.background }

	Item {
		x: logo.inkLeft - logo.bounds.x
		y: logo.shownBaseline
		FilledPath { pathData: logo.shapes.shadow; fill: controls.shadowColor(Theme.background) }
		FilledPath { pathData: logo.shapes.body; fill: controls.darker(Theme.highlight, logo.extrusionDarkerPercent) }
		FilledPath { pathData: logo.shapes.face; fill: Theme.highlight }
	}
}
