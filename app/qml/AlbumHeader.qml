import QtQuick

// The album header on the title bar (overflow_controls.OverflowControls with the album count): the count on the left,
// and on the right the album size control (the scale icon and the size slider) and the sort dropdown. Neighbours'
// empty side room overlaps (OverlappingRow). Between the scale icon's drawing, the slider's groove, the dropdown's
// face and the first window button's face there are controlGap pixels at rest (thickness 0), whatever their empty
// side room (user's choice: Python's gaps there are about 15, 10 and 15). The slider gives up width
// first; the count shows only while everything fits beside it. When the title bar wraps, the row takes a line of
// its own and the scale icon moves up beside the window buttons (PlayerWindow.place_album_scale_icon).
// (The overflow paging, with its arrows, for rows too wide even then, is not ported.)
// Its slider and dropdown are no deeper than the window buttons (TitleBar's maxThickness, TITLE_BUTTON_MAX_DEPTH).
Item {
	id: header
	// Set by the holder: where the header's left edge is in the window, and the window's width.
	required property real windowX
	required property real viewWidth
	// TitleBar.wrapped, and where the scale icon's top goes then (header coordinates).
	property bool wrapped: false
	property real wrappedIconY: 0
	// False while an album is open (update_album_header_controls): presses pass through, the look stays.
	property bool interactive: true
	// The library's opacity (set_album_backdrop_opacity), which the header's controls follow.
	property real fade: 1
	property alias sortDropdown: sort
	property alias sizeSlider: slider
	property alias scaleIcon: icon
	readonly property alias albumScale: slider.value

	// The gap between neighbouring controls' resting edges (the holder leaves the same before the window buttons).
	readonly property int controlGap: 8
	// OverflowControls' row: the layout spacing (before the count), FLEXIBLE_MINIMUM_WIDTH, and arrow_width
	// (32 * button_scale + 2 * CONTROL_HEADROOM).
	readonly property int spacing: 6
	readonly property int flexibleMinimum: 96
	readonly property int arrowWidth: 56
	// The album size control: CONTROL_HEADROOM above, the icon (36 x 26) and the slider (ALBUM_SIZE_SLIDER_WIDTH,
	// and QSlider's 48 px height); the count's own headroom above. The dropdown's face rests CONTROL_HEADROOM
	// inside its sides, and the slider's groove its headroom inside its ends.
	readonly property int controlHeadroom: 12
	readonly property int preferredSliderWidth: 164
	readonly property int sliderHeight: 48
	// The album_scale slider's range.
	readonly property int smallestScale: 50
	readonly property int largestScale: 150
	// update_button_sizes: the sort dropdown's face is as tall as the skip buttons', with its shadows and headroom;
	// the row is as tall as it or the size slider under its headroom, whichever is taller (measured at button
	// sizes 20, 44 and 72: 60, 62 and 82), and the dropdown is centred down it.
	readonly property int buttonShadow: 9
	readonly property real sortHeight: Theme.skipButtonFace + 2 * header.buttonShadow + header.controlHeadroom
	// setMinimumWidth(160)
	readonly property real sortMinimumWidth: 160
	height: Math.max(header.sortHeight, header.controlHeadroom + header.sliderHeight)

	// main: the count label's text, in its 'muted' style (the secondary font size, the text colour).
	readonly property string countText: albums.scanning ? "Scanning folders…"
		: albums.folder === "" ? "No folder selected"
		: albums.count > 0 ? albums.count + " albums" : "No music found."
	readonly property int countWidth: controls.textAdvance(header.countText, Theme.fontFamily, Theme.mainFontSize)

	// From the icon's left to the slider's left: the icon's drawing, the gap, less the groove's inset.
	readonly property int iconStep: Math.round(icon.inkRight + header.controlGap - slider.headroom)
	// How far the slider reaches under the dropdown: its groove ends the gap before the dropdown's face.
	readonly property int sliderUnderSort: header.controlHeadroom - header.controlGap + slider.headroom
	// The scale icon leaves the row while wrapped (set_aside).
	readonly property int iconRoom: header.wrapped ? 0 : header.iconStep
	// fit_flexible: the slider takes what the others leave, between the minimum and its preferred width; with less
	// than the minimum left, the room between the paging arrows instead.
	readonly property int othersWidth: header.iconRoom + sort.width - header.sliderUnderSort
	readonly property int sliderWidth: {
		let room = header.width - header.othersWidth
		if (room < header.flexibleMinimum)
			room = header.width - 2 * header.arrowWidth
		return Math.max(header.flexibleMinimum, Math.min(header.preferredSliderWidth, room))
	}
	readonly property int rowWidth: header.othersWidth + header.sliderWidth
	// fitting_width(shrunk=True): the row, the scale icon in it, with the slider at its minimum. (While wrapped,
	// Python measures the row without the icon and adds the icon's invalid size hint, -1, and a spacing: 33 px less,
	// so a window between the two widths can flip between wrapped and not as it is laid out again. The width here
	// does not depend on the wrap, so the wrap holds still. With the controls' gaps it is 8 px less than Python's.)
	readonly property int smallestWidth: header.iconStep + sort.width - header.sliderUnderSort + header.flexibleMinimum
	readonly property bool countShown: header.width >= header.rowWidth + header.countWidth + header.spacing
	// The row's drawn part (the scale icon to the dropdown's face) is centred on centerX, set by the holder over the
	// albums' area, as far as the header allows: past the count, and no further right than Python's right-aligned
	// place (the user's choice; Python keeps it beside the window buttons). Wrapped, it stays right-aligned.
	property real centerX: NaN
	readonly property real rightmostLeft: header.width - header.rowWidth
	readonly property real leftmostLeft: header.countShown ? header.countWidth + header.spacing : 0
	readonly property real rowLeft: header.wrapped || isNaN(header.centerX) ? header.rightmostLeft
		: Math.max(Math.min(header.leftmostLeft, header.rightmostLeft), Math.min(header.rightmostLeft,
			Math.round(header.centerX - (header.rowWidth - header.controlHeadroom) / 2)))
	// Each control overlaps the one before it.
	readonly property real sortX: header.rowLeft + header.rowWidth - sort.width
	readonly property real sliderX: header.sortX + header.sliderUnderSort - header.sliderWidth
	readonly property real scaleX: header.sliderX - header.iconRoom

	Text {
		visible: header.countShown
		opacity: header.fade
		width: header.countWidth
		height: header.height
		topPadding: header.controlHeadroom
		verticalAlignment: Text.AlignVCenter
		text: header.countText
		color: Theme.text
		font.family: Theme.fontFamily
		font.pixelSize: Theme.mainFontSize
		font.bold: true
	}

	AlbumScaleIcon {
		id: icon
		opacity: header.fade
		layer.enabled: opacity < 1
		x: header.wrapped ? header.scaleX + header.controlHeadroom : header.scaleX
		y: header.wrapped ? header.wrappedIconY
			: header.controlHeadroom + Math.floor((header.height - header.controlHeadroom - height) / 2)
	}

	VolumeSlider {
		id: slider
		opacity: header.fade
		layer.enabled: opacity < 1
		interactive: header.interactive
		x: header.sliderX
		y: header.controlHeadroom + Math.floor((header.height - header.controlHeadroom - height) / 2)
		width: header.sliderWidth
		height: header.sliderHeight
		windowX: header.windowX + x
		viewWidth: header.viewWidth
		maxDepth: controls.titleDepthCap
		minimum: header.smallestScale
		maximum: header.largestScale
		value: appSettings.albumScale
		onMoved: (value) => appSettings.albumScale = value
	}

	SortDropdown {
		id: sort
		opacity: header.fade
		layer.enabled: opacity < 1
		interactive: header.interactive
		x: header.sortX
		y: Math.floor((header.height - height) / 2)
		height: header.sortHeight
		minimumWidth: header.sortMinimumWidth
		windowX: header.windowX + x
		viewWidth: header.viewWidth
		maxDepth: controls.titleDepthCap
		// The sort modes in the Python app's order (PlayerWindow's sort_albums items).
		options: [{label: "Alphabetical", mode: "alphabetical"}, {label: "Oldest", mode: "oldest"},
			{label: "Newest", mode: "newest"}, {label: "Custom", mode: "custom"}]
		currentIndex: Math.max(0, options.findIndex((option) => option.mode === appSettings.albumSort))
	}
}
