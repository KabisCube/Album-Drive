import QtQuick

// ResponsiveTransport's desktop row: play or pause, previous, the timeline, next and the volume, each centred in a
// row of desktopRowHeight and lifted by trimTop.
Item {
	id: transport
	// Set by the window: the transport's left edge in the window and the window's width, for the buttons' lean.
	required property real windowX
	required property real viewWidth
	// main.py: DESKTOP_TRANSPORT_GAP, TRANSPORT_TRIM_TOP and the desktop sizes of each control.
	readonly property real gap: 12
	readonly property real trimTop: 9
	readonly property real desktopRowHeight: 86
	readonly property real buttonWidth: 88
	readonly property real playHeight: 86
	readonly property real skipHeight: 74
	readonly property real seekHeight: 60
	// The volume slider: its 100 px groove and the headroom on each side.
	readonly property real volumeWidth: 124
	readonly property real volumeHeight: 48
	readonly property real percent: 100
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

	function rowY(controlHeight) {
		return (transport.desktopRowHeight - controlHeight) / 2 - transport.trimTop
	}


	RaisedButton {
		id: playButton
		x: 0
		y: transport.rowY(height)
		width: transport.buttonWidth
		height: transport.playHeight
		iconName: playback.playing ? "pause" : "play"
		highlighted: true
		centerFlatFace: true
		enabled: transport.queued
		windowX: transport.windowX + x
		viewWidth: transport.viewWidth
		onClicked: playback.togglePlay()
	}
	RaisedButton {
		id: previousButton
		x: playButton.x + playButton.width + transport.gap
		y: transport.rowY(height)
		width: transport.buttonWidth
		height: transport.skipHeight
		iconName: "previous"
		centerFlatFace: true
		enabled: transport.queued
		windowX: transport.windowX + x
		viewWidth: transport.viewWidth
		onClicked: playback.previous()
	}
	TimelineSlider {
		id: timeline
		x: previousButton.x + previousButton.width + transport.gap
		y: transport.rowY(height)
		width: nextButton.x - transport.gap - x
		height: transport.seekHeight
		windowX: transport.windowX + x
		viewWidth: transport.viewWidth
		maximum: playback.durationMs
		value: playback.positionMs
		enabled: transport.seekEnabled
		onSeekRequested: (value) => playback.seek(value)
	}
	RaisedButton {
		id: nextButton
		x: transport.width - transport.volumeWidth - transport.gap - width
		y: transport.rowY(height)
		width: transport.buttonWidth
		height: transport.skipHeight
		iconName: "next"
		centerFlatFace: true
		enabled: transport.nextEnabled
		windowX: transport.windowX + x
		viewWidth: transport.viewWidth
		onClicked: playback.next()
	}
	VolumeSlider {
		x: transport.width - width
		y: transport.rowY(height)
		width: transport.volumeWidth
		height: transport.volumeHeight
		windowX: transport.windowX + x
		viewWidth: transport.viewWidth
		// audio_levels.volume_gain: the music plays at the square of the percentage shown.
		value: Math.round(Math.sqrt(playback.volume) * transport.percent)
		onMoved: (value) => playback.volume = Math.pow(value / transport.percent, 2)
	}
}
