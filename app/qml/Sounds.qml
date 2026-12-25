pragma Singleton
import QtQuick

// button_sounds and case_sounds: when the interface sounds and how loud. A button's press clicks (the click for the
// buttons' depth: the Thickness over 25, 1 to 12, none at 0); an album opening or closing plays the case's sound.
// Each is the square of its own volume setting times the music's gain (audio_levels: interface sounds scale with
// the music volume), the button's at 22 % and the case's at 40 % of that.
QtObject {
	id: sounds
	readonly property real thicknessPerDepth: 25
	readonly property int deepest: 12
	readonly property real buttonShare: 0.22
	readonly property real caseShare: 0.4
	readonly property real percent: 100
	// NUMERIC_DEFAULTS: button_sound_volume 100, case_open_volume and case_close_volume 70.
	readonly property real defaultButtonVolume: 100
	readonly property real defaultCaseVolume: 70

	// audio_levels.volume_gain: a percentage's square-law amplitude.
	function volumeGain(value) {
		const position = Math.max(0, Math.min(sounds.percent, Number(value))) / sounds.percent
		return position * position
	}
	function settingVolume(key, fallback) {
		const number = Number(appSettings.value(key, fallback))
		return Number.isFinite(number) ? number : fallback
	}
	// sound_depth
	readonly property int buttonDepth: {
		const depth = Theme.thickness / sounds.thicknessPerDepth
		return depth <= 0 ? 0 : Math.max(1, Math.min(sounds.deepest, controls.pythonRound(depth)))
	}
	// sound_gain
	readonly property real buttonGain: (appSettings.revision, sounds.buttonShare
		* sounds.volumeGain(sounds.settingVolume("button_sound_volume", sounds.defaultButtonVolume)) * playback.volume)
	function caseGain(action) {
		return sounds.caseShare * sounds.volumeGain(sounds.settingVolume("case_" + action + "_volume",
			sounds.defaultCaseVolume)) * playback.volume
	}
	// The audio_output_device setting: the music's output, which the sounds share.
	readonly property string outputDevice: (appSettings.revision, String(appSettings.value("audio_output_device", "")))
	onOutputDeviceChanged: interfaceSounds.outputDevice = sounds.outputDevice

	// prepare_button_sounds: the click for the depth loads ahead of the first press, again when the depth changes.
	onButtonDepthChanged: sounds.prepare()
	onButtonGainChanged: sounds.prepare()
	function prepare() {
		interfaceSounds.prepareButton(sounds.buttonGain > 0 ? sounds.buttonDepth : 0, sounds.buttonGain)
	}
	Component.onCompleted: {
		interfaceSounds.outputDevice = sounds.outputDevice
		sounds.prepare()
	}

	// play_button_sound: Android's keyboard tap (press_haptic) whether or not the click sounds.
	function button() {
		interfaceSounds.pressHaptic()
		if (sounds.buttonDepth === 0 || sounds.buttonGain === 0)
			return
		interfaceSounds.playButton(sounds.buttonDepth, sounds.buttonGain)
	}
	// play_case_sound: "open" or "close".
	function caseSound(action) {
		interfaceSounds.playCase(action, sounds.caseGain(action))
	}
}
