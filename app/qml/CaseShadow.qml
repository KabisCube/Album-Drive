import QtQuick

// A flying case's shadow, drawn where the case's own would be (CaseItem's shadow): turned with the case, and moved
// across the window by how high it floats. The open album draws it in its shadow layer, together with the booklet's.
Item {
	id: caseShadow
	// The case, on the case stage (whose coordinates are the window's); null draws nothing.
	required property var albumCase
	required property color fill
	readonly property var geometry: caseShadow.albumCase !== null ? caseShadow.albumCase.geometry : null
	readonly property real angleRadians: caseShadow.geometry !== null ? caseShadow.geometry.angle * Math.PI / 180 : 0
	readonly property real floating: caseShadow.albumCase !== null ? caseShadow.albumCase.floating : 0
	readonly property point shift: Qt.point(Theme.floatingShadowX * caseShadow.floating,
		Theme.floatingShadowY * caseShadow.floating)
	x: caseShadow.albumCase !== null ? caseShadow.albumCase.x : 0
	y: caseShadow.albumCase !== null ? caseShadow.albumCase.y : 0
	width: caseShadow.geometry !== null ? caseShadow.geometry.width : 0
	height: caseShadow.geometry !== null ? caseShadow.geometry.height : 0
	// A case tinted toward the dimmed grid (AlbumCase.dimAmount) casts a shadow faded as much, as the grid's own
	// shadows are under the dimming.
	opacity: caseShadow.albumCase !== null ? caseShadow.albumCase.opacity * (1 - caseShadow.albumCase.dimAmount) : 0

	Item {
		width: caseShadow.width
		height: caseShadow.height
		rotation: caseShadow.geometry !== null ? caseShadow.geometry.angle : 0
		FilledPath {
			pathData: caseShadow.geometry !== null ? caseShadow.geometry.shadow : undefined
			fill: caseShadow.fill
			// The shift is across the window, so it is turned back by the case's angle inside the turned case.
			transform: Translate {
				x: caseShadow.shift.x * Math.cos(caseShadow.angleRadians) + caseShadow.shift.y * Math.sin(caseShadow.angleRadians)
				y: -caseShadow.shift.x * Math.sin(caseShadow.angleRadians) + caseShadow.shift.y * Math.cos(caseShadow.angleRadians)
			}
		}
	}
}
