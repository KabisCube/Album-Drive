import QtQuick
import "ListeningText.js" as Words

// year_recap.RecapDialog: a short run of pages like a music service's year in review. An intro page, then the top
// album and the top song, then the total listening time. The album and song pages take their colours from the #1's
// artwork and, when its file is on this device, fade that music in while the page shows (RecapMusic); playback fades
// out under it, and back in once the recap's music has faded out at the end (done).
FramedWindow {
	id: recap
	// A ListeningStats summary.
	required property var summary

	title: Words.periodName(recap.summary) + " recap"
	holdsFinish: true
	// RECAP_WIDTH, and RECAP_HEIGHT or the screen's available height less TITLE_BAR_ROOM (ScreenFit keeps it on the
	// screen).
	readonly property real preferredWidth: 500
	readonly property real preferredHeight: 1000
	readonly property real titleBarRoom: 48
	readonly property size screenRoom: windowPlace.availableSize(recap.transientParent)
	width: Math.min(recap.preferredWidth, recap.screenRoom.width)
	height: Math.min(recap.preferredHeight, recap.screenRoom.height - recap.titleBarRoom, recap.screenRoom.height)
	minimumWidth: recap.contentLeft + recap.contentRight + 2 * recap.layoutMargin + recap.buttonsLeastWidth
	minimumHeight: recap.contentTop + recap.contentBottom + 2 * recap.layoutMargin + recap.pagesLeastHeight
		+ recap.spacing + recap.buttonLeastHeight
	onWidthChanged: recapFactory.setView(recap.width, recap.height)
	onHeightChanged: recapFactory.setView(recap.width, recap.height)

	// The layouts: the dialog's margins (a top-level layout's) and its spacing, the pages' ROW_GAP, HEADER_TOP_GAP and
	// the runners-up's COLUMN_GAP; the text scales (HEADER_SCALE, TITLE_SCALE, NUMBER_SCALE) and MUTED_TEXT_MIX.
	readonly property real layoutMargin: 11
	readonly property real spacing: 6
	readonly property real rowGap: 12
	readonly property real headerTopGap: 4 * recap.rowGap
	readonly property real columnGap: 14
	readonly property real headerScale: 2.5
	readonly property real titleScale: 2
	readonly property real numberScale: 3
	readonly property real mutedTextMix: 0.35
	// CaseView's least size: SMALLEST_CASE_HEIGHT with CASE_DEPTH above and below.
	readonly property real smallestCaseHeight: 64
	readonly property real caseDepth: 6

	readonly property real left: recap.contentLeft + recap.layoutMargin
	readonly property real top: recap.contentTop + recap.layoutMargin
	readonly property real innerWidth: Math.max(0, recap.width - recap.left - recap.contentRight - recap.layoutMargin)
	readonly property real bottom: recap.height - recap.contentBottom - recap.layoutMargin

	// big_label: the main font's size times the scale, bold.
	function bigSize(scale) {
		return Words.pythonRound(Theme.mainFontSize * scale)
	}
	// A word-wrapped label's height (heightForWidth) across the page's width, in the main font or a big one.
	function textHeight(text, pixelSize, bold, width) {
		return controls.wrappedTextHeight(text, Theme.fontFamily, pixelSize, width === undefined ? recap.innerWidth : width,
			bold)
	}
	function plainHeight(text, width) {
		return recap.textHeight(text, Theme.mainFontSize, Theme.interfaceBold, width)
	}
	function bigHeight(text, scale) {
		return recap.textHeight(text, recap.bigSize(scale), true)
	}

	// The pages (add_intro, add_winner, add_totals), each with its look: the artwork's colours (or none, for the
	// default theme) and the music to play while it shows.
	readonly property var pages: {
		const pages = [{kind: "intro", colors: null, path: ""}]
		const winner = (opening, entries, played) => {
			const first = entries[0]
			const album = recapAlbums.album(first.folder, first.path)
			pages.push({kind: "winner", opening: opening, entry: first, runnersUp: entries.slice(1), played: played,
				album: album, colors: album.colors ?? null, path: first.path})
		}
		if (recap.summary.albums.length > 0)
			winner("Your top album was", recap.summary.albums, "You played its songs")
		if (recap.summary.songs.length > 0)
			winner("Your top song was", recap.summary.songs, "You played it")
		pages.push({kind: "totals", colors: pages[pages.length - 1].colors, path: ""})
		return pages
	}
	property int pageIndex: 0
	readonly property var page: recap.pages[recap.pageIndex]
	readonly property var colors: recap.page.colors

	// apply_colors: a page with colours sets the window's background and its labels' colour (muted ones mixed toward
	// the background); the buttons take faces from them.
	function mixed(first, second, amount) {
		return Qt.rgba(first.r + (second.r - first.r) * amount, first.g + (second.g - first.g) * amount,
			first.b + (second.b - first.b) * amount, 1)
	}
	readonly property color labelColor: recap.colors !== null ? recap.colors.text : Theme.text
	readonly property color mutedColor: recap.colors !== null
		? recap.mixed(Qt.color(recap.colors.text), Qt.color(recap.colors.background), recap.mutedTextMix) : Theme.text
	baseColor: recap.colors !== null ? recap.colors.background : Theme.background
	titleColor: recap.labelColor

	// turn: past the last page the recap is done; each page plays its music.
	function turn(step) {
		const index = recap.pageIndex + step
		if (index >= recap.pages.length) {
			recap.accept()
			return
		}
		recap.pageIndex = index
		recapMusic.play(recap.page.path)
	}
	function goBack() {
		if (recap.pageIndex === 0)
			recap.reject()
		else
			recap.turn(-1)
	}
	// done: the buttons stop, the music fades out, and then the window closes.
	property bool closing: false
	property bool result: false
	onFinishAsked: (accepted) => {
		if (recap.closing)
			return
		recap.closing = true
		recap.result = accepted
		recapMusic.fadeOut()
	}
	Connections {
		target: recapMusic
		enabled: recap.closing
		function onFadedOut() { recap.finishNow(recap.result) }
	}
	Component.onCompleted: {
		recapFactory.setView(recap.width, recap.height)
		recapMusic.begin()
		recap.turn(0)
	}

	// QDialog's keys: Escape rejects; Enter presses the default button (Next) unless a button has the focus, which
	// presses itself.
	Shortcut {
		sequences: [StandardKey.Cancel, "Back"]
		onActivated: recap.reject()
	}
	Shortcut {
		sequences: ["Return", "Enter"]
		enabled: !backButton.activeFocus && !nextButton.activeFocus && nextButton.enabled
		onActivated: recap.turn(1)
	}

	// The buttons: a ThemedButton's height (shrinking toward the face's own when the window is shorter than its
	// pages and buttons ask for, as measured from the Python app, whose pages keep their least height); QHBoxLayout
	// with equal stretch.
	readonly property real buttonHeight: Theme.scaledButton(Theme.buttonFaceBase) + Theme.controlHeadroom + 2 * Theme.buttonShadow
	readonly property real buttonLeastHeight: Theme.scaledButton(Theme.buttonFaceBase)
	readonly property real shownButtonHeight: Math.max(recap.buttonLeastHeight, Math.min(recap.buttonHeight,
		recap.bottom - recap.top - recap.pagesLeastHeight - recap.spacing))
	readonly property real buttonsTop: recap.bottom - recap.shownButtonHeight
	readonly property real pagesHeight: Math.max(0, recap.buttonsTop - recap.spacing - recap.top)
	// ThemedButton.sizeHint's width, which is also its least.
	function buttonWidth(text) {
		return Theme.scaledButton(controls.textAdvance(text, Theme.fontFamily, Theme.buttonFontSize, true)
			+ recap.buttonTextRoom) + 2 * Theme.controlHeadroom
	}
	readonly property real buttonTextRoom: 40
	readonly property real buttonsLeastWidth: recap.buttonWidth(backButton.text) + recap.spacing
		+ recap.buttonWidth(nextButton.text)
	function cellLeft(index) {
		const share = (recap.innerWidth - recap.spacing) / 2
		return Math.round(index * (share + recap.spacing))
	}
	function cellWidth(index) {
		const share = (recap.innerWidth - recap.spacing) / 2
		return Math.round(index * (share + recap.spacing) + share) - recap.cellLeft(index)
	}
	readonly property int buttonTextSize: Math.min(backButton.fittedSize, nextButton.fittedSize)

	// Each page's least height (the stack's is the tallest's); a winner page's case view at its least.
	function caseHeaderRoom(page) {
		return recap.headerTopGap + recap.bigHeight(page.opening, recap.headerScale) + recap.rowGap
	}
	function runnersUpHeight(page) {
		let height = 0
		const numberWidth = recap.numberColumnWidth(page)
		for (const [index, entry] of page.runnersUp.entries())
			height += (index > 0 ? recap.spacing : 0) + recap.runnerRowHeight(entry, numberWidth)
		return height
	}
	function numberColumnWidth(page) {
		let width = 0
		for (let index = 0; index < page.runnersUp.length; ++index)
			width = Math.max(width, controls.labelWidth(String(index + 2), Theme.fontFamily, Theme.mainFontSize,
				Theme.interfaceBold))
		return width
	}
	function runnerText(entry) {
		return entry.detail !== "" ? entry.name + " · " + entry.detail : entry.name
	}
	function runnerRowHeight(entry, numberWidth) {
		return Math.max(recap.placeHeight,
			recap.plainHeight(recap.runnerText(entry), recap.innerWidth - numberWidth - recap.columnGap))
	}
	// A place's label: one line, as tall as a QLabel's sizeHint (a pixel taller than the font's line).
	readonly property real placeHeight: recap.plainHeight("2")
	// A winner page below its case view: the name, "by" its detail, how often, and the runners-up.
	function winnerTextHeight(page) {
		let height = recap.rowGap + recap.bigHeight(page.entry.name, recap.titleScale)
		if (page.entry.detail !== "")
			height += recap.rowGap + recap.plainHeight("by " + page.entry.detail)
		height += recap.rowGap + recap.plainHeight(recap.playedText(page))
		if (page.runnersUp.length > 0)
			height += 2 * recap.rowGap + recap.runnersUpHeight(page)
		return height
	}
	function playedText(page) {
		return page.played + " " + Words.timesText(page.entry.count) + "."
	}
	function totalsLines(page) {
		const minutes = Words.pythonRound(recap.summary.seconds / Words.secondsPerMinute)
		const year = recap.summary.year
		return {opening: year !== null && year !== undefined && year !== 0 ? "In " + year + " you listened for"
			: "You have listened for", minutes: Words.counted(minutes, "minute"),
			songs: Words.counted(recap.summary.differentSongs, "song")}
	}
	function fixedHeight(page) {
		if (page.kind === "intro")
			return recap.bigHeight(Words.periodName(recap.summary), recap.numberScale) + recap.rowGap
				+ recap.bigHeight("Recap", recap.titleScale)
		if (page.kind === "totals") {
			const lines = recap.totalsLines(page)
			return recap.plainHeight(lines.opening) + recap.rowGap + recap.bigHeight(lines.minutes, recap.numberScale)
				+ 2 * recap.rowGap + recap.plainHeight("to") + recap.rowGap + recap.bigHeight(lines.songs, recap.numberScale)
		}
		return recap.smallestCaseHeight + 2 * recap.caseDepth + recap.caseHeaderRoom(page) + recap.winnerTextHeight(page)
	}
	readonly property real pagesLeastHeight: Math.max(...recap.pages.map(page => recap.fixedHeight(page)))

	// The page showing.
	Loader {
		id: pageLoader
		x: recap.left
		y: recap.top
		width: recap.innerWidth
		height: recap.pagesHeight
		sourceComponent: recap.page.kind === "intro" ? introPage : recap.page.kind === "totals" ? totalsPage : winnerPage
	}

	component RecapLabel: Text {
		property real textScale: 0
		property bool muted: false
		readonly property bool big: textScale > 0
		width: parent.width
		height: recap.textHeight(text, font.pixelSize, font.bold, width)
		horizontalAlignment: Text.AlignHCenter
		verticalAlignment: Text.AlignVCenter
		wrapMode: Text.Wrap
		textFormat: Text.PlainText
		color: muted ? recap.mutedColor : recap.labelColor
		font.family: Theme.fontFamily
		font.pixelSize: big ? recap.bigSize(textScale) : Theme.mainFontSize
		font.bold: big || Theme.interfaceBold
	}

	// add_intro: the period and "Recap" between equal stretches (the top one takes an odd pixel, as QBoxLayout's).
	Component {
		id: introPage
		Item {
			id: intro
			readonly property real freeTop: Math.ceil(Math.max(0, intro.height - recap.fixedHeight(recap.page)) / 2)
			RecapLabel {
				id: period
				objectName: "period"
				y: intro.freeTop
				textScale: recap.numberScale
				text: Words.periodName(recap.summary)
			}
			RecapLabel {
				objectName: "recapWord"
				y: period.y + period.height + recap.rowGap
				textScale: recap.titleScale
				text: "Recap"
			}
		}
	}

	// add_totals: the minutes and the songs between equal stretches, "to" after a ROW_GAP spacer.
	Component {
		id: totalsPage
		Item {
			id: totals
			readonly property var lines: recap.totalsLines(recap.page)
			readonly property real freeTop: Math.ceil(Math.max(0, totals.height - recap.fixedHeight(recap.page)) / 2)
			RecapLabel {
				id: opening
				objectName: "opening"
				y: totals.freeTop
				text: totals.lines.opening
			}
			RecapLabel {
				id: minutes
				objectName: "minutes"
				y: opening.y + opening.height + recap.rowGap
				textScale: recap.numberScale
				text: totals.lines.minutes
			}
			RecapLabel {
				id: toWord
				objectName: "to"
				y: minutes.y + minutes.height + 2 * recap.rowGap
				text: "to"
			}
			RecapLabel {
				objectName: "songs"
				y: toWord.y + toWord.height + recap.rowGap
				textScale: recap.numberScale
				text: totals.lines.songs
			}
		}
	}

	// add_winner: the case view (CaseView, taking the room left: its header label HEADER_TOP_GAP down, the case
	// fitted below it on its floor), the name, "by" its detail, how often, and after a ROW_GAP spacer the runners-up
	// (RunnersUp: their places, top-aligned in a column as wide as the widest, and their names).
	Component {
		id: winnerPage
		Item {
			id: winner
			readonly property var page: recap.page
			readonly property real caseViewHeight: Math.max(0, winner.height - recap.winnerTextHeight(winner.page))
			readonly property real headerRoom: recap.caseHeaderRoom(winner.page)
			// The light's field: paint_case_finish lights its painter's device, here the case view, divided by its pixel
			// ratio (right for a pixmap, whose size is in device pixels; a widget's is not, so on a screen scaled past 1x
			// the Python app's field is the case view shrunk toward its top left, and that is what it shows).
			readonly property real pixelRatio: (recap.width, recap.screen, windowPlace.pixelRatio(recap))
			readonly property size caseView: Qt.size(winner.width / winner.pixelRatio, winner.caseViewHeight / winner.pixelRatio)
			onCaseViewChanged: recapLight.setView(winner.caseView.width, winner.caseView.height)
			Component.onCompleted: recapLight.setView(winner.caseView.width, winner.caseView.height)
			readonly property rect caseRect: openLayout.fittedCase(Qt.rect(0, winner.headerRoom, winner.width,
				Math.max(0, winner.caseViewHeight - winner.headerRoom)), true)
			RecapLabel {
				id: header
				objectName: "header"
				y: recap.headerTopGap
				textScale: recap.headerScale
				text: winner.page.opening
			}
			AlbumCase {
				objectName: "case"
				x: winner.caseRect.x
				y: winner.caseRect.y
				width: winner.caseRect.width
				height: winner.caseRect.height
				visible: winner.caseRect.width > 0 && winner.caseRect.height > 0
				windowX: pageLoader.x + x
				windowY: pageLoader.y + y
				key: winner.page.album.key
				trayColor: winner.page.album.trayColor
				artworkUrl: winner.page.album.artworkUrl
				caseColors: recapFactory.palette(Theme.background)
				caseFactory: recapFactory
				lightFactory: recapLight
				lightX: x
				lightY: y
			}
			RecapLabel {
				id: name
				objectName: "name"
				y: winner.caseViewHeight + recap.rowGap
				textScale: recap.titleScale
				text: winner.page.entry.name
			}
			RecapLabel {
				id: detail
				objectName: "detail"
				visible: winner.page.entry.detail !== ""
				y: name.y + name.height + recap.rowGap
				height: visible ? recap.plainHeight(text) : 0
				text: "by " + winner.page.entry.detail
			}
			RecapLabel {
				id: played
				objectName: "played"
				y: (detail.visible ? detail.y + detail.height : name.y + name.height) + recap.rowGap
				muted: true
				text: recap.playedText(winner.page)
			}
			Item {
				id: runnersUp
				objectName: "runnersUp"
				readonly property real numberWidth: recap.numberColumnWidth(winner.page)
				visible: winner.page.runnersUp.length > 0
				y: played.y + played.height + 2 * recap.rowGap
				width: winner.width
				height: recap.runnersUpHeight(winner.page)
				Column {
					spacing: recap.spacing
					Repeater {
						model: winner.page.runnersUp
						delegate: Item {
							id: row
							required property var modelData
							required property int index
							width: runnersUp.width
							height: recap.runnerRowHeight(row.modelData, runnersUp.numberWidth)
							Text {
								objectName: "place"
								width: runnersUp.numberWidth
								height: recap.placeHeight
								verticalAlignment: Text.AlignVCenter
								text: String(row.index + 2)
								color: recap.labelColor
								font.family: Theme.fontFamily
								font.pixelSize: Theme.mainFontSize
								font.bold: Theme.interfaceBold
							}
							Text {
								objectName: "runnerUp"
								x: runnersUp.numberWidth + recap.columnGap
								width: row.width - x
								height: row.height
								verticalAlignment: Text.AlignVCenter
								wrapMode: Text.Wrap
								textFormat: Text.PlainText
								text: recap.runnerText(row.modelData)
								color: recap.labelColor
								font.family: Theme.fontFamily
								font.pixelSize: Theme.mainFontSize
								font.bold: Theme.interfaceBold
							}
						}
					}
				}
			}
		}
	}

	// Back (Dismiss on the first page) and Next (Check it out first, Done last; the default button, highlighted). On a
	// page with colours Back's face is the page's accent with its background accent's text, and Next's the page's
	// highlight with its accent's text, as any highlighted button's text takes the accent.
	RaisedButton {
		id: backButton
		objectName: "back"
		readonly property int fittedSize: controls.fittedButtonTextSize(text, Theme.fontFamily, Theme.buttonFontSize,
			shapes.faceRect, false, Theme.interfaceBold)
		x: recap.left + recap.cellLeft(0)
		y: recap.buttonsTop
		width: recap.cellWidth(0)
		height: recap.shownButtonHeight
		text: recap.pageIndex === 0 ? "Dismiss" : "Back"
		textSize: recap.buttonTextSize
		enabled: !recap.closing
		ownFaceColor: recap.colors !== null ? recap.colors.accent : "transparent"
		ownTextColor: recap.colors !== null ? recap.colors.backgroundAccent : "transparent"
		windowX: x
		viewWidth: recap.width
		onClicked: recap.goBack()
	}
	RaisedButton {
		id: nextButton
		objectName: "next"
		readonly property int fittedSize: controls.fittedButtonTextSize(text, Theme.fontFamily, Theme.buttonFontSize,
			shapes.faceRect, false, Theme.interfaceBold)
		x: recap.left + recap.cellLeft(1)
		y: recap.buttonsTop
		width: recap.cellWidth(1)
		height: recap.shownButtonHeight
		text: recap.pageIndex === 0 ? "Check it out" : recap.pageIndex === recap.pages.length - 1 ? "Done" : "Next"
		textSize: recap.buttonTextSize
		highlighted: true
		enabled: !recap.closing
		ownFaceColor: recap.colors !== null ? recap.colors.highlight : "transparent"
		ownTextColor: recap.colors !== null ? recap.colors.accent : "transparent"
		windowX: x
		viewWidth: recap.width
		onClicked: recap.turn(1)
	}
}
