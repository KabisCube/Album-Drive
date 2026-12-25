.pragma library

// theme_settings.ThemeSettingsDialog's pages after organize_settings: every tab, its sections (groups) and their
// rows, in the order the Python app shows them (row_order), with the setting's key and default (themes.NUMERIC_DEFAULTS
// and the *_DEFAULT constants) and the slider's range and step (NUMERIC_SETTINGS, add_numeric).
//
// Row kinds:
//   button  a label and a ThemedButton (action names what it does; SettingsWindow.runAction)
//   text    a line of text across the form (textId: SettingsWindow.rowText); widget: it is not a QLabel (the stats
//           view), so the row above it overlaps it as rows do
//   note    a word-wrapped note in the label column beside a button (noteId: SettingsWindow.rowText)
//   check   a ChunkyCheckBox (key, fallback)
//   slider  a NumericSlider (key, fallback, low, high, step, suffix, and its display options below)
//   combo   a ThemedComboBox (key, fallback, optionsId: SettingsWindow.comboOptions)
//   swatch  a ColorSwatch (key; colorId: the colour it shows when the key is not saved, SettingsWindow.swatchFallback)
// resettable rows have a SettingResetButton (prepare_setting_resets); shortText is a button's text in a window
// narrower than NARROW_WIDTH (layout_actions).
// enabledWhen (update_dependencies): "notDynamic", disabled while the dynamic theme is on; "thick", disabled while
// the thickness is 0. A reset button shows only while its row is enabled, or with resetWhen: "dynamic", only while
// the dynamic theme is on (prepare_setting_resets: the brightness's).

// add_numeric: font size settings other than the main text show as a scale of their default size, saved under
// FONT_SCALE_KEYS (the key without "_size", with "_scale").
function fontScale(label, sizeKey) {
	return {kind: "slider", label: label, key: sizeKey.replace(/_size$/, "_scale"), fallback: 100, low: 75, high: 125,
		step: 1, suffix: " %", resettable: true}
}

// NumericSlider's display_offset: the vertical spacings show the change from their default.
function spacing(label, key, fallback, low, high) {
	return {kind: "slider", label: label, key: key, fallback: fallback, low: low, high: high, step: 1, suffix: " px",
		offset: fallback, resettable: true}
}

// THEME_FADE_MAX_SECONDS, CASE_SPEED_INSTANT, MAX_FONT_SIZE, ui_scale.UI_SCALE_STOPS.
const themeFadeMaxSeconds = 5
const caseSpeedInstant = 200
const maxFontSize = 25
const mainFontDefault = 16
const uiScaleStops = [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0]

function tabs(options) {
	const general = [
		{title: "Music library", rows: [
			{kind: "button", label: "First time setup", text: "Start", action: "firstTimeSetup"},
			{kind: "button", label: "Root folder", text: "Choose", action: "chooseLibrary"},
			{kind: "text", textId: "library"}]}]
	// organize_settings: Display only where the UI scale can be set (ui_scale_supported; the rewrite offers it on
	// Android too, the user's request), Window only
	// with the app's own frame available (window_frame.CUSTOM_FRAME_PLATFORMS).
	if (options.showsDisplay)
		general.push({title: "Display", rows: [
			{kind: "slider", label: "UI scale", key: "ui_scale", fallback: 1.0, stops: uiScaleStops, suffix: "×",
				resettable: true},
			{kind: "note", noteId: "scaleRestart", text: "Restart now", action: "restartForScale"}]})
	if (options.showsWindow)
		general.push({title: "Window", rows: [
			{kind: "check", label: "System border", key: "system_window_frame", fallback: false, resettable: true},
			{kind: "note", noteId: "frameRestart", text: "Restart now", action: "restartForFrame"}]})
	general.push({title: "Playback", rows: [
		{kind: "check", label: "Continuous", key: "continuous_playback", fallback: true, resettable: true}]})
	general.push({title: "Updates", rows: [
		{kind: "button", labelId: "version", text: "Check for updates", shortText: "Check now",
			action: "checkForUpdates"}]})

	return [
		{title: "General", sections: general},
		{title: "Style", sections: [
			{title: "Theme", rows: [
				{kind: "check", label: "Use dynamic theme", key: "artwork_theme_enabled", fallback: true, resettable: true},
				{kind: "combo", label: "Brightness", key: "artwork_theme_mode", fallback: "any", optionsId: "brightness",
					resettable: true, resetWhen: "dynamic"},
				{kind: "button", label: "Current theme", text: "Save", action: "saveTheme"},
				{kind: "combo", label: "Saved themes", key: "selected_color_theme", fallback: "", optionsId: "savedThemes",
					enabledWhen: "notDynamic"},
				{kind: "slider", label: "Fade duration", key: "theme_fade_seconds", fallback: 2.0, fractional: true,
					low: 0, high: themeFadeMaxSeconds, step: 0.1, suffix: " s", resettable: true}]},
			{title: "Interface", rows: [
				// The corner roundness has its own slider and value label ("32%", no space).
				{kind: "slider", label: "Corner roundness", key: "corner_roundness", fallback: 32, low: 0, high: 100,
					step: 1, suffix: "%", resettable: true},
				// Button depth is saved as a percentage and shown in pixels (display_scale .04).
				{kind: "slider", label: "Thickness", key: "ui_thickness", fallback: 100, low: 0, high: 300, step: 25,
					suffix: " px", scale: 0.04, resettable: true},
				{kind: "combo", label: "Font", key: "ui_font", fallback: "AlbumRound-Bold.ttf", optionsId: "fonts",
					resettable: true},
				{kind: "slider", label: "Text scale", key: "main_font_size", fallback: mainFontDefault, low: 8,
					high: maxFontSize, step: 1, suffix: " %", percentOf: mainFontDefault, resettable: true},
				{kind: "slider", label: "Open and close speed", key: "case_speed", fallback: 100, low: 50,
					high: caseSpeedInstant, step: 1, suffix: " %", maximumText: "Instant", resettable: true},
				{kind: "swatch", label: "Accent color", key: "theme_accent_color", colorId: "highlight", resettable: true,
					enabledWhen: "notDynamic"},
				{kind: "swatch", label: "Button color", key: "theme_highlight_color", colorId: "accent", resettable: true,
					enabledWhen: "notDynamic"},
				{kind: "swatch", label: "Background color", key: "theme_background_color", colorId: "background",
					resettable: true, enabledWhen: "notDynamic"},
				{kind: "swatch", label: "Background accent color", key: "theme_background_accent_color",
					colorId: "backgroundAccent", resettable: true, enabledWhen: "notDynamic"},
				{kind: "swatch", label: "Text color", key: "theme_text_color", colorId: "text", resettable: true,
					enabledWhen: "notDynamic"}]},
			{title: "Buttons", rows: [
				{kind: "slider", label: "Size", key: "button_size", fallback: 44, low: 20, high: 72, step: 1,
					suffix: " px", resettable: true},
				{kind: "slider", label: "Icon size", key: "button_icon_size", fallback: 28, low: 8, high: 96, step: 1,
					suffix: " px", resettable: true},
				fontScale("Text scale", "button_font_size")]},
			{title: "Settings window", rows: [
				spacing("Vertical spacing", "settings_vertical_spacing", -12, -40, 40),
				fontScale("Heading text scale", "settings_heading_font_size")]}]},
		{title: "Audio", sections: [
			{title: "Output device", rows: [
				{kind: "combo", label: "Device", key: "audio_output_device", fallback: "", optionsId: "audioOutputs",
					resettable: true}]},
			{title: "Button sounds", rows: [
				{kind: "slider", label: "Volume", key: "button_sound_volume", fallback: 100, low: 0, high: 100, step: 1,
					suffix: " %", resettable: true, enabledWhen: "thick"}]},
			{title: "CD case sounds", rows: [
				{kind: "slider", label: "Opening volume", key: "case_open_volume", fallback: 70, low: 0, high: 100,
					step: 1, suffix: " %", resettable: true},
				{kind: "slider", label: "Closing volume", key: "case_close_volume", fallback: 70, low: 0, high: 100,
					step: 1, suffix: " %", resettable: true}]}]},
		{title: "File browser", sections: [
			{title: "Folders", rows: [
				spacing("Vertical spacing", "folder_vertical_spacing", -4, -12, 40),
				fontScale("Text scale", "folder_font_size")]},
			{title: "Album Drive logo", rows: [
				fontScale("Text scale", "logo_font_size")]}]},
		{title: "Album list", sections: [
			{title: "Grid", rows: [
				{kind: "slider", label: "Horizontal spacing", key: "album_horizontal_spacing", fallback: 5, low: 0,
					high: 50, step: 1, suffix: " px", resettable: true},
				{kind: "slider", label: "Vertical spacing", key: "album_vertical_spacing", fallback: 5, low: 0, high: 50,
					step: 1, suffix: " px", resettable: true}]},
			{title: "Select animation", rows: [
				{kind: "check", label: "I like cleaning", key: "i_like_cleaning", fallback: false, resettable: true},
				{kind: "slider", label: "Random rotation", key: "hover_rotation", fallback: 2.0, fractional: true,
					low: 0, high: 45, step: 0.1, suffix: "°", resettable: true},
				{kind: "slider", label: "Zoom", key: "hover_growth", fallback: 1.9, fractional: true, low: 0, high: 20,
					step: 0.5, suffix: " %", resettable: true},
				{kind: "slider", label: "Lift", key: "hover_lift", fallback: 2, low: 0, high: 40, step: 1,
					suffix: " px", resettable: true}]},
			{title: "Missing-art sleeves", rows: [
				{kind: "swatch", label: "Text color", key: "marker_text_color", fallback: "#1b2834", resettable: true},
				fontScale("Text scale", "handwriting_font_size")]}]},
		{title: "Track list", sections: [
			{title: "Tracks", rows: [
				spacing("Vertical spacing", "track_list_vertical_spacing", -16, -32, 48),
				fontScale("Text scale", "track_list_font_size")]}]},
		{title: "Stats", sections: [
			{title: "Tracking", rows: [
				{kind: "check", label: "Track listening", key: "listening_stats_enabled", fallback: true,
					resettable: true},
				{kind: "button", label: "Saved stats", text: "Clear", action: "clearStats"}]},
			{title: "Listening", rows: [
				{kind: "combo", label: "Period", key: "", fallback: "all", optionsId: "statsPeriods"},
				{kind: "button", label: "Recap", text: "Open", action: "showRecap"},
				// The stats view is a widget, not a label, so the row above it still pulls up over it.
				{kind: "text", textId: "stats", widget: true}]}]}
	]
}

// NumericSlider: the slider moves in whole steps of 1 / factor (tenths for settings whose default is a fraction,
// times display_scale); ScaleSlider steps through the scale stops.
function sliderFactor(row) {
	return (row.fractional ? 10 : 1) * (row.scale ?? 1)
}

// Python's "%g" for the values the sliders show (at most a few decimals).
function formatG(value) {
	return String(Number(value.toPrecision(6)))
}

// NumericSlider.update_label (and the corner roundness and UI scale labels): the value as the slider shows it.
function valueText(row, value) {
	if (row.stops !== undefined)
		return formatG(value) + row.suffix
	if (row.maximumText !== undefined && value >= row.high)
		return row.maximumText
	if (row.percentOf !== undefined)
		return Math.round(100 * value / row.percentOf) + row.suffix
	return formatG((value - (row.offset ?? 0)) * (row.scale ?? 1)) + row.suffix
}
