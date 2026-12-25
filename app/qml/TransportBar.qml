import QtQuick

// adaptive_workspace.ResponsiveTransport: play or pause, previous, the timeline, next and the volume. On the desktop
// (mix 0) they sit in one row; in the compact layout (mix 1) the timeline takes the whole width on top and the
// buttons a row below, play on the window's middle line, with Back on the left on the album page, the playing
// album's shortcut when its case can't be clicked, and the volume when it fits. Every control moves between its two
// places as the mix goes, on whole pixels.
Item {
	id: transport
	property alias playItem: playButton
	property alias previousItem: previousButton
	property alias nextItem: nextButton
	property alias timelineItem: timeline
	// Set by the window: the transport's left edge in the window and the window's width, for the buttons' lean.
	required property real windowX
	required property real viewWidth
	// Set by the window: the desktop to compact mix (AdaptiveWorkspace.mode_mix), whether Back shows
	// (update_compact_navigation) and whether the album shortcut is wanted (update_album_shortcut) and has an album
	// to open (set_controls).
	property real mix: 0
	property bool backShown: false
	property bool albumWanted: false
	// A small screen's settings button (the user's design): in the compact row, right of Next, a skip button's size
	// and the row's gap from it, where it fits (places.settingsShown); the holder places the button there.
	property bool settingsWanted: false
	property bool albumEnabled: false
	// The shared button text size (ButtonTextSizing), for Back.
	property int textSize: Theme.buttonFontSize
	signal backClicked()
	signal albumClicked()
	// Set by the window: whether Next has a track or an album to go to (PlayerWindow.set_controls).
	property bool nextEnabled: true
	// Set by the window: whether an album's tracks are queued, which play and previous need.
	property bool queued: false
	// PlayerWindow: the seek bar starts disabled and works only for a track with a length that can be moved through,
	// checked again when either changes (duration_changed and the player's seekableChanged).
	property bool seekEnabled: false
	function checkSeekable() {
		transport.seekEnabled = playback.durationMs > 0 && playback.seekable
	}
	Connections {
		target: playback
		function onDurationChanged() { transport.checkSeekable() }
		function onSeekableChanged() { transport.checkSeekable() }
	}

	// adaptive_workspace: DESKTOP_TRANSPORT_GAP, TRANSPORT_TRIM_TOP and _BOTTOM, BACK_GAP, MINIMUM_GAP_SHARE; the
	// compact row's gap and the gap below the timeline (compact_row_gap); CONTROL_HEADROOM.
	readonly property real desktopGap: 12
	readonly property real trimTop: 9
	readonly property real trimBottom: 10
	readonly property real backGap: 24
	readonly property real minimumGapShare: 0.2
	readonly property real compactGap: 8
	// ANDROID_TRANSPORT_ROW_GAP: the rows sit closer on Android.
	readonly property real compactRowGap: Qt.platform.os === "android" ? -8 : -6
	readonly property real controlHeadroom: 12
	// The controls' sizes, at the Button size (update_button_sizes): faces of TRANSPORT_PLAY_HEIGHT and
	// TRANSPORT_SKIP_HEIGHT times the button scale, kept even, with their headroom and shadows; the timeline's groove
	// as tall as the skip buttons' faces (set_groove_height, at least 12) and its height that and 28 more, at most
	// 60; the
	// volume's height and 100 px groove with headroom; ThemedButton.sizeHint 64 wide, and the compact row's faces 64
	// and 44 wide (adaptive_workspace's size), scaled.
	readonly property real buttonShadow: 9
	readonly property real leastGrooveHeight: 12
	readonly property real iconFaceWidth: 64
	readonly property real compactSkipFaceWidth: 44
	readonly property real playFace: Theme.playButtonFace
	readonly property real skipFace: Theme.skipButtonFace
	readonly property real playHeight: transport.playFace + 2 * transport.controlHeadroom + 2 * transport.buttonShadow
	readonly property real skipHeight: transport.skipFace + 2 * transport.controlHeadroom + 2 * transport.buttonShadow
	readonly property real grooveHeight: Math.max(transport.leastGrooveHeight, transport.skipFace)
	// The timeline's height: themes.chunky_style's "QSlider#timeline { min-height: 60px; }", which wins over the
	// groove height + 28 minimum set_groove_height asks for (measured at button sizes 20, 44 and 72: 60 tall
	// every time).
	readonly property real seekHeight: 60
	readonly property real volumeWidth: 124
	readonly property real volumeHeight: 48
	readonly property real iconButtonWidth: Theme.scaledButton(transport.iconFaceWidth) + 2 * transport.controlHeadroom
	readonly property real compactPlayWidth: transport.iconButtonWidth
	readonly property real compactSkipWidth: Theme.scaledButton(transport.compactSkipFaceWidth)
		+ 2 * transport.controlHeadroom
	// ThemedButton.sizeHint for text: its advance and 40, scaled, with the headroom on both sides; or the text's least
	// width at the size it is drawn at when that is wider: no button is narrower than its text (the user's design).
	readonly property real textRoom: 40
	readonly property real backWidth: Math.max(Theme.scaledButton(controls.textAdvance("Back", Theme.fontFamily,
		Theme.defaultButtonFontSize, Theme.interfaceBold) + transport.textRoom) + 2 * transport.controlHeadroom,
		controls.leastButtonWidth("Back", Theme.fontFamily, transport.textSize, Theme.interfaceBold))
	readonly property real percent: 100
	// The volume slider's value: the music's gain through audio_levels.volume_gain's square-law taper, undone.
	readonly property int volumePercent: Math.round(Math.sqrt(playback.volume) * transport.percent)

	readonly property real desktopHeight: Math.max(transport.playHeight, transport.skipHeight, transport.seekHeight,
		transport.volumeHeight)
	readonly property real rowHeight: Math.max(transport.playHeight, transport.skipHeight,
		transport.backShown ? transport.skipHeight : 0)
	readonly property real mobileHeight: transport.seekHeight + transport.compactRowGap + transport.rowHeight
	readonly property real trim: transport.trimTop * (1 - transport.mix)
	// Its height in the compact layout, once the mix is through.
	readonly property real compactHeight: Math.round(transport.mobileHeight - transport.trimBottom)
	implicitHeight: Math.round(transport.desktopHeight + (transport.mobileHeight - transport.desktopHeight) * transport.mix
		- transport.trim - transport.trimBottom)

	function lerpRect(start, end, amount) {
		return Qt.rect(start.x + (end.x - start.x) * amount, start.y + (end.y - start.y) * amount,
			start.width + (end.width - start.width) * amount, start.height + (end.height - start.height) * amount)
	}
	// A rect lerped between its two places, lifted by the trim and put on whole pixels (QRectF.toRect).
	function placed(from, to) {
		const between = transport.lerpRect(from, to, transport.mix)
		return openLayout.wholeRect(Qt.rect(between.x, between.y - transport.trim, between.width, between.height))
	}

	// Once the volume no longer fits in the compact row, it shrinks away where it was last shown.
	property var lastVolumeRect: null
	// compact_volume: on a computer the volume joins the compact row while it fits; Android leaves it out, and it fades
	// away as the layout turns compact.
	readonly property bool compactVolume: Qt.platform.os !== "android" && !touchLayoutForced
	// ResponsiveTransport.arrange.
	readonly property var places: {
		const width = transport.width
		const order = ["play", "previous", "seek", "next", "volume"]
		const heights = {play: transport.playHeight, previous: transport.skipHeight, seek: transport.seekHeight,
			next: transport.skipHeight, volume: transport.volumeHeight}
		const widths = {play: transport.iconButtonWidth, previous: transport.iconButtonWidth,
			next: transport.iconButtonWidth, volume: transport.volumeWidth}
		widths.seek = Math.max(1, width - widths.play - widths.previous - widths.next - widths.volume
			- 4 * transport.desktopGap)
		const desktop = {}
		let x = 0
		for (const name of order) {
			desktop[name] = Qt.rect(x, (transport.desktopHeight - heights[name]) / 2, widths[name], heights[name])
			x += widths[name] + transport.desktopGap
		}

		const back = transport.backShown
		const playWidth = transport.compactPlayWidth
		const skipWidth = transport.compactSkipWidth
		// A hidden album button gives its room back, so the row can centre without it.
		const hasAlbum = transport.albumWanted
		const start = back ? transport.backWidth + transport.backGap : 0
		// Play sits on the window's centre line; the rest of the row hangs off either side of it.
		let playX = (width - playWidth) / 2
		// Tighten the gaps (measured between visible faces) before dropping the volume or moving the row off-centre.
		const smallest = (transport.compactGap + 2 * transport.controlHeadroom) * transport.minimumGapShare
			- 2 * transport.controlHeadroom
		const leftButtons = hasAlbum ? 2 : 1
		const leftRoom = (playX - start - leftButtons * skipWidth) / leftButtons
		const rightRoom = (width - playX - playWidth - skipWidth - widths.volume) / 2
		// The settings button after Next, where the volume isn't in the row (a small screen): the gaps tighten,
		// down to the same minimum, so it fits beside Next with the row still centred on play.
		const settingsInRow = transport.settingsWanted && !transport.compactVolume
		const settingsRoom = (width - playX - playWidth - 2 * skipWidth) / 2
		const roomForSettings = (rowGap) => settingsInRow ? Math.max(smallest, Math.min(rowGap, settingsRoom)) : rowGap
		let gap = transport.compactGap
		if (transport.compactVolume && Math.min(gap, leftRoom, rightRoom) >= smallest)
			gap = Math.min(gap, leftRoom, rightRoom)
		else
			gap = roomForSettings(Math.max(smallest, Math.min(gap, leftRoom)))
		let previousX = playX - gap - skipWidth
		let nextX = playX + playWidth + gap
		let albumX = previousX - gap - skipWidth
		const leftmost = hasAlbum ? albumX : previousX
		// The gap after Back tightens to the same minimum; only then does the row move off-centre.
		const tightStart = back ? transport.backWidth + smallest : 0
		let shift = leftmost < start ? Math.max(0, tightStart - leftmost) : 0
		const albumFits = hasAlbum && nextX + skipWidth + shift <= width
		if (!albumFits) {
			gap = roomForSettings(Math.max(smallest, Math.min(transport.compactGap, playX - start - skipWidth)))
			previousX = playX - gap - skipWidth
			nextX = playX + playWidth + gap
			shift = previousX < start ? Math.max(0, tightStart - previousX) : 0
		}
		playX += shift
		previousX += shift
		nextX += shift
		albumX += shift
		const rowTop = transport.seekHeight + transport.compactRowGap
		const rowRect = (left, rectWidth, height) => Qt.rect(left, rowTop + (transport.rowHeight - height) / 2,
			rectWidth, height)
		const mobile = {seek: Qt.rect(0, 0, width, transport.seekHeight),
			previous: rowRect(previousX, skipWidth, transport.skipHeight),
			play: rowRect(playX, playWidth, transport.playHeight),
			next: rowRect(nextX, skipWidth, transport.skipHeight)}
		const volumeX = nextX + skipWidth + gap
		const volumeFits = transport.compactVolume && volumeX + widths.volume <= width
		const volumeRow = rowRect(volumeX, widths.volume, transport.volumeHeight)
		if (transport.compactVolume)
			mobile.volume = volumeFits || transport.lastVolumeRect === null ? volumeRow : transport.lastVolumeRect
		else
			mobile.volume = Qt.rect((width - widths.volume) / 2, 0, widths.volume, transport.volumeHeight)

		const result = {}
		for (const name of order)
			result[name] = transport.placed(desktop[name], mobile[name])
		result.album = transport.placed(desktop.previous, albumFits ? rowRect(albumX, skipWidth, transport.skipHeight)
			: desktop.previous)
		result.back = openLayout.wholeRect(Qt.rect(0, rowTop + (transport.rowHeight - transport.skipHeight) / 2
			- transport.trim, transport.backWidth, transport.skipHeight))
		result.albumShown = albumFits && transport.mix > 0
		// After Next, where the volume would go when it shows in the row (it never does on Android).
		const settingsX = nextX + skipWidth + gap
		const settingsFits = transport.settingsWanted && !volumeFits && settingsX + skipWidth <= width
		result.settings = rowRect(settingsX, skipWidth, transport.skipHeight)
		result.settingsShown = settingsFits && transport.mix > 0
		result.volumeFits = volumeFits
		result.volumeRow = volumeRow
		result.volumeShown = volumeFits || transport.mix < 1
		result.volumeOpacity = volumeFits ? 1 : 1 - transport.mix
		return result
	}
	onPlacesChanged: {
		if (transport.places.volumeFits)
			transport.lastVolumeRect = transport.places.volumeRow
	}

	RaisedButton {
		id: playButton
		objectName: "playButton"
		x: transport.places.play.x
		y: transport.places.play.y
		width: transport.places.play.width
		height: transport.places.play.height
		iconName: playback.playing ? "pause" : "play"
		iconSize: Theme.buttonIconSize
		highlighted: true
		centerFlatFace: true
		enabled: transport.queued
		windowX: transport.windowX + x
		viewWidth: transport.viewWidth
		onClicked: playback.togglePlay()
	}
	RaisedButton {
		id: previousButton
		x: transport.places.previous.x
		y: transport.places.previous.y
		width: transport.places.previous.width
		height: transport.places.previous.height
		iconName: "previous"
		iconSize: Theme.buttonIconSize
		centerFlatFace: true
		enabled: transport.queued
		windowX: transport.windowX + x
		viewWidth: transport.viewWidth
		onClicked: playback.previous()
	}
	TimelineSlider {
		id: timeline
		objectName: "timeline"
		// Declared after the previous button so Tab reaches it in the row's order; painted under the buttons (z),
		// as its transparent edge may sit under them.
		z: -1
		x: transport.places.seek.x
		y: transport.places.seek.y
		width: transport.places.seek.width
		height: transport.places.seek.height
		grooveHeight: transport.grooveHeight
		windowX: transport.windowX + x
		viewWidth: transport.viewWidth
		maximum: playback.durationMs
		value: playback.positionMs
		enabled: transport.seekEnabled
		onSeekRequested: (value) => playback.seek(value)
	}
	RaisedButton {
		id: nextButton
		x: transport.places.next.x
		y: transport.places.next.y
		width: transport.places.next.width
		height: transport.places.next.height
		iconName: "next"
		iconSize: Theme.buttonIconSize
		centerFlatFace: true
		enabled: transport.nextEnabled
		windowX: transport.windowX + x
		viewWidth: transport.viewWidth
		onClicked: playback.next()
	}
	// set_paint_opacity: while it shrinks away the volume fades with the compact layout.
	// The volume's percentage as its tooltip (PlayerWindow: f'{value}%').
	ToolTipArea {
		target: volumeSlider
		text: transport.volumePercent + "%"
	}
	VolumeSlider {
		id: volumeSlider
		objectName: "volumeSlider"
		editToChange: true
		visible: transport.places.volumeShown
		opacity: transport.places.volumeOpacity
		layer.enabled: opacity < 1
		x: transport.places.volume.x
		y: transport.places.volume.y
		width: transport.places.volume.width
		height: transport.places.volume.height
		windowX: transport.windowX + x
		viewWidth: transport.viewWidth
		// audio_levels.volume_gain: the music plays at the square of the percentage shown.
		value: transport.volumePercent
		onMoved: (value) => playback.volume = Math.pow(value / transport.percent, 2)
	}
	// The playing album's shortcut (openPlayingAlbum), fading in with the compact layout, over the others.
	RaisedButton {
		visible: transport.places.albumShown
		opacity: transport.mix
		layer.enabled: opacity < 1
		x: transport.places.album.x
		y: transport.places.album.y
		width: transport.places.album.width
		height: transport.places.album.height
		iconName: "album"
		iconSize: Theme.buttonIconSize
		centerFlatFace: true
		enabled: transport.albumEnabled
		windowX: transport.windowX + x
		viewWidth: transport.viewWidth
		onClicked: transport.albumClicked()
	}
	readonly property rect backFace: backButton.shapes.faceRect
	RaisedButton {
		id: backButton
		visible: transport.backShown
		x: transport.places.back.x
		y: transport.places.back.y
		width: transport.places.back.width
		height: transport.places.back.height
		text: "Back"
		textSize: transport.textSize
		centerFlatFace: true
		windowX: transport.windowX + x
		viewWidth: transport.viewWidth
		onClicked: transport.backClicked()
	}
}
