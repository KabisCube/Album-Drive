import QtQuick

// One album's case: the same item wherever the case is (a grid cell, the open album, now playing, or in flight).
// Its holder sets windowX/windowY, where its top left is in the window: the depth of the case follows its place
// across the window, and the light is fixed to the window.
Item {
	id: albumCase
	required property string key
	required property string trayColor
	required property string artworkUrl
	required property var caseColors
	property real windowX: 0
	property real windowY: 0
	// What builds its shapes and lights it: the main window's (factory), or another window's own (the recap's).
	property var caseFactory: factory
	// The light's field and where the case is in it: the window's, unless the case is painted in a view of its own
	// (the recap's CaseView: case_finish.paint_case_finish lights the painter's device, the widget painted).
	property var lightFactory: albumCase.caseFactory
	property real lightX: albumCase.windowX
	property real lightY: albumCase.windowY
	property real angle: 0
	// Set by the case stage: the flight moving the case, and whether it is coming out of a folder name (fading in).
	property var flight: null
	property bool arrivingFromFolder: false
	// How far the case floats above the window, 0 to 1: an open album's case casts its shadow FLOATING_SHADOW away.
	property real floating: 0
	// False while the open album draws this case's shadow together with its booklet's (one shadow, never doubled).
	property bool ownShadow: true
	// How far the case is tinted toward dimColor, 0 to 1: a flying case going into or out of the grid while an open
	// album dims it (AlbumView's dimming) takes on the dimming step by step, so it never jumps when it lands or
	// lifts off. A case in a grid cell is dimmed with the grid instead.
	property real dimAmount: 0
	property color dimColor: Theme.panel
	// Room around the case's rect for what is drawn outside it while tinted: its depth, its shadow (also floating),
	// and the corners of a turned case. A quarter of its longer side covers a turn of up to 14 degrees.
	readonly property real tintMarginShare: 0.25
	readonly property real tintMargin: Math.max(albumCase.width, albumCase.height) * albumCase.tintMarginShare
		+ Theme.floatingShadowShift

	// The case's shapes, rebuilt once however many of the values they depend on change together: a flight moves,
	// grows and turns the case every frame, and a binding would rebuild them (and Qt Quick redo every shape) for each
	// value, which made flights stall. Only the horizontal place changes the shapes (themes.control_offset), with the
	// window's width (the depth follows the place across the window); a vertical move just shifts them, so y is left
	// out and scrolling never rebuilds a case. The case stage rebuilds them itself after setting each flight step;
	// otherwise they are rebuilt in Qt Quick's polish step, in the frame the change shows in.
	property var geometry: albumCase.caseFactory.emptyGeometry()
	readonly property var geometryInputs: [albumCase.trayColor, albumCase.windowX, albumCase.width, albumCase.height,
		albumCase.angle, albumCase.caseFactory.viewWidth, albumCase.caseFactory.viewHeight]
	property var builtInputs: []
	// Rebuilds the shapes now if anything they depend on changed.
	function updateGeometry() {
		const inputs = albumCase.geometryInputs
		if (inputs.every((input, index) => input === albumCase.builtInputs[index]))
			return
		albumCase.builtInputs = inputs
		albumCase.geometry = albumCase.caseFactory.geometry(albumCase.trayColor, albumCase.windowX, 0, albumCase.width, albumCase.height,
			albumCase.angle)
	}
	OncePerFrame {
		inputs: albumCase.geometryInputs
		onUpdate: albumCase.updateGeometry()
	}

	// The case is drawn in this, larger than the case's rect by the tint margin all round, so a tinted case's layer
	// holds all of it at its own size (a layer is the size of its item; one with a larger source rect would squeeze
	// the case into the case's rect).
	Item {
		id: tinted
		x: -albumCase.tintMargin
		y: -albumCase.tintMargin
		width: albumCase.width + 2 * albumCase.tintMargin
		height: albumCase.height + 2 * albumCase.tintMargin
		layer.enabled: albumCase.dimAmount > 0
		layer.effect: ShaderEffect {
			property color tint: albumCase.dimColor
			property real amount: albumCase.dimAmount
			fragmentShader: "qrc:/shaders/tint.frag.qsb"
		}


		CaseItem {
			x: albumCase.tintMargin
			y: albumCase.tintMargin
			geometry: albumCase.geometry
			caseColors: albumCase.caseColors
			segments: []
			scratchImage: albumCase.caseFactory.scratchUrl(albumCase.key)
			textureData: albumCase.caseFactory.texture(albumCase.trayColor, albumCase.artworkUrl)
			shellLayer: false
			caseFactory: albumCase.lightFactory
			lightOriginX: albumCase.lightX
			lightOriginY: albumCase.lightY
			shadowShift: Qt.point(Theme.floatingShadowX * albumCase.floating, Theme.floatingShadowY * albumCase.floating)
			shadowShown: albumCase.ownShadow
		}
	}
}
