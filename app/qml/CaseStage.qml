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
	// Set by Main: the albums' area (window coordinates), and a layer behind the open album (its case and track
	// list) covering the window with its origin at the window's, as this stage's layers have.
	property rect albumsArea
	property Item behindOpenAlbum: null
	// How dim the grid is behind an open album now, and the colour it is dimmed toward (AlbumView's dimming).
	property real gridDimming: 0
	property real gridDimmingTarget: 0
	property color dimColor: Theme.panel

	// Where a flying case can be seen (window coordinates): the albums' area in the layer cut off there, otherwise
	// the window; the parent is read so a binding follows the case changing layers.
	function drawnArea(albumCase) {
		if (albumCase.parent === homeLayer)
			return stage.albumsArea
		if (stage.behindOpenAlbum !== null && albumCase.parent === stage.behindOpenAlbum)
			return Qt.rect(0, 0, stage.width, stage.behindOpenAlbum.parent.height)
		return Qt.rect(0, 0, stage.width, stage.height)
	}

	// Whether the case is in one of the flight layers (flying, or lifted to fly), not resting in a holder.
	function inFlight(albumCase) {
		const parent = albumCase.parent
		return parent === stage || parent === homeLayer
			|| (stage.behindOpenAlbum !== null && parent === stage.behindOpenAlbum)
	}

	// Cases flying from the open album to their grid cell (PlayerWindow.close_album's CaseFlight in library_pages):
	// clipped to the albums' area, so one never covers the transport bar and lands without a jump. Below the cases
	// flying into the open album.
	Item {
		id: homeClip
		x: stage.albumsArea.x
		y: stage.albumsArea.y
		width: stage.albumsArea.width
		height: stage.albumsArea.height
		clip: true
		Item {
			id: homeLayer
			x: -homeClip.x
			y: -homeClip.y
			width: stage.width
			height: stage.height
		}
	}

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
			// Tinted as the grid it leaves was dimmed when it lifted off, and toward the dimming the grid it lands in
			// is fading to (not how dim it is now: a closing album's case would darken on the way while the dimming
			// fades out, though it starts and lands undimmed), so it matches the grid at both ends.
			property real fromDim: 0
			property bool landsInGrid: false
			property var landed: function () {}
			// Where it lands, asked again each step, for a holder still moving (null: toRect).
			property var liveTarget: null
			property real progress: 0
			target: flight
			property: "progress"
			from: 0
			to: 1
			duration: Theme.caseDuration(Theme.caseFlightMs)
			onProgressChanged: {
				const amount = factory.ease("Glide", flight.progress)
				const albumCase = flight.albumCase
				const to = flight.liveTarget !== null ? flight.liveTarget() : flight.toRect
				albumCase.x = flight.fromRect.x + (to.x - flight.fromRect.x) * amount
				albumCase.y = flight.fromRect.y + (to.y - flight.fromRect.y) * amount
				albumCase.width = flight.fromRect.width + (to.width - flight.fromRect.width) * amount
				albumCase.height = flight.fromRect.height + (to.height - flight.fromRect.height) * amount
				albumCase.angle = flight.fromAngle + (flight.toAngle - flight.fromAngle) * amount
				// The shadow floats out as the case rises to the open album and settles as it leaves (CaseLayer.place
				// and CaseFlight's floating).
				albumCase.floating = flight.fromFloating + (flight.toFloating - flight.fromFloating) * amount
				const toDim = flight.landsInGrid ? stage.gridDimmingTarget : 0
				albumCase.dimAmount = flight.fromDim + (toDim - flight.fromDim) * amount
				albumCase.dimColor = stage.dimColor
				// CaseFlight.case_opacity: fading in over the first part, fading out over the last.
				const fadeSpan = 1 - stage.fadeStart
				const fadeIn = Math.min(1, amount / fadeSpan)
				const fadeOut = Math.max(0, amount - stage.fadeStart) / fadeSpan
				albumCase.opacity = (flight.fromOpacity + (1 - flight.fromOpacity) * fadeIn) * (1 + (flight.toOpacity - 1) * fadeOut)
				albumCase.updateGeometry()  // once for the whole step, not once per value set
			}
			onFinished: {
				flight.albumCase.dimAmount = 0  // in a grid cell it is dimmed with the grid
				flight.albumCase.flight = null
				flight.landed()
				flight.destroy()
			}
		}
	}

	// A new case. The stage owns every case (as its QObject parent), so a case outlives the grid cell that made it:
	// setting a case's parent to a holder changes only where it is drawn. A holder that is dropped destroys the case
	// it holds itself, except a grid cell, which parks it.
	function makeCase(properties) {
		return caseComponent.createObject(stage, properties)
	}

	// Cases of grid cells the grid let go of (out of its reach after a scroll or a resize), kept hidden for a while
	// so a cell coming back takes its case again instead of building a new one: a resize can drop and remake a whole
	// row of cells, and building a case takes milliseconds. At most this many, for this long after the last one was
	// parked, and none once another folder is shown (their covers stay loaded while they are kept).
	readonly property int parkedLimit: 24
	readonly property int parkedMs: 10000
	// By album key, oldest first.
	property var parkedCases: new Map()
	function parkCase(albumCase) {
		const earlier = stage.parkedCases.get(albumCase.key)
		if (earlier !== undefined && earlier !== albumCase)
			earlier.destroy()
		stage.parkedCases.delete(albumCase.key)
		albumCase.visible = false
		albumCase.parent = stage
		// Its place stops following the cell that is going away.
		albumCase.x = albumCase.x
		albumCase.y = albumCase.y
		albumCase.width = albumCase.width
		albumCase.height = albumCase.height
		albumCase.windowX = albumCase.windowX
		albumCase.windowY = albumCase.windowY
		stage.parkedCases.set(albumCase.key, albumCase)
		for (const [key, oldest] of stage.parkedCases) {
			if (stage.parkedCases.size <= stage.parkedLimit)
				break
			oldest.destroy()
			stage.parkedCases.delete(key)
		}
		parkedTimer.restart()
	}
	// A grid cell's case: the one parked for its album, or a new one. Its colours are bound here, not in the cell, so
	// the binding outlives the cell.
	function gridCase(properties) {
		const parked = stage.parkedCases.get(properties.key)
		if (parked === undefined)
			return stage.makeCase(Object.assign({caseColors: Qt.binding(() => stage.caseColors)}, properties))
		stage.parkedCases.delete(properties.key)
		parked.trayColor = properties.trayColor
		parked.artworkUrl = properties.artworkUrl
		parked.visible = true
		return parked
	}
	function dropParked() {
		for (const parked of stage.parkedCases.values())
			parked.destroy()
		stage.parkedCases.clear()
	}
	Timer {
		id: parkedTimer
		interval: stage.parkedMs
		onTriggered: stage.dropParked()
	}
	// A new ink or size for the handwritten sleeves: the cases out of the grid take their sleeve's new address.
	Connections {
		target: sleeves
		function onRestyled() {
			for (const key in stage.awayCases)
				stage.awayCases[key].artworkUrl = sleeves.restyledUrl(stage.awayCases[key].artworkUrl)
		}
	}
	Connections {
		target: albums
		function onModelReset() { stage.dropParked() }
		// Albums read again after a tag save: the cases out of the grid (now playing, the open album, in flight)
		// take the new cover and tray colour; the grid's cells get theirs from the model.
		function onAlbumsRefreshed(keys) {
			for (const key of keys) {
				const awayCase = stage.awayCases[key]
				if (awayCase === undefined)
					continue
				const refreshed = albums.refreshedAlbum(key)
				awayCase.trayColor = refreshed.trayColor
				awayCase.artworkUrl = refreshed.artworkUrl
			}
		}
	}

	function windowRectOf(item) {
		const corner = item.mapToItem(null, 0, 0)
		return Qt.rect(corner.x, corner.y, item.width, item.height)
	}

	// Moves a case into this layer (or another of the flight layers, all with the window's origin) without moving
	// it on screen.
	function lift(albumCase, layer) {
		const into = layer ?? stage
		if (albumCase.parent === into)
			return
		if (stage.inFlight(albumCase)) {
			albumCase.parent = into
			return
		}
		const place = stage.windowRectOf(albumCase)
		albumCase.parent = into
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
				// Out of the grid it is drawn over the dimming, so it starts tinted as dim as the grid is.
				albumCase.dimAmount = stage.gridDimming
				albumCase.dimColor = stage.dimColor
				// It starts in the albums' area, cut off as its cell was (a cell half under the transport bar).
				stage.awayCases[album.key] = albumCase
				stage.awayRevision += 1
				stage.lift(albumCase, homeLayer)
				return albumCase
			} else {
				const start = stage.folderTarget(album.key, Theme.caseAspect)
				if (start === null)
					return null
				const parked = stage.parkedCases.get(album.key)
				if (parked !== undefined) {
					parked.destroy()
					stage.parkedCases.delete(album.key)
				}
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
		// A case already flying stays in its layer; one resting in the open album or now playing comes up here.
		if (!stage.inFlight(albumCase))
			stage.lift(albumCase)
		return albumCase
	}

	// The album's case made where holder keeps it (AlbumPresentation.reveal with no origin: an album neither in the
	// grid nor in now playing appears in its place), as one away from the grid.
	function caseInPlace(album, holder) {
		const place = stage.windowRectOf(holder.slot)
		const albumCase = stage.makeCase({
			key: album.key, trayColor: album.trayColor, artworkUrl: album.artworkUrl,
			caseColors: Qt.binding(() => stage.caseColors), floating: holder.caseFloating ?? 0,
			x: place.x, y: place.y, width: place.width, height: place.height
		})
		stage.awayCases[album.key] = albumCase
		stage.awayRevision += 1
		return albumCase
	}

	// Flies the case to target (window coordinates) at angle, floating as high as toFloating there; landed() runs
	// when it arrives.
	function fly(albumCase, target, angle, landed, fadeOut, toFloating, landsInGrid, liveTarget) {
		const arriving = albumCase.arrivingFromFolder === true
		albumCase.arrivingFromFolder = false
		albumCase.flight = flightComponent.createObject(stage, {
			albumCase: albumCase,
			fromRect: Qt.rect(albumCase.x, albumCase.y, albumCase.width, albumCase.height),
			toRect: target, fromAngle: albumCase.angle, toAngle: angle,
			fromOpacity: arriving ? 0 : albumCase.opacity, toOpacity: fadeOut ? 0 : 1,
			fromFloating: albumCase.floating, toFloating: toFloating ?? 0,
			fromDim: albumCase.dimAmount, landsInGrid: landsInGrid === true,
			landed: landed, liveTarget: liveTarget ?? null
		})
		albumCase.flight.start()
	}

	// Sends the case back to the grid: to its cell if it is on screen, else into the folder name, where it ends.
	// One leaving now playing goes behind the open album (CaseFlight.behind, open_album_rects); one leaving the open
	// album flies to its cell inside the albums' area.
	function sendHome(albumCase, behindOpenAlbum) {
		const behind = behindOpenAlbum === true && stage.behindOpenAlbum !== null
		const cell = stage.gridCell(albumCase.key)
		if (cell !== null && cell.onScreen) {
			stage.lift(albumCase, behind ? stage.behindOpenAlbum : homeLayer)
			const target = cell.caseWindowRect()
			stage.fly(albumCase, target, 0, function () {
				const landedCell = stage.gridCell(albumCase.key)
				delete stage.awayCases[albumCase.key]
				stage.awayRevision += 1
				if (landedCell !== null)
					landedCell.adoptCase(albumCase)
				else
					albumCase.destroy()
			}, false, 0, true)
			return
		}
		stage.lift(albumCase, behind ? stage.behindOpenAlbum : stage)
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

	// Now playing taking or giving up the playing album's case with no flight (album_away_provider: the grid draws
	// the playing album in its cell whenever now playing cannot show it, and stops when it can).
	// The case resting in a holder goes into its grid cell at once; a flying one goes on to where it was sent.
	function returnAtOnce(key) {
		const albumCase = stage.awayCases[key]
		if (albumCase === undefined || stage.inFlight(albumCase))
			return
		delete stage.awayCases[key]
		stage.awayRevision += 1
		const cell = stage.gridCell(key)
		if (cell !== null)
			cell.adoptCase(albumCase)
		else
			albumCase.destroy()
	}
	// The album's case into holder at once: its grid cell's, or one made in holder's place.
	function placeAtOnce(album, holder) {
		if (stage.awayCases[album.key] !== undefined)
			return
		const cell = stage.gridCell(album.key)
		const released = cell !== null ? cell.releaseCase() : null
		let albumCase = released
		if (albumCase === null) {
			albumCase = stage.caseInPlace(album, holder)
		} else {
			stage.awayCases[album.key] = albumCase
			stage.awayRevision += 1
		}
		holder.adoptCase(albumCase)
	}

	// The layers a case can be sent in (sendTo): over everything, behind the open album, or the one it is in.
	readonly property string overEverything: "over"
	readonly property string behindTheOpenAlbum: "behind"
	readonly property string layerItIsIn: "kept"

	// Flies the case into a holder (the open album or now playing), which takes it when it arrives, in the layer
	// named (one of the three above). From the grid to now playing it goes behind the open album; from the open
	// album to now playing over everything (PlayerWindow.close_album's flight on the window); to the open album in
	// the layer it is in, so a case lifted out of a half hidden cell stays cut off as the cell was.
	// A holder that is still moving (the compact album page sliding in) tells how far it still has to go, in the
	// window (restingShift(), asked each step: its slot's place depends on where it is, as a case's lean does), so the
	// case flies straight to where it will rest, and whenSettled(take) holds the case there until it has settled.
	function sendTo(albumCase, holder, layerName, restingShift, whenSettled) {
		if (layerName === stage.behindTheOpenAlbum && stage.behindOpenAlbum !== null)
			stage.lift(albumCase, stage.behindOpenAlbum)
		else if (layerName === stage.overEverything)
			stage.lift(albumCase, stage)
		const restingPlace = restingShift === undefined ? null : function () {
			const place = stage.windowRectOf(holder.slot)
			const shift = restingShift()
			return Qt.rect(place.x + shift.x, place.y + shift.y, place.width, place.height)
		}
		const take = function () { holder.adoptCase(albumCase) }
		stage.fly(albumCase, restingPlace !== null ? restingPlace() : stage.windowRectOf(holder.slot), 0, function () {
			if (whenSettled)
				whenSettled(take)
			else
				take()
		}, false, holder.caseFloating ?? 0, false, restingPlace)
	}
}
