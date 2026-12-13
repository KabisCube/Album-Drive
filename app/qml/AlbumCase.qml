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
	property real angle: 0
	// Set by the case stage: the flight moving the case, and whether it is coming out of a folder name (fading in).
	property var flight: null
	property bool arrivingFromFolder: false
	// How far the case floats above the window, 0 to 1: an open album's case casts its shadow FLOATING_SHADOW away.
	property real floating: 0
	// False while the open album draws this case's shadow together with its booklet's (one shadow, never doubled).
	property bool ownShadow: true

	// The case's shapes, rebuilt once however many of the values they depend on change together: a flight moves,
	// grows and turns the case every frame, and a binding would rebuild them (and Qt Quick redo every shape) for each
	// value, which made flights stall. Only the horizontal place changes the shapes (themes.control_offset); a vertical
	// move just shifts them, so y is left out and scrolling never rebuilds a case.
	property var geometry: factory.emptyGeometry()
	property bool geometryOutdated: true
	function outdateGeometry() {
		if (albumCase.geometryOutdated)
			return
		albumCase.geometryOutdated = true
		Qt.callLater(albumCase.updateGeometry)
	}
	// Rebuilds the shapes now if anything changed; the case stage calls it after setting each flight step.
	function updateGeometry() {
		if (!albumCase.geometryOutdated)
			return
		albumCase.geometryOutdated = false
		albumCase.geometry = factory.geometry(albumCase.trayColor, albumCase.windowX, 0, albumCase.width, albumCase.height,
			albumCase.angle)
	}
	onWindowXChanged: albumCase.outdateGeometry()
	onWidthChanged: albumCase.outdateGeometry()
	onHeightChanged: albumCase.outdateGeometry()
	onAngleChanged: albumCase.outdateGeometry()
	onTrayColorChanged: albumCase.outdateGeometry()
	Component.onCompleted: albumCase.updateGeometry()

	CaseItem {
		geometry: albumCase.geometry
		caseColors: albumCase.caseColors
		segments: []
		scratchImage: factory.scratchUrl(albumCase.key)
		textureData: factory.texture(albumCase.trayColor, albumCase.artworkUrl)
		shellLayer: false
		lightOriginX: albumCase.windowX
		lightOriginY: albumCase.windowY
		shadowShift: Qt.point(Theme.floatingShadowX * albumCase.floating, Theme.floatingShadowY * albumCase.floating)
		shadowShown: albumCase.ownShadow
	}
}
