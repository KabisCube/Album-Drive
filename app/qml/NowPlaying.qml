import QtQuick

// The playing album's case under the file browser, with the "NOW PLAYING" heading and the track's title.
// Clicking the case opens the album.
Item {
	id: nowPlaying
	signal caseClicked()

	readonly property real headingHeight: Theme.nowPlayingHeadingFontSize * 2.2
	readonly property real titleHeight: Theme.nowPlayingFontSize * 2.2

	// The holder interface the case stage uses: where the case rests, and taking it there.
	property alias slot: caseSlot
	function adoptCase(albumCase) {
		albumCase.parent = caseSlot
		albumCase.x = 0
		albumCase.y = 0
		albumCase.width = Qt.binding(() => caseSlot.width)
		albumCase.height = Qt.binding(() => caseSlot.height)
		albumCase.angle = 0
		albumCase.opacity = 1
		albumCase.windowX = Qt.binding(() => { nowPlaying.width; nowPlaying.x; nowPlaying.y; return caseSlot.mapToItem(null, 0, 0).x })
		albumCase.windowY = Qt.binding(() => { nowPlaying.height; nowPlaying.x; nowPlaying.y; return caseSlot.mapToItem(null, 0, 0).y })
	}

	Text {
		id: heading
		width: parent.width
		height: nowPlaying.headingHeight
		horizontalAlignment: Text.AlignHCenter
		verticalAlignment: Text.AlignVCenter
		text: "::: NOW PLAYING :::"
		color: Theme.text
		font.family: Theme.fontFamily
		font.pixelSize: Theme.nowPlayingHeadingFontSize
	}

	Item {
		id: caseSlot
		readonly property real fittedWidth: Math.min(nowPlaying.width, (nowPlaying.height - nowPlaying.headingHeight - nowPlaying.titleHeight) / Theme.caseAspect)
		width: caseSlot.fittedWidth
		height: caseSlot.fittedWidth * Theme.caseAspect
		x: (nowPlaying.width - caseSlot.width) / 2
		y: nowPlaying.headingHeight
		MouseArea {
			anchors.fill: parent
			onClicked: nowPlaying.caseClicked()
		}
	}

	Text {
		anchors.top: caseSlot.bottom
		width: parent.width
		height: nowPlaying.titleHeight
		verticalAlignment: Text.AlignVCenter
		elide: Text.ElideRight
		text: playback.trackTitle
		color: Theme.text
		font.family: Theme.fontFamily
		font.pixelSize: Theme.nowPlayingFontSize
	}
}
