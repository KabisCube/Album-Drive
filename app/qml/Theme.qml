pragma Singleton
import QtQuick

// The window's colours, which fade to the playing album's cover colours (src/theme/theme_fade.h), and the sizes the
// window uses.
QtObject {
	readonly property color background: themeColors.background      // themeBackground
	readonly property color text: themeColors.text                  // textColor
	readonly property color highlight: themeColors.highlight        // themeHighlight, also the logo
	readonly property color accent: themeColors.accent              // themeAccent: button fill and timeline
	readonly property color backgroundAccent: themeColors.backgroundAccent  // themeBackgroundAccent: button icons, rail
	readonly property color panel: themeColors.panel                // the base under raised panels (PANEL_SHADE)
	readonly property color well: themeColors.well                  // the sunken folder list (WELL_SHADE)
	// The Font setting (ui_font, PlayerWindow.set_theme): the bundled Album Round by default, another bundled font by
	// its path ("handwriting/...", bundledFonts), or a system font as "system:" and its family; one that is not
	// installed falls back to Album Round.
	readonly property string defaultFontFamily: "Album Round"
	readonly property string defaultFontId: "AlbumRound-Bold.ttf"
	readonly property string systemFontPrefix: "system:"
	// apply_settings' interface_font: the default Album Round in its Bold style, any other font in its own default
	// (regular) one. Text follows it, buttons' too (measured: with another font Python's button labels are regular,
	// the stylesheet's QPushButton font-weight not reaching them); the headings (settingsSection, heading) and the
	// logo are bold whatever the font, and the track list never is (its font-weight: normal).
	readonly property bool interfaceBold: (appSettings.revision,
		String(appSettings.value("ui_font", defaultFontId)).split("::")[0] === defaultFontId)
	// apply_settings' interface_font: the application font follows the Font setting (InterfaceFont).
	onFontFamilyChanged: interfaceFont.apply(fontFamily)
	Component.onCompleted: interfaceFont.apply(fontFamily)
	readonly property string fontFamily: {
		appSettings.revision
		const chosen = String(appSettings.value("ui_font", defaultFontId))
		if (chosen.startsWith(systemFontPrefix)) {
			const family = chosen.slice(systemFontPrefix.length)
			return appSettings.fontFamilies().includes(family) ? family : defaultFontFamily
		}
		const bundled = bundledFonts.find(font => font.id === chosen)
			?? bundledFonts.find(font => font.id.split("::")[0] === chosen.split("::")[0])
		return bundled !== undefined ? bundled.family : defaultFontFamily
	}
	// ---- The style settings (the settings window saves them; each binding reads appSettings.revision, so it is
	// evaluated again when any setting changes) ----
	function setting(key, fallback) {
		const number = Number(appSettings.value(key, fallback))
		return Number.isFinite(number) ? number : fallback
	}
	function clamp(value, low, high) {
		return Math.max(low, Math.min(high, value))
	}
	// AlbumGrid.set_hover_options: how a hovered album's case turns at most (degrees, either way at random), grows
	// (percent) and rises (whole pixels), within Python's limits (NUMERIC_DEFAULTS for the defaults).
	readonly property real hoverRotation: (appSettings.revision, clamp(setting("hover_rotation", 2.0), 0, 45))
	readonly property real hoverGrowth: (appSettings.revision, clamp(setting("hover_growth", 1.9), 0, 20))
	readonly property int hoverLift: (appSettings.revision, clamp(Math.trunc(setting("hover_lift", 2)), 0, 40))
	// themes.button_scale: the Button size setting (the standard button's face height, 20 to 72 px, 44 by default)
	// over its default; every control's size takes it (scaledButton: Python's round of a size times it).
	readonly property real defaultButtonSize: 44
	readonly property real smallestButtonSize: 20
	readonly property real largestButtonSize: 72
	readonly property real buttonScale: (appSettings.revision, clamp(setting("button_size", defaultButtonSize),
		smallestButtonSize, largestButtonSize) / defaultButtonSize)
	function scaledButton(size) {
		return controls.pythonRound(size * buttonScale)
	}
	// ThemedComboBox.minimumSizeHint: the widest option at the default button font size (button_font_metrics) and the
	// chevron's room, never under 160, at the button scale, with the headroom on both sides; current_text_width: the
	// shown option at the button font size and 60 at the scale, rounded together, with the headroom on both sides.
	readonly property real comboLeastTextWidth: 160
	readonly property real comboChevronRoom: 56
	readonly property real comboCurrentTextRoom: 60
	function comboHintWidth(options) {
		let widest = 0
		for (const option of options)
			widest = Math.max(widest, controls.textAdvance(option.label, fontFamily, defaultButtonFontSize, interfaceBold))
		return scaledButton(Math.max(comboLeastTextWidth, widest + comboChevronRoom)) + 2 * controlHeadroom
	}
	function comboCurrentTextWidth(text) {
		return controls.pythonRound(controls.textAdvance(text, fontFamily, buttonFontSize, interfaceBold)
			+ comboCurrentTextRoom * buttonScale) + 2 * controlHeadroom
	}
	// update_button_sizes: the transport's faces (TRANSPORT_PLAY_HEIGHT, TRANSPORT_SKIP_HEIGHT) at the scale, kept
	// even; the album header's raised controls take the skip buttons' face height. On Android a face is never smaller
	// than touch_input.MINIMUM_TOUCH_TARGET less the headroom on both sides.
	readonly property real minimumTouchTarget: 48
	readonly property real controlHeadroom: 12
	// themes.ThemedButton.sizeHint: a 44 px face at the button scale, a headroom and two BUTTON_SHADOWs.
	readonly property real buttonFaceBase: 44
	readonly property real buttonShadow: 9
	function evenButtonFace(base) {
		var touchBase = Qt.platform.os === "android" ? Math.max(base, minimumTouchTarget - 2 * controlHeadroom) : base
		return 2 * controls.pythonRound(touchBase * buttonScale / 2)
	}
	// The Button icon size setting (themes.NUMERIC_DEFAULTS 28; the slider runs 8 to 96 px) on the play, previous, next
	// and open playing album buttons (MainWindow.update_transport_icons: round(buttonIconSize or 20), so 0 gives 20).
	readonly property int defaultButtonIconSize: 28
	readonly property int emptyButtonIconSize: 20
	readonly property int buttonIconSize: (appSettings.revision,
		Math.trunc(setting("button_icon_size", defaultButtonIconSize)) || emptyButtonIconSize)
	readonly property real playFaceBase: 44
	readonly property real skipFaceBase: 32
	readonly property real playButtonFace: evenButtonFace(playFaceBase)
	readonly property real skipButtonFace: evenButtonFace(skipFaceBase)
	// themes.font_sizes: the main text size (8 to MAX_FONT_SIZE) and every other size its default share of it,
	// times its own scale (75 to 125 %); button and dropdown text stays within 8 and MAX_FONT_SIZE, the rest at least 6.
	readonly property int defaultMainFontSize: 16
	readonly property int minimumFontSize: 8
	readonly property int maximumFontSize: 25
	readonly property int smallestScaledFontSize: 6
	readonly property int minimumFontScale: 75
	readonly property int maximumFontScale: 125
	readonly property int fullScale: 100
	readonly property int masterFontSize: (appSettings.revision, Math.trunc(clamp(setting("main_font_size",
		defaultMainFontSize), minimumFontSize, maximumFontSize)))
	function scaledFontSize(base, scaleKey, buttonText) {
		const scalar = scaleKey === "" ? fullScale
			: clamp(Math.trunc(setting(scaleKey, fullScale)), minimumFontScale, maximumFontScale)
		const size = controls.pythonRound(base * masterFontSize / defaultMainFontSize * scalar / fullScale)
		return buttonText ? clamp(size, minimumFontSize, maximumFontSize) : Math.max(smallestScaledFontSize, size)
	}
	// themes.NUMERIC_DEFAULTS' font sizes; secondary and menu text follow the main size (MERGED_NUMERIC_SETTINGS),
	// dropdowns the button text's scale.
	readonly property int mainFontSize: masterFontSize
	readonly property int secondaryFontSize: (appSettings.revision, scaledFontSize(16, "", false))
	readonly property int menuFontSize: (appSettings.revision, scaledFontSize(16, "", false))
	// button_font_metrics: buttons, tabs and dropdowns are measured at the default button text size, whatever it is
	// set to (the text fits in, shrunk if it must).
	readonly property int defaultButtonFontSize: 17
	readonly property int buttonFontSize: (appSettings.revision, scaledFontSize(Theme.defaultButtonFontSize,
		"button_font_scale", true))
	readonly property int dropdownFontSize: (appSettings.revision, scaledFontSize(Theme.defaultButtonFontSize,
		"button_font_scale", true))
	readonly property int logoFontSize: (appSettings.revision, scaledFontSize(27, "logo_font_scale", false))
	readonly property int headingFontSize: (appSettings.revision, scaledFontSize(26, "heading_font_scale", false))
	readonly property int settingsHeadingFontSize: (appSettings.revision,
		scaledFontSize(26, "settings_heading_font_scale", false))
	readonly property int nowPlayingFontSize: (appSettings.revision, scaledFontSize(18, "now_playing_font_scale", false))
	readonly property int nowPlayingHeadingFontSize: (appSettings.revision,
		scaledFontSize(13, "now_playing_heading_font_scale", false))
	// themes.ANDROID_FOLDER_FONT_BOOST: the folders' text is this much larger on Android, after the user's scale.
	readonly property int androidFolderFontBoost: 2
	// Android has no scroll bars (the user's choice; Python's are ScrollBarAlwaysOff there): a finger scrolls. The
	// --touch-layout option lays the desktop app out the same way, for checks.
	readonly property bool scrollBars: Qt.platform.os !== "android" && !touchLayoutForced
	readonly property int folderFontSize: (appSettings.revision, scaledFontSize(14, "folder_font_scale", false)
		+ (Qt.platform.os === "android" ? Theme.androidFolderFontBoost : 0))
	readonly property int timelineFontSize: (appSettings.revision, scaledFontSize(20, "timeline_font_scale", false))
	readonly property int trackListFontSize: (appSettings.revision, scaledFontSize(16, "track_list_font_scale", false))
	readonly property int handwritingFontSize: (appSettings.revision, scaledFontSize(34, "handwriting_font_scale", false))
	// themes.NUMERIC_DEFAULTS' vertical spacings, added to rows' heights (text_style): folders, track list, settings.
	readonly property int folderVerticalSpacing: (appSettings.revision, Math.trunc(clamp(setting("folder_vertical_spacing",
		-4), -12, 40)))
	readonly property int trackListVerticalSpacing: (appSettings.revision,
		Math.trunc(clamp(setting("track_list_vertical_spacing", -16), -32, 48)))
	readonly property int settingsVerticalSpacing: (appSettings.revision,
		Math.trunc(clamp(setting("settings_vertical_spacing", -12), -40, 40)))
	// The album grid's spacing between cells (album_horizontal_spacing, album_vertical_spacing), 0 to 50 px.
	readonly property int albumHorizontalSpacing: (appSettings.revision,
		Math.trunc(clamp(setting("album_horizontal_spacing", 5), 0, 50)))
	readonly property int albumVerticalSpacing: (appSettings.revision,
		Math.trunc(clamp(setting("album_vertical_spacing", 5), 0, 50)))
	// Corner roundness (0 to 100 %) and button thickness (ui_thickness, 0 to 300 %); Main hands them to the shapes.
	readonly property real cornerRoundness: (appSettings.revision, clamp(setting("corner_roundness", 32), 0, 100))
	readonly property real thickness: (appSettings.revision, clamp(setting("ui_thickness", 100), 0, 300))
	// ---- The colour themes ----
	// The five colours a theme keeps, by their setting keys (themes.COLOR_SETTINGS' primary keys; the rest follow
	// them, simplify_color_settings), and the role each gives the window: the "Accent color" setting is the
	// highlight, the "Button color" the buttons' face.
	readonly property var colorKeys: ({background: "theme_background_color", text: "theme_text_color",
		highlight: "theme_accent_color", accent: "theme_highlight_color", backgroundAccent: "theme_background_accent_color"})
	// first_run.FIXED_THEMES' colours under those keys, which theme_settings.default_color_themes offers as
	// "Default light" and "Default dark"; the light one is the rewrite's own default (the user's choice).
	readonly property var fixedThemes: ({
		light: {theme_accent_color: "#da7d5d", theme_highlight_color: "#d6c399", theme_background_color: "#eee4c4",
			theme_background_accent_color: "#97774b", theme_text_color: "#816555"},
		dark: {theme_accent_color: "#d77341", theme_highlight_color: "#815948", theme_background_color: "#2e2426",
			theme_background_accent_color: "#4a322d", theme_text_color: "#bfa799"}})
	// Where QPainter draws a line of text that starts offset below an item's top (top, in the window): on the device
	// pixel nearest (a half up from one rounds to it), where Text would put a line starting between pixels on the
	// next one down (measured at 1.5x: one pixel apart on labels at every other height). Gives the offset that starts
	// Text's line on QPainter's pixel, just above it so it rounds no further.
	readonly property real paintedPixelMargin: 1 / 64
	function paintedLineOffset(top, offset, ratio) {
		const pixelHalf = 0.5
		return (Math.ceil((top + offset) * ratio - pixelHalf) - paintedPixelMargin) / ratio - top
	}
	// first_run.system_theme_choice: the fixed theme of the system's colour scheme, or none ("") when it has none.
	function systemTheme() {
		return Qt.styleHints.colorScheme === Qt.ColorScheme.Dark ? "dark"
			: Qt.styleHints.colorScheme === Qt.ColorScheme.Light ? "light" : ""
	}
	readonly property string defaultThemePrefix: "album-drive-default-"
	readonly property var themeBrightnesses: ["light", "dark"]
	function settingFlag(key, fallback) {
		const saved = appSettings.value(key, fallback)
		return saved === true || saved === "true"
	}
	// saved_color_themes: the two defaults, then the user's own (kept as JSON under saved_color_themes; one that is
	// not an object with an id, a name and the five colours is skipped).
	readonly property var savedThemes: {
		appSettings.revision
		const themes = themeBrightnesses.map(brightness => ({id: defaultThemePrefix + brightness,
			name: "Default " + brightness, colors: fixedThemes[brightness]}))
		let stored = []
		try {
			stored = JSON.parse(String(appSettings.value("saved_color_themes", "[]")))
		} catch (error) {
			stored = []
		}
		if (!Array.isArray(stored))
			return themes
		const keys = Object.values(colorKeys)
		for (const theme of stored) {
			if (theme === null || typeof theme !== "object" || typeof theme.id !== "string"
					|| typeof theme.name !== "string" || theme.id.startsWith(defaultThemePrefix)
					|| theme.colors === null || typeof theme.colors !== "object")
				continue
			if (keys.every(key => typeof theme.colors[key] === "string" && Qt.color(theme.colors[key]).valid))
				themes.push({id: theme.id, name: theme.name, colors: theme.colors})
		}
		return themes
	}
	// PlayerWindow.saved_theme_colors: the chosen saved theme's colours, or else the user's own (the colour settings,
	// the light default where one is not set), by role.
	readonly property var savedColors: {
		appSettings.revision
		const chosen = savedThemes.find(theme => theme.id === String(appSettings.value("selected_color_theme", "")))
		const colors = {}
		for (const role in colorKeys) {
			const key = colorKeys[role]
			colors[role] = chosen !== undefined ? chosen.colors[key] : String(appSettings.value(key, fixedThemes.light[key]))
		}
		return colors
	}
	readonly property bool dynamicTheme: (appSettings.revision, settingFlag("artwork_theme_enabled", true))
	// The General tab's Continuous: past an album's last track the next album in the folder plays (next_album).
	readonly property bool continuousPlayback: (appSettings.revision, settingFlag("continuous_playback", true))
	readonly property string themeBrightness: (appSettings.revision, String(appSettings.value("artwork_theme_mode", "any")))
	readonly property real themeFadeSeconds: (appSettings.revision, setting("theme_fade_seconds", 2.0))

	// case_geometry.CASE_HEIGHT / CASE_WIDTH
	readonly property real caseAspect: 1050 / 1202
	// open_case.CASE_FLIGHT_MS
	readonly property int caseFlightMs: 440
	// open_case.case_duration: the Open and close speed setting (case_speed, 50 to CASE_SPEED_INSTANT %, unset or 0
	// read as the normal 100) stretches the cases' and booklet's timings: slower than normal, by normal over speed;
	// faster, down in a straight line to nothing at CASE_SPEED_INSTANT. The animations keep their own timeline and
	// only take this long.
	readonly property int normalCaseSpeed: 100
	readonly property int instantCaseSpeed: 200
	readonly property int caseSpeed: (appSettings.revision, Math.trunc(setting("case_speed", normalCaseSpeed))
		|| normalCaseSpeed)
	function caseDuration(ms) {
		if (caseSpeed >= instantCaseSpeed)
			return 0
		const scale = caseSpeed <= normalCaseSpeed ? normalCaseSpeed / caseSpeed
			: (instantCaseSpeed - caseSpeed) / (instantCaseSpeed - normalCaseSpeed)
		return controls.pythonRound(ms * scale)
	}
	// open_case.FLOATING_SHADOW: how far the open album's case and booklet shadows fall, as if floating higher.
	readonly property real floatingShadowShift: 25
	readonly property real floatingShadowX: -Theme.floatingShadowShift * 2 / 3
	readonly property real floatingShadowY: Theme.floatingShadowShift
}
