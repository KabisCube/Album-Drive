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
	readonly property string fontFamily: "Album Round"
	// themes.NUMERIC_DEFAULTS['button_font_size']: buttons' and dropdowns' text.
	readonly property int buttonFontSize: 17
	// themes.py font sizes the Python app sets at start-up (mainFontSize, logoFontSize, ...), in pixels.
	readonly property int mainFontSize: 16
	readonly property int logoFontSize: 27
	readonly property int headingFontSize: 26
	readonly property int nowPlayingFontSize: 18
	readonly property int nowPlayingHeadingFontSize: 13
	readonly property int folderFontSize: 14
	// themes.NUMERIC_DEFAULTS['folder_vertical_spacing']: added to the folder rows' height (text_style).
	readonly property int folderVerticalSpacing: -4
	readonly property int timelineFontSize: 20
	// case_geometry.CASE_HEIGHT / CASE_WIDTH
	readonly property real caseAspect: 1050 / 1202
	// open_case.CASE_FLIGHT_MS
	readonly property int caseFlightMs: 440
	// open_case.FLOATING_SHADOW: how far the open album's case and booklet shadows fall, as if floating higher.
	readonly property real floatingShadowShift: 25
	readonly property real floatingShadowX: -Theme.floatingShadowShift * 2 / 3
	readonly property real floatingShadowY: Theme.floatingShadowShift
}
