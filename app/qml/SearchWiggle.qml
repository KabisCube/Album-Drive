import QtQuick
import QtQuick.Shapes

// A search result's wiggle (folder_search.wiggle_path, FolderNameDelegate): a short wavy line after a match's name,
// drawn with a 2.5 px round pen, its waves running along while it shows. Every search result has one (the user's
// request: the file browser's, the open album's tracks). Its phase comes from the clock, so all of them move as one.
// nameEnd: where the name ends (it starts the gap past it); rowMiddle: the row's middle it runs along.
Shape {
	id: wiggle
	required property real nameEnd
	required property real rowMiddle
	property color color: Theme.accent
	// WIGGLE_WIDTH: what a match's name gives up at its right for it; it starts 4 px past the name, is that width
	// less 6 long, a pixel below the row's middle, in 24 steps, 2.4 px up and down over two turns (12.566 radians),
	// its phase going 7 radians a second, redrawn every 33 ms (wiggle_timer).
	readonly property int room: 22
	readonly property int gap: 4
	readonly property int waveLength: wiggle.room - 6
	readonly property int drop: 1
	readonly property int steps: 24
	readonly property real amplitude: 2.4
	readonly property real turns: 12.566
	readonly property real pen: 2.5
	readonly property real radiansPerSecond: 7
	readonly property int frameMs: 33
	readonly property real millisecondsPerSecond: 1000
	// One full wave's time: the phase is the clock's place in it.
	readonly property real cycleMs: 2 * Math.PI / wiggle.radiansPerSecond * wiggle.millisecondsPerSecond
	property real phase: 0
	function tick() { wiggle.phase = (Date.now() % wiggle.cycleMs) / wiggle.cycleMs * 2 * Math.PI }
	Timer {
		interval: wiggle.frameMs
		repeat: true
		running: wiggle.visible
		triggeredOnStart: true
		onTriggered: wiggle.tick()
	}
	preferredRendererType: Shape.CurveRenderer
	ShapePath {
		fillColor: "transparent"
		strokeColor: wiggle.color
		strokeWidth: wiggle.pen
		capStyle: ShapePath.RoundCap
		joinStyle: ShapePath.RoundJoin
		PathPolyline {
			path: {
				const points = []
				const start = wiggle.nameEnd + wiggle.gap
				const middle = wiggle.rowMiddle + wiggle.drop
				for (let step = 0; step <= wiggle.steps; ++step) {
					const amount = step / wiggle.steps
					points.push(Qt.point(start + wiggle.waveLength * amount,
						middle + wiggle.amplitude * Math.sin(amount * wiggle.turns + wiggle.phase)))
				}
				return points
			}
		}
	}
}
