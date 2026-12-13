import QtQuick

// The layer over the whole window that a case moves through. A case at rest belongs to a holder: a grid cell, the
// open album or now playing. To travel it is moved into this layer at the same place on screen, flies to its new
// place and is handed to the holder there; it is the same item all the way, never a copy or a picture of one.
//
// Where a case goes when its album leaves the open album or now playing (the Python app's rules,
// PlayerWindow.grid_case_placement and folder_name_target): its own cell, when the folder it is in is shown and the
// cell is on screen; otherwise the album folder's name in the file browser, shrinking into it and fading out; and if
// that row is scrolled away, the top or bottom edge of the file browser. A case coming in starts at the same places.
Item {
	id: stage
	required property var caseColors
	// Set by Main: gridCell(key) gives the grid cell showing that album, or null; folderTarget(key, aspect) gives the
	// rect of the album folder's name in the file browser (or its edge), in window coordinates.
	property var gridCell: function (key) { return null }
	property var folderTarget: function (key, aspect) { return null }

	// Cases away from their grid cell (open, in now playing, or flying), by album key.
	property var awayCases: ({})
	property int awayRevision: 0

	// open_case.FLIGHT_FADE_START: a case flying into a folder name starts fading at this share of the flight.
	readonly property real fadeStart: 0.6

	function isAway(key) {
		stage.awayRevision  // a dependency, so bindings follow the cases leaving and coming back
		return stage.awayCases[key] !== undefined
	}

	Component {
		id: caseComponent
		AlbumCase {}
	}

	Component {
		id: flightComponent
		NumberAnimation {
			id: flight
			property var albumCase
			property rect fromRect
			property rect toRect
			property real fromAngle
			property real toAngle
			property real fromOpacity: 1
			property real toOpacity: 1
			property real fromFloating: 0
			property real toFloating: 0
			property var landed: function () {}
			property real progress: 0
			target: flight
			property: "progress"
			from: 0
			to: 1
			duration: Theme.caseFlightMs
			onProgressChanged: {
				const amount = factory.ease("Glide", flight.progress)
				const albumCase = flight.albumCase
				albumCase.x = flight.fromRect.x + (flight.toRect.x - flight.fromRect.x) * amount
				albumCase.y = flight.fromRect.y + (flight.toRect.y - flight.fromRect.y) * amount
				albumCase.width = flight.fromRect.width + (flight.toRect.width - flight.fromRect.width) * amount
				albumCase.height = flight.fromRect.height + (flight.toRect.height - flight.fromRect.height) * amount
				albumCase.angle = flight.fromAngle + (flight.toAngle - flight.fromAngle) * amount
				// The shadow floats out as the case rises to the open album and settles as it leaves (CaseLayer.place
				// and CaseFlight's floating).
				albumCase.floating = flight.fromFloating + (flight.toFloating - flight.fromFloating) * amount
				// CaseFlight.case_opacity: fading in over the first part, fading out over the last.
				const fadeSpan = 1 - stage.fadeStart
				const fadeIn = Math.min(1, amount / fadeSpan)
				const fadeOut = Math.max(0, amount - stage.fadeStart) / fadeSpan
				albumCase.opacity = (flight.fromOpacity + (1 - flight.fromOpacity) * fadeIn) * (1 + (flight.toOpacity - 1) * fadeOut)
				albumCase.updateGeometry()  // once for the whole step, not once per value set
			}
			onFinished: {
				flight.albumCase.flight = null
				flight.landed()
				flight.destroy()
			}
		}
	}

	// A new case. The stage owns every case (as its QObject parent), so a case outlives the grid cell that made it:
	// setting a case's parent to a holder changes only where it is drawn. A holder that is dropped destroys the case
	// it holds itself.
	function makeCase(properties) {
		return caseComponent.createObject(stage, properties)
	}

	function windowRectOf(item) {
		const corner = item.mapToItem(null, 0, 0)
		return Qt.rect(corner.x, corner.y, item.width, item.height)
	}

	// Moves a case into this layer without moving it on screen.
	function lift(albumCase) {
		if (albumCase.parent === stage)
			return
		const place = stage.windowRectOf(albumCase)
		albumCase.parent = stage
		albumCase.ownShadow = true
		albumCase.x = place.x
		albumCase.y = place.y
		albumCase.width = place.width
		albumCase.height = place.height
		albumCase.windowX = Qt.binding(() => albumCase.x)
		albumCase.windowY = Qt.binding(() => albumCase.y)
	}

	// The album's case, ready to fly from where it is now. One that is nowhere on screen comes out of the folder name.
	function takeCase(album) {
		let albumCase = stage.awayCases[album.key]
		if (albumCase === undefined) {
			const cell = stage.gridCell(album.key)
			if (cell !== null && cell.albumCase !== null) {
				albumCase = cell.releaseCase()
			} else {
				const start = stage.folderTarget(album.key, Theme.caseAspect)
				if (start === null)
					return null
				albumCase = stage.makeCase({
					key: album.key, trayColor: album.trayColor, artworkUrl: album.artworkUrl,
					caseColors: Qt.binding(() => stage.caseColors),
					x: start.x, y: start.y, width: start.width, height: start.height, opacity: 0
				})
				albumCase.arrivingFromFolder = true
			}
			stage.awayCases[album.key] = albumCase
			stage.awayRevision += 1
		}
		if (albumCase.flight)
			albumCase.flight.stop()  // a new flight starts where the case is now
		stage.lift(albumCase)
		return albumCase
	}

	// Flies the case to target (window coordinates) at angle, floating as high as toFloating there; landed() runs
	// when it arrives.
	function fly(albumCase, target, angle, landed, fadeOut, toFloating) {
		const arriving = albumCase.arrivingFromFolder === true
		albumCase.arrivingFromFolder = false
		albumCase.flight = flightComponent.createObject(stage, {
			albumCase: albumCase,
			fromRect: Qt.rect(albumCase.x, albumCase.y, albumCase.width, albumCase.height),
			toRect: target, fromAngle: albumCase.angle, toAngle: angle,
			fromOpacity: arriving ? 0 : albumCase.opacity, toOpacity: fadeOut ? 0 : 1,
			fromFloating: albumCase.floating, toFloating: toFloating ?? 0,
			landed: landed
		})
		albumCase.flight.start()
	}

	// Sends the case back to the grid: to its cell if it is on screen, else into the folder name, where it ends.
	function sendHome(albumCase) {
		const cell = stage.gridCell(albumCase.key)
		if (cell !== null && cell.onScreen) {
			const target = cell.caseWindowRect()
			stage.fly(albumCase, target, 0, function () {
				const landedCell = stage.gridCell(albumCase.key)
				delete stage.awayCases[albumCase.key]
				stage.awayRevision += 1
				if (landedCell !== null)
					landedCell.adoptCase(albumCase)
				else
					albumCase.destroy()
			}, false)
			return
		}
		const target = stage.folderTarget(albumCase.key, Theme.caseAspect)
		if (target === null) {
			delete stage.awayCases[albumCase.key]
			stage.awayRevision += 1
			albumCase.destroy()
			return
		}
		stage.fly(albumCase, target, 0, function () {
			delete stage.awayCases[albumCase.key]
			stage.awayRevision += 1
			albumCase.destroy()
		}, true)
	}

	// Flies the case into a holder (the open album or now playing), which takes it when it arrives.
	function sendTo(albumCase, holder) {
		stage.fly(albumCase, stage.windowRectOf(holder.slot), 0, function () { holder.adoptCase(albumCase) }, false,
			holder.caseFloating ?? 0)
	}
}
