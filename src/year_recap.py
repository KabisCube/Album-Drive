"""The recap: a short run of pages like a music service's year in review.

An intro page, then the top album and the top song, then the total listening time.
The album and song pages take their colors from the #1's artwork and, when its file is on this device,
fade that music in while the page shows. Main playback fades out under it, and fades back in once the
recap's music has faded out at the end.
"""

from pathlib import Path

from PySide6.QtCore import QObject, QRectF, Qt, QUrl, QVariantAnimation
from PySide6.QtGui import QColor, QFontInfo, QPainter
from PySide6.QtMultimedia import QAudioOutput, QMediaPlayer
from PySide6.QtWidgets import QDialog, QGridLayout, QHBoxLayout, QLabel, QSizePolicy, QStackedWidget, QVBoxLayout, QWidget

from app_theme import artwork_theme_colors
from case_geometry import CASE_HEIGHT, CASE_WIDTH
from case_shell import CASE_DEPTH, fitted_case_rect, paint_cd_case
from file_paths import filesystem_path
from listening_stats import SECONDS_PER_MINUTE, listening_time
from responsive import ScreenFit, wrap_freely
from themes import ThemedButton
from window_frame import use_app_frame

# Window
RECAP_WIDTH = 500
RECAP_HEIGHT = 1000
TITLE_BAR_ROOM = 48

# Layout
SMALLEST_CASE_HEIGHT = 64
ROW_GAP = 12
HEADER_TOP_GAP = 4 * ROW_GAP
COLUMN_GAP = 14

# Text
HEADER_SCALE = 2.5
TITLE_SCALE = 2
NUMBER_SCALE = 3
MUTED_TEXT_MIX = .35

# Music
FADE_IN_MS = 2500
FADE_OUT_MS = 600
CLOSE_FADE_MS = 1500


def counted(count, word):
	return f'{count:,} {word}' + ('' if count == 1 else 's')


def plays_text(count):
	return counted(count, 'play')


def times_text(count):
	return {1: 'once', 2: 'twice'}.get(count, f'{count:,} times')


def period_name(summary):
	return str(summary.year) if summary.year else 'All time'


def total_text(summary):
	return f'{listening_time(summary.seconds)} · {plays_text(summary.plays)}'


def case_width_for(height):
	return round(height * CASE_WIDTH / CASE_HEIGHT) + 2 * CASE_DEPTH


def mixed(first, second, amount):
	first, second = QColor(first), QColor(second)
	return QColor.fromRgbF(*(a + (b - a) * amount for a, b in zip(first.getRgbF()[:3], second.getRgbF()[:3]))).name()


class CaseView(QWidget):
	def __init__(self, pixmap, key, header=None, parent=None):
		super().__init__(parent)
		self.pixmap = pixmap
		self.key = key
		self.header = header
		header_room = 0
		if header is not None:
			header.setParent(self)
			header_room = HEADER_TOP_GAP + header.sizeHint().height() + ROW_GAP
		self.setMinimumSize(case_width_for(SMALLEST_CASE_HEIGHT), SMALLEST_CASE_HEIGHT + 2 * CASE_DEPTH + header_room)
		self.setSizePolicy(QSizePolicy.Expanding, QSizePolicy.Expanding)

	def case_rect(self):
		if self.header is None:
			return fitted_case_rect(QRectF(self.rect()))
		header_room = HEADER_TOP_GAP + self.header.heightForWidth(self.width()) + ROW_GAP
		return fitted_case_rect(QRectF(self.rect()).adjusted(0, header_room, 0, 0), bottom=True)

	def resizeEvent(self, event):
		super().resizeEvent(event)
		if self.header is not None:
			self.header.setGeometry(0, HEADER_TOP_GAP, self.width(), self.header.heightForWidth(self.width()))

	def paintEvent(self, event):
		painter = QPainter(self)
		paint_cd_case(painter, self, self.case_rect(), self.pixmap, self.key)
		painter.end()


def plain_label(text, name=''):
	label = QLabel(text)
	label.setTextFormat(Qt.PlainText)
	label.setObjectName(name)
	label.setWordWrap(True)
	wrap_freely(label)
	return label


def centered_label(text, name=''):
	label = plain_label(text, name)
	label.setAlignment(Qt.AlignHCenter)
	return label


def big_label(text, scale):
	label = centered_label(text)
	label.ensurePolished()
	size = round(QFontInfo(label.font()).pixelSize() * scale)
	label.setStyleSheet(f'font-size: {size}px; font-weight: bold;')
	return label


class RunnersUp(QWidget):
	def __init__(self, entries, parent=None):
		super().__init__(parent)
		grid = QGridLayout(self)
		grid.setContentsMargins(0, 0, 0, 0)
		grid.setHorizontalSpacing(COLUMN_GAP)
		grid.setColumnStretch(1, 1)
		for row, entry in enumerate(entries):
			grid.addWidget(QLabel(f'{row + 2}'), row, 0, Qt.AlignTop)
			grid.addWidget(plain_label(f'{entry.name} · {entry.detail}' if entry.detail else entry.name), row, 1)


class RecapMusic(QObject):
	def __init__(self, host, parent=None):
		super().__init__(parent)
		self.host_player = host.player
		self.host_audio = host.audio
		self.host_volume = host.audio.volume()
		self.resume_host = False
		self.host_fade = QVariantAnimation(host)
		self.host_fade.setDuration(FADE_IN_MS)
		self.host_fade.valueChanged.connect(self.host_audio.setVolume)
		self.host_fade.finished.connect(self.host_faded)
		self.volume = host.audio.volume()
		self.audio = QAudioOutput(host.audio.device(), self)
		self.audio.setVolume(0)
		self.player = QMediaPlayer(self)
		self.player.setAudioOutput(self.audio)
		self.fade = QVariantAnimation(self)
		self.fade.valueChanged.connect(self.audio.setVolume)
		self.fade.finished.connect(self.faded)
		self.after_fade = None
		self.path = None

	def play(self, path):
		if not path or path == self.path or not filesystem_path(Path(path)).is_file():
			return
		if self.host_player.playbackState() == QMediaPlayer.PlayingState and not self.resume_host:
			self.resume_host = True
			self.fade_host(0)
		self.path = path
		if self.player.playbackState() == QMediaPlayer.PlayingState:
			self.fade_to(0, FADE_OUT_MS, self.start)
		else:
			self.start()

	def fade_host(self, volume):
		self.host_fade.stop()
		self.host_fade.setStartValue(self.host_audio.volume())
		self.host_fade.setEndValue(float(volume))
		self.host_fade.start()

	def host_faded(self):
		if self.host_fade.endValue() == 0:
			self.host_player.pause()
			self.host_audio.setVolume(self.host_volume)

	def fade_to(self, volume, duration, after=None):
		self.fade.stop()
		self.after_fade = after
		self.fade.setStartValue(self.audio.volume())
		self.fade.setEndValue(float(volume))
		self.fade.setDuration(duration)
		self.fade.start()

	def faded(self):
		after, self.after_fade = self.after_fade, None
		if after is not None:
			after()

	def start(self):
		self.player.setSource(QUrl.fromLocalFile(str(Path(self.path).resolve())))
		self.player.play()
		self.fade_to(self.volume, FADE_IN_MS)

	def fade_out(self, then):
		if self.player.playbackState() != QMediaPlayer.PlayingState:
			self.stop()
			then()
			return
		self.fade_to(0, CLOSE_FADE_MS, lambda: (self.stop(), then()))

	def stop(self):
		self.fade.stop()
		self.after_fade = None
		self.player.stop()
		self.player.setSource(QUrl())
		if not self.resume_host:
			self.host_fade.deleteLater()
			return
		self.resume_host = False
		if self.host_player.playbackState() != QMediaPlayer.PlayingState:
			self.host_audio.setVolume(0)
			self.host_player.play()
		self.host_fade.finished.connect(self.host_fade.deleteLater)
		self.fade_host(self.host_volume)


class RecapDialog(QDialog):
	def __init__(self, summary, host, parent=None):
		super().__init__(parent)
		use_app_frame(self)
		self.host = host
		self.setObjectName('recap')
		self.setWindowTitle(f'{period_name(summary)} recap')
		self.setAttribute(Qt.WA_DeleteOnClose)
		self.music = RecapMusic(host, self)
		self.closing = False
		self.looks = []
		outer = QVBoxLayout(self)
		self.pages = QStackedWidget()
		outer.addWidget(self.pages, 1)
		self.add_intro(summary)
		if summary.albums:
			self.add_winner('Your top album was', summary.albums, 'You played its songs')
		if summary.songs:
			self.add_winner('Your top song was', summary.songs, 'You played it')
		self.add_totals(summary)
		buttons = QHBoxLayout()
		self.back_button = ThemedButton('Back')
		self.back_button.clicked.connect(self.go_back)
		self.next_button = ThemedButton('Next')
		self.next_button.setDefault(True)
		self.next_button.clicked.connect(lambda: self.turn(1))
		buttons.addWidget(self.back_button)
		buttons.addWidget(self.next_button)
		outer.addLayout(buttons)
		self.turn(0)
		room = self.screen().availableGeometry().height() - TITLE_BAR_ROOM
		ScreenFit(self, RECAP_WIDTH, min(RECAP_HEIGHT, room))

	def add_page(self, colors, path=None):
		page = QWidget()
		layout = QVBoxLayout(page)
		layout.setContentsMargins(0, 0, 0, 0)
		layout.setSpacing(ROW_GAP)
		self.pages.addWidget(page)
		self.looks.append((colors, path))
		return layout

	def add_intro(self, summary):
		page = self.add_page(None)
		page.addStretch(1)
		page.addWidget(big_label(period_name(summary), NUMBER_SCALE))
		page.addWidget(big_label('Recap', TITLE_SCALE))
		page.addStretch(1)

	def add_winner(self, opening, entries, played):
		winner = entries[0]
		artwork = self.host.recap_artwork(winner)
		page = self.add_page(artwork_theme_colors(artwork) if artwork else None, winner.path)
		page.addWidget(CaseView(self.host.recap_case(winner, artwork), winner.folder,
			big_label(opening, HEADER_SCALE)), 1)
		page.addWidget(big_label(winner.name, TITLE_SCALE))
		if winner.detail:
			page.addWidget(centered_label(f'by {winner.detail}'))
		page.addWidget(centered_label(f'{played} {times_text(winner.count)}.', 'muted'))
		if entries[1:]:
			page.addSpacing(ROW_GAP)
			page.addWidget(RunnersUp(entries[1:]))

	def add_totals(self, summary):
		page = self.add_page(self.looks[-1][0])
		minutes = round(summary.seconds / SECONDS_PER_MINUTE)
		page.addStretch(1)
		page.addWidget(centered_label(f'In {summary.year} you listened for' if summary.year else 'You have listened for'))
		page.addWidget(big_label(counted(minutes, 'minute'), NUMBER_SCALE))
		page.addSpacing(ROW_GAP)
		page.addWidget(centered_label('to'))
		page.addWidget(big_label(counted(summary.different_songs, 'song'), NUMBER_SCALE))
		page.addStretch(1)

	def go_back(self):
		if self.pages.currentIndex() == 0:
			self.reject()
		else:
			self.turn(-1)

	def turn(self, step):
		index = self.pages.currentIndex() + step
		if index >= self.pages.count():
			self.accept()
			return
		self.pages.setCurrentIndex(index)
		first, last = index == 0, index == self.pages.count() - 1
		self.back_button.setText('Dismiss' if first else 'Back')
		self.next_button.setText('Check it out' if first else 'Done' if last else 'Next')
		colors, path = self.looks[index]
		self.apply_colors(colors)
		self.music.play(path)

	def apply_colors(self, colors):
		if colors is None:
			self.setStyleSheet('')
			self.back_button.setProperty('faceColor', None)
			self.back_button.setProperty('faceTextColor', None)
			self.next_button.setProperty('faceColor', None)
			self.next_button.setProperty('faceTextColor', None)
			self.next_button.setProperty('themeRole', 'highlight')
		else:
			background, text = colors['themeBackground'], colors['textColor']
			muted = mixed(text, background, MUTED_TEXT_MIX)
			self.setStyleSheet(f'#recap {{ background: {background}; }} #recap QStackedWidget, #recap QStackedWidget > QWidget, '
							f'#recap QStackedWidget QWidget {{ background: transparent; }} QLabel {{ color: {text}; }} '
							f'QLabel#muted {{ color: {muted}; }}')
			self.back_button.setProperty('faceColor', colors['themeAccent'])
			self.back_button.setProperty('faceTextColor', colors['themeBackgroundAccent'])
			# Like any highlighted button, its text takes the accent, here the page's own.
			self.next_button.setProperty('faceColor', colors['themeHighlight'])
			self.next_button.setProperty('faceTextColor', colors['themeAccent'])
		self.back_button.update()
		self.next_button.update()

	def done(self, result):
		if self.closing:
			return
		self.closing = True
		self.back_button.setEnabled(False)
		self.next_button.setEnabled(False)
		self.music.fade_out(lambda: super(RecapDialog, self).done(result))
