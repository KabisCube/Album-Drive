import QtQuick

// Runs each animation scene in turn: warm up, measure frame times, report, move on, then quit.
Rectangle {
	id: root
	color: root.caseColors.background

	// Grid layout (my choice for this test, not the app's sizing): as many ~320 px columns as fit, at least two.
	readonly property int minimumColumns: 2
	readonly property real targetCellWidth: 320
	// album_grid.update_grid_size: a cell is the case plus 12 + horizontal spacing (5) across, 16 + vertical spacing (5) down.
	readonly property real cellHorizontalGap: 12 + 5
	readonly property real cellVerticalGap: 16 + 5
	readonly property real caseAspect: 1050 / 1202  // case_geometry.CASE_HEIGHT / CASE_WIDTH
	// Hover (album_grid.py): lift over 180 ms, growth 1.9 %, rise 2 px, tilt within +-2 degrees (themes.NUMERIC_DEFAULTS).
	readonly property int hoverMs: 180
	readonly property real hoverGrowthPercent: 1.9
	readonly property real hoverLiftPixels: 2
	readonly property real hoverRotation: 2.0
	// My choice: the pointer moves to the next case this often. Shorter than hoverMs so some case is always
	// animating: Qt Quick draws no frames while nothing changes, and idle gaps would count as missed frames.
	readonly property int hoverStepMs: 150
	readonly property int themeFadeMs: 2000          // themes.NUMERIC_DEFAULTS['theme_fade_seconds']
	readonly property int caseFlightMs: 440          // open_case.CASE_FLIGHT_MS
	readonly property real flightEndShare: 0.8       // my choice: the open case fills this share of the view's short side
	// my choice: scrolling speed, in view heights per second; option speed=N for fast flings through a big library
	readonly property real scrollViewsPerSecond: testOptions.speed !== undefined ? Number(testOptions.speed) : 1.0
	readonly property int warmupMs: 1000
	readonly property int measureMs: 6000

	readonly property int columns: Math.max(root.minimumColumns, Math.floor(root.width / root.targetCellWidth))
	readonly property real cellWidth: root.width / root.columns
	readonly property real caseWidth: root.cellWidth - root.cellHorizontalGap
	readonly property real caseHeight: root.caseWidth * root.caseAspect
	readonly property real cellHeight: root.caseHeight + root.cellVerticalGap

	property real themeMix: 0
	property var caseColors: factory.palette(0)
	onThemeMixChanged: root.caseColors = factory.palette(root.themeMix)
	property bool shellLayer: false

	// Variants under test, from the command line (main.cpp). Defaults reproduce the first measured version.
	readonly property bool scratchImage: testOptions.scratch === "image"  // one QPainter-made image instead of a Shape per segment
	readonly property bool reuseDelegates: testOptions.reuse === true
	readonly property int gridCacheBuffer: testOptions.cache !== undefined ? Number(testOptions.cache) : 0
	readonly property bool fixedLight: testOptions.fixedLight === true    // diagnosis only: the light no longer follows scrolling
	readonly property bool visibleColorsOnly: testOptions.colors === "visible"
	readonly property int firstVisibleRow: Math.floor(grid.contentY / root.cellHeight)
	readonly property int lastVisibleRow: Math.floor((grid.contentY + grid.height) / root.cellHeight)
	readonly property bool batchedHover: testOptions.hover === "batched"
	readonly property bool appZOrder: testOptions.zorder === "app"
	readonly property int rounds: testOptions.rounds !== undefined ? Number(testOptions.rounds) : 1

	GridView {
		id: grid
		anchors.fill: parent
		interactive: false
		model: factory.albumCount
		reuseItems: root.reuseDelegates
		cacheBuffer: root.gridCacheBuffer
		cellWidth: root.cellWidth
		cellHeight: root.cellHeight

		delegate: Item {
			id: cell
			required property int index
			width: grid.cellWidth
			height: grid.cellHeight
			GridView.onReused: cell.rest()
			Component.onCompleted: { root.delegatesCreated += 1; root.createdIndices.push(cell.index) }

			// colors=visible: a case outside the view (alive only in GridView's cache) keeps the colours it last
			// showed and catches up once when it scrolls into view, instead of recolouring on every theme frame.
			// Compared with the grid's first and last visible rows, which change only when a row crosses an edge,
			// so scrolling does not re-evaluate this on every frame for every case.
			readonly property int row: Math.floor(cell.index / root.columns)
			readonly property bool inView: cell.row >= root.firstVisibleRow && cell.row <= root.lastVisibleRow
			property var heldColors: root.caseColors
			onInViewChanged: if (cell.inView && cell.heldColors !== root.caseColors) cell.heldColors = root.caseColors
			Connections {
				target: root
				enabled: root.visibleColorsOnly
				function onCaseColorsChanged() { if (cell.inView) cell.heldColors = root.caseColors }
			}
			Component.onDestruction: root.delegatesDestroyed += 1

			// Hover state: one progress value drives lift (OutCubic) and tilt (InOutCubic), like the app's two animations.
			property real liftFrom: 0
			property real liftTo: 0
			property real tiltFrom: 0
			property real tiltTo: 0
			property real progress: 1
			readonly property bool moving: !(cell.progress >= 1 && cell.liftTo === 0 && cell.tiltTo === 0)
			function liftAt(value) { return cell.liftFrom + (cell.liftTo - cell.liftFrom) * factory.ease("OutCubic", value) }
			function tiltAt(value) { return cell.tiltFrom + (cell.tiltTo - cell.tiltFrom) * factory.ease("InOutCubic", value) }
			readonly property real lift: cell.liftAt(cell.progress)
			// zorder=app: album_grid.paint_grid's order: resting cases, then lifted or tilted ones, the hovered case last;
			// z changes only when a case starts or stops moving. Default (first measured version): z follows the lift.
			z: root.appZOrder ? (cell.index === root.hoverIndex ? 2 : (cell.moving ? 1 : 0)) : (cell.lift > 0 ? 1 + cell.lift : 0)
			NumberAnimation { id: hoverAnimation; target: cell; property: "progress"; from: 0; to: 1; duration: root.hoverMs }
			function hoverTo(lift, tilt) {
				cell.changingHover = true
				cell.liftFrom = cell.liftAt(cell.progress)
				cell.tiltFrom = cell.tiltAt(cell.progress)
				cell.liftTo = lift
				cell.tiltTo = tilt
				cell.progress = 0
				hoverAnimation.restart()
				cell.changingHover = false
				cell.refreshGeometry()
			}
			function rest() {
				cell.changingHover = true
				hoverAnimation.stop()
				cell.liftFrom = cell.liftTo = cell.tiltFrom = cell.tiltTo = 0
				cell.progress = 1
				cell.changingHover = false
				cell.refreshGeometry()
			}

			// album_grid.compute_case_geometry: grown about the cell's centre, then raised.
			readonly property real caseScale: 1 + root.hoverGrowthPercent / 100 * cell.lift
			readonly property real caseX: (cell.width - root.caseWidth * cell.caseScale) / 2
			readonly property real caseY: (cell.height - root.caseHeight * cell.caseScale) / 2 - root.hoverLiftPixels * cell.lift
			readonly property var restingGeometry: factory.geometry(cell.index, cell.x - grid.contentX + (cell.width - root.caseWidth) / 2,
				cell.y + (cell.height - root.caseHeight) / 2, root.caseWidth, root.caseHeight, 0)
			// Rebuilt on every frame a case lifts or turns, as the app recomputes its paths on every paint.
			// Default (first measured version): a binding, so each of hoverTo's five assignments rebuilds the case.
			// hover=batched: rebuilt once per animation frame and once per hoverTo or rest, never in between.
			readonly property var caseGeometry: root.batchedHover ? cell.batchedGeometry
				: (cell.moving ? cell.movingGeometry(cell.progress) : cell.restingGeometry)
			property var batchedGeometry: cell.restingGeometry
			property bool changingHover: false
			function refreshGeometry() {
				if (root.batchedHover && !cell.changingHover)
					cell.batchedGeometry = cell.moving ? cell.movingGeometry(cell.progress) : cell.restingGeometry
			}
			onProgressChanged: cell.refreshGeometry()
			onRestingGeometryChanged: cell.refreshGeometry()
			function movingGeometry(value) {
				const lift = cell.liftAt(value)
				const scale = 1 + root.hoverGrowthPercent / 100 * lift
				const width = root.caseWidth * scale
				const height = root.caseHeight * scale
				const left = (cell.width - width) / 2
				const top = (cell.height - height) / 2 - root.hoverLiftPixels * lift
				return factory.geometry(cell.index, cell.x - grid.contentX + left, cell.y + top, width, height, cell.tiltAt(value))
			}

			CaseItem {
				x: cell.caseX
				y: cell.caseY
				geometry: cell.caseGeometry
				caseColors: root.visibleColorsOnly ? cell.heldColors : root.caseColors
				segments: root.scratchImage ? [] : factory.scratches(cell.index)
				scratchImage: root.scratchImage ? "image://scratches/" + cell.index : ""
				textureData: factory.texture(cell.index)
				shellLayer: root.shellLayer
				lightOriginX: cell.x - grid.contentX + grid.x + x
				lightOriginY: cell.y - (root.fixedLight ? 0 : grid.contentY) + grid.y + y
			}
		}
	}

	// The case flight: from a grid cell, tilted, to a large upright case in the middle, and back.
	property real flightProgress: 0
	readonly property int flightAlbum: root.columns  // the first case of the second row
	property real flightStartAngle: 0
	readonly property rect flightStart: Qt.rect((root.flightAlbum % root.columns) * root.cellWidth + root.cellHorizontalGap / 2,
		Math.floor(root.flightAlbum / root.columns) * root.cellHeight + root.cellVerticalGap / 2, root.caseWidth, root.caseHeight)
	readonly property real flightEndWidth: Math.min(root.width, root.height / root.caseAspect) * root.flightEndShare
	readonly property rect flightEnd: Qt.rect((root.width - root.flightEndWidth) / 2, (root.height - root.flightEndWidth * root.caseAspect) / 2,
		root.flightEndWidth, root.flightEndWidth * root.caseAspect)
	function flightRect(amount) {
		return Qt.rect(root.flightStart.x + (root.flightEnd.x - root.flightStart.x) * amount,
			root.flightStart.y + (root.flightEnd.y - root.flightStart.y) * amount,
			root.flightStart.width + (root.flightEnd.width - root.flightStart.width) * amount,
			root.flightStart.height + (root.flightEnd.height - root.flightStart.height) * amount)
	}
	readonly property var flightRestGeometry: factory.geometry(root.flightAlbum, root.flightStart.x, root.flightStart.y,
		root.flightStart.width, root.flightStart.height, 0)
	readonly property real flightAmount: factory.ease("Glide", root.flightProgress)
	readonly property rect flightNow: root.flightRect(root.flightAmount)
	CaseItem {
		id: flyingCase
		visible: flightAnimation.running
		z: 10
		x: root.flightNow.x
		y: root.flightNow.y
		// Rebuilt every frame while flying; the resting shape is only a placeholder while hidden.
		geometry: flightAnimation.running ? factory.geometry(root.flightAlbum, root.flightNow.x, root.flightNow.y, root.flightNow.width,
			root.flightNow.height, root.flightStartAngle * (1 - root.flightAmount)) : root.flightRestGeometry
		caseColors: root.caseColors
		segments: root.scratchImage ? [] : factory.scratches(root.flightAlbum)
		scratchImage: root.scratchImage ? "image://scratches/" + root.flightAlbum : ""
		textureData: factory.texture(root.flightAlbum)
		shellLayer: root.shellLayer
		lightOriginX: x
		lightOriginY: y
	}

	// Down to the end and back up, so the loop never jumps (a jump would rebuild every visible case at once).
	readonly property real scrollEnd: Math.max(0, grid.contentHeight - grid.height)
	readonly property int scrollMs: root.scrollEnd / (grid.height * root.scrollViewsPerSecond) * 1000
	SequentialAnimation {
		id: scrollAnimation
		loops: Animation.Infinite
		NumberAnimation { target: grid; property: "contentY"; from: 0; to: root.scrollEnd; duration: root.scrollMs }
		NumberAnimation { target: grid; property: "contentY"; from: root.scrollEnd; to: 0; duration: root.scrollMs }
	}
	SequentialAnimation {
		id: themeAnimation
		loops: Animation.Infinite
		NumberAnimation { target: root; property: "themeMix"; from: 0; to: 1; duration: root.themeFadeMs }
		NumberAnimation { target: root; property: "themeMix"; from: 1; to: 0; duration: root.themeFadeMs }
	}
	SequentialAnimation {
		id: flightAnimation
		loops: Animation.Infinite
		ScriptAction { script: root.flightStartAngle = (Math.random() * 2 - 1) * root.hoverRotation }
		NumberAnimation { target: root; property: "flightProgress"; from: 0; to: 1; duration: root.caseFlightMs }
		NumberAnimation { target: root; property: "flightProgress"; from: 1; to: 0; duration: root.caseFlightMs }
	}
	property int hoverIndex: -1

	// Scroll diagnosis: when the time between two scroll steps is long, log where the grid was and how many
	// delegates were made and destroyed in between.
	readonly property real slowScrollStepMs: 30
	property int delegatesCreated: 0
	property int delegatesDestroyed: 0
	property real lastScrollStepMs: 0
	property int createdAtLastStep: 0
	property int destroyedAtLastStep: 0
	property var createdIndices: []
	Connections {
		target: grid
		enabled: root.measuring && scrollAnimation.running && testOptions.scrolllog === true
		function onContentYChanged() {
			const now = meter.nowMs()
			if (root.lastScrollStepMs > 0 && now - root.lastScrollStepMs > root.slowScrollStepMs)
				testLog.line("  slow scroll step: " + (now - root.lastScrollStepMs).toFixed(1) + " ms at contentY " +
					grid.contentY.toFixed(0) + ", delegates made " + (root.delegatesCreated - root.createdAtLastStep) +
					", destroyed " + (root.delegatesDestroyed - root.destroyedAtLastStep) + " (albums " + root.createdIndices.join(",") + ")")
			root.lastScrollStepMs = now
			root.createdAtLastStep = root.delegatesCreated
			root.destroyedAtLastStep = root.delegatesDestroyed
			root.createdIndices = []
		}
	}
	Timer {
		id: hoverTimer
		interval: root.hoverStepMs
		repeat: true
		onTriggered: {
			const stepStart = meter.nowMs()
			const callsBefore = factory.timing().calls
			root.hoverStep()
			root.hoverStepDurations.push(meter.nowMs() - stepStart)
			root.hoverStepCalls.push(factory.timing().calls - callsBefore)
		}
	}
	// How long each hover step's handler took, and how many geometry calls it made, for the scene's report.
	property var hoverStepDurations: []
	property var hoverStepCalls: []
	function hoverStep() {
		{
			const visibleCount = root.columns * Math.floor(grid.height / root.cellHeight)
			const previous = grid.itemAtIndex(root.hoverIndex)
			if (previous)
				previous.hoverTo(0, 0)
			root.hoverIndex = (root.hoverIndex + 1) % Math.max(1, visibleCount)
			const next = grid.itemAtIndex(root.hoverIndex)
			if (next)
				next.hoverTo(1, (Math.random() * 2 - 1) * root.hoverRotation)
		}
	}

	readonly property var allScenes: [
		{key: "scroll", name: "grid-scroll (shell drawn directly)", start: () => { root.shellLayer = false; scrollAnimation.restart() }},
		{key: "scroll-texture", name: "grid-scroll (shell through a texture)", start: () => { root.shellLayer = true; scrollAnimation.restart() }},
		{key: "hover", name: "hover", start: () => { root.shellLayer = false; hoverTimer.restart() }},
		{key: "theme", name: "theme-fade", start: () => { root.shellLayer = false; themeAnimation.restart() }},
		{key: "flight", name: "case-flight", start: () => { root.shellLayer = false; flightAnimation.restart() }},
		// Not an animation: times creating cases and their parts (CreateBench.qml); it ends when it is done.
		{key: "create", name: "create (frames while creating)", selfTimed: true, start: () => { root.shellLayer = false; grid.visible = false }},
	]
	// scenes=key,key picks scenes; rounds=N runs the list N times, to see how much results vary between runs.
	readonly property var chosenScenes: testOptions.scenes ? root.allScenes.filter(scene => String(testOptions.scenes).split(",").includes(scene.key))
		: root.allScenes
	readonly property var scenes: Array.from({length: root.rounds}, () => root.chosenScenes).reduce((all, round) => all.concat(round), [])
	function stopScenes() {
		createBench.stop()
		grid.visible = true
		scrollAnimation.stop()
		themeAnimation.stop()
		flightAnimation.stop()
		hoverTimer.stop()
		for (let index = 0; index < grid.count; ++index) {
			const item = grid.itemAtIndex(index)
			if (item)
				item.rest()
		}
		root.hoverIndex = -1
		root.themeMix = 0
		root.flightProgress = 0
		grid.contentY = 0
	}

	CreateBench {
		id: createBench
		anchors.fill: parent
		caseColors: root.caseColors
		caseWidth: root.caseWidth
		caseHeight: root.caseHeight
		onFinished: root.nextPhase()
	}

	property int sceneIndex: -1
	property bool measuring: false
	Timer {
		id: phaseTimer
		onTriggered: root.nextPhase()
	}
	function nextPhase() {
		if (root.measuring) {
			testLog.scene(root.scenes[root.sceneIndex].name, meter.end(), factory.timing())
			console.info("measure-end")
			if (root.hoverStepDurations.length > 0) {
				const durations = root.hoverStepDurations
				const calls = root.hoverStepCalls
				testLog.line("  hover steps: " + durations.length + ", handler " +
					(durations.reduce((sum, value) => sum + value, 0) / durations.length).toFixed(2) + " ms average, " +
					Math.max(...durations).toFixed(2) + " ms worst, geometry calls per step " +
					(calls.reduce((sum, value) => sum + value, 0) / calls.length).toFixed(1))
			}  // marks the scene in Qt's own timing log (same stream as qt.scenegraph.time)
			root.measuring = false
			root.stopScenes()
		} else if (root.sceneIndex >= 0) {
			factory.resetTiming()
			console.info("measure-begin " + root.scenes[root.sceneIndex].key)
			root.hoverStepDurations = []
			root.lastScrollStepMs = 0
			root.hoverStepCalls = []
			meter.begin()
			root.measuring = true
			if (root.scenes[root.sceneIndex].selfTimed) {
				createBench.start()
				return
			}
			phaseTimer.interval = root.measureMs
			phaseTimer.start()
			return
		}
		if (root.sceneIndex < 0)
			testLog.line("View " + root.width + " x " + root.height + " logical px, " + root.columns + " columns, case " +
				root.caseWidth.toFixed(1) + " x " + root.caseHeight.toFixed(1) + ", " + factory.albumCount + " albums, " +
				grid.count + " in the grid")
		root.sceneIndex += 1
		if (root.sceneIndex >= root.scenes.length) {
			testLog.finish()
			return
		}
		root.scenes[root.sceneIndex].start()
		phaseTimer.interval = root.warmupMs
		phaseTimer.start()
	}
	Component.onCompleted: {
		phaseTimer.interval = root.warmupMs
		phaseTimer.start()
	}
}
