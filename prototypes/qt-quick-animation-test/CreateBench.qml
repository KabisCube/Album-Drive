import QtQuick

// The "create" scene: how long creating one case, or one part of a case, takes on the GUI thread.
// Each timer tick creates one object synchronously (as GridView does for a delegate it needs at once), times
// the createObject call on the meter's clock, and destroys the object from the tick before. Each part goes
// through every album twice: a cold pass, then a warm pass with the albums' images and textures cached.
// Only creation is timed; the scene graph work the new item causes later in the frame is not included.
Item {
	id: bench
	required property var caseColors
	required property real caseWidth
	required property real caseHeight
	signal finished()

	readonly property int passes: 2
	readonly property var parts: ["geometry", "case", "texture", "shape", "scratchImage", "artwork"]
	property int partIndex: 0
	property int step: 0
	property var current: null
	property var durations: []

	function start() {
		bench.partIndex = 0
		bench.step = 0
		bench.durations = []
		tick.start()
	}
	function stop() {
		tick.stop()
		if (bench.current)
			bench.current.destroy()
		bench.current = null
	}

	function geometryFor(album) {
		return factory.geometry(album, 0, 0, bench.caseWidth, bench.caseHeight, 0)
	}
	function create(part, album) {
		switch (part) {
		case "geometry":
			bench.geometryFor(album)
			return null
		case "case":
			return caseComponent.createObject(bench, {geometry: bench.geometryFor(album), caseColors: bench.caseColors,
				segments: [], scratchImage: "image://scratches/" + album, textureData: factory.texture(album), shellLayer: false})
		case "texture":
			return textureComponent.createObject(bench, {textureData: factory.texture(album), useLayer: false})
		case "shape":
			return shapeComponent.createObject(bench, {pathData: bench.geometryFor(album).body})
		case "scratchImage":
			return imageComponent.createObject(bench, {source: "image://scratches/" + album})
		case "artwork": {
			const texture = factory.texture(album)
			return imageComponent.createObject(bench, {source: texture.artwork, width: texture.artworkRect.width,
				height: texture.artworkRect.height, sourceSize: Qt.size(texture.artworkRect.width, texture.artworkRect.height)})
		}
		}
		return null
	}
	function report(part, values) {
		const half = values.length / bench.passes
		const describe = list => {
			const sorted = list.slice().sort((a, b) => a - b)
			const mean = list.reduce((sum, value) => sum + value, 0) / list.length
			return "mean " + mean.toFixed(2) + ", median " + sorted[Math.floor(sorted.length / 2)].toFixed(2) +
				", worst " + sorted[sorted.length - 1].toFixed(2)
		}
		testLog.line("  create " + part + ": cold pass " + describe(values.slice(0, half)) + " | warm pass " +
			describe(values.slice(half)) + " (ms)")
	}

	Timer {
		id: tick
		interval: 1
		repeat: true
		onTriggered: {
			if (bench.current)
				bench.current.destroy()
			bench.current = null
			const part = bench.parts[bench.partIndex]
			const album = bench.step % factory.albumCount
			const started = meter.nowMs()
			bench.current = bench.create(part, album)
			bench.durations.push(meter.nowMs() - started)
			bench.step += 1
			if (bench.step < factory.albumCount * bench.passes)
				return
			bench.report(part, bench.durations)
			bench.durations = []
			bench.step = 0
			bench.partIndex += 1
			if (bench.partIndex >= bench.parts.length) {
				bench.stop()
				bench.finished()
			}
		}
	}

	Component { id: caseComponent; CaseItem {} }
	Component { id: textureComponent; CaseTexture {} }
	Component { id: shapeComponent; FilledPath {} }
	Component { id: imageComponent; Image { smooth: true } }
}
