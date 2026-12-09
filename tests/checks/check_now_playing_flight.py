import os
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch

os.environ['QT_QPA_PLATFORM'] = 'offscreen'

from PIL import Image
from PySide6.QtCore import QAbstractAnimation, QPoint, QPointF, QRectF, QSettings, Qt
from PySide6.QtTest import QTest
from PySide6.QtWidgets import QApplication

from main import NOW_PLAYING_LANDING_SHARE, PlayerWindow
from test_library import make_wave
from waiting import wait_for_saved_library, wait_until

TOLERANCE = 1
WINDOW_SIZE = (1400, 900)

app = QApplication([])
app.setStyle('Fusion')


def close(first, second):
	return all(abs(a - b) <= TOLERANCE for a, b in ((first.x(), second.x()), (first.y(), second.y()),
													(first.width(), second.width()), (first.height(), second.height())))


def presentation_case(presentation):
	front = presentation.front
	return front.image_rect().translated(QPointF(front.mapToGlobal(QPoint())))


with TemporaryDirectory() as directory:
	root = Path(directory) / 'Music'
	for name, color in (('Playing', '#c04040'), ('Other', '#4060c0')):
		make_wave(root / name / '1.wav')
		Image.new('RGB', (64, 64), color).save(root / name / 'cover.png')
	settings = QSettings(str(Path(directory) / 'settings.ini'), QSettings.IniFormat)
	settings.setValue('folder', str(root))
	settings.setValue('browser_root', str(root))
	settings.setValue('welcome_complete', True)
	settings.setValue('button_sound_volume', 0)
	window = PlayerWindow(settings)
	try:
		window.resize(*WINDOW_SIZE)
		window.show()
		wait_for_saved_library(window)
		wait_until(lambda: len(window.albums) == 2 and not window.scanners)
		playing = next(album for album in window.albums if album.folder.name == 'Playing')
		other = next(album for album in window.albums if album.folder.name == 'Other')
		presentation = window.album_presentation
		with patch('main.play_case_sound'):
			window.play_album(playing, 0)
			window.player.pause()
			window.set_now_playing_height(window.now_playing_limits()[1])
			wait_until(lambda: window.now_playing_case_placement(NOW_PLAYING_LANDING_SHARE) is not None)
			resting = window.now_playing_case_placement()
			window.open_now_playing_album()
			animation = presentation.animation
			animation.pause()
			animation.setCurrentTime(0)
			layer = window.cover_layer
			assert layer.isVisible() and window.cover.flight_hidden
			assert close(layer.rect_on_screen, resting), (layer.rect_on_screen, resting)
			assert presentation.front.drawn_elsewhere
			assert window.grid.suppressed_album is None, 'the grid keeps its copy when the case comes from Now Playing'
			animation.setCurrentTime(animation.duration())
			animation.stop()
			presentation.finish()
			assert not layer.isVisible() and not window.cover.flight_hidden
			assert window.cover.opened_elsewhere, 'Now Playing stays blank while its album is open'
			open_case = presentation_case(presentation)
			window.close_album()
			flight = window.case_flights[playing.folder]
			assert flight.parentWidget() is window, 'the playing album flies back into Now Playing'
			assert window.cover.flight_hidden and not window.grid.flying_albums
			assert close(flight.case_on_screen(), open_case)
			flight.animation.pause()
			flight.animation.setCurrentTime(flight.animation.duration())
			assert close(flight.case_on_screen(), resting), (flight.case_on_screen(), resting)
			flight.animation.resume()
			wait_until(lambda: not window.case_flights)
			assert not window.cover.flight_hidden and not window.cover.opened_elsewhere
			window.open_now_playing_album()
			animation.pause()
			animation.setCurrentTime(animation.duration() // 4)
			window.close_album()
			assert not layer.isVisible() and window.cover.flight_hidden, 'Esc mid-flight hands the case to the flight back'
			window.open_now_playing_album()
			assert layer.isVisible() and window.cover.flight_hidden, 'clicking again picks the case up mid-air'
			animation.setCurrentTime(animation.duration())
			animation.stop()
			presentation.finish()
			assert not window.cover.flight_hidden
			window.close_album()
			wait_until(lambda: not window.case_flights)
			slot = window.album_index(playing)
			assert window.grid.album_away(slot), 'the playing album has no copy in the grid while it sits in Now Playing'
			slot_center = window.grid.visualItemRect(next(window.grid.item(row) for row in range(window.grid.count())
				if window.grid.item(row).data(Qt.UserRole) == slot)).center()
			QTest.mouseClick(window.grid.viewport(), Qt.LeftButton, pos=slot_center)
			assert window.viewed_album is None and window.case_flights == {}, 'its blank grid slot does nothing when clicked'
			window.show_album(playing)
			assert layer.isVisible(), 'its empty grid slot opens the case out of Now Playing'
			wait_until(lambda: animation.state() != QAbstractAnimation.Running)
			window.close_album()
			assert window.case_flights[playing.folder].parentWidget() is window
			wait_until(lambda: not window.case_flights)
			assert window.grid.album_away(slot) and slot not in window.grid.album_opacity, 'the grid slot stays empty'
			window.set_now_playing_height(window.now_playing_limits()[0])
			wait_until(lambda: window.now_playing_case_placement() is None)
			assert not window.grid.album_away(slot), 'a hidden Now Playing puts the album back in the grid'
			window.show_album(playing)
			wait_until(lambda: animation.state() != QAbstractAnimation.Running)
			window.close_album()
			assert window.case_flights[playing.folder].parentWidget() is window.library_pages, 'a hidden Now Playing falls back to the grid'
			wait_until(lambda: not window.case_flights)
			window.show_album(other)
			assert not window.cover.opened_elsewhere, 'another open album leaves Now Playing alone'
			wait_until(lambda: animation.state() != QAbstractAnimation.Running)
			window.close_album()
			flight = window.case_flights[other.folder]
			assert flight.parentWidget() is window.library_pages and not window.cover.flight_hidden
			wait_until(lambda: not window.case_flights)
			window.set_now_playing_height(window.now_playing_limits()[1])
			wait_until(lambda: window.now_playing_case_placement(NOW_PLAYING_LANDING_SHARE) is not None)
			leaving = window.now_playing_case_placement()
			window.play_album(other, 0)
			window.player.pause()
			flight = window.case_flights[playing.folder]
			assert not flight.into_now_playing and slot in window.grid.flying_albums, 'the previous album flies back to its grid slot'
			assert close(flight.start, leaving) and close(flight.end, window.grid_case_placement(playing)[0])
			arriving = window.case_flights[other.folder]
			assert arriving.into_now_playing and window.cover.flight_hidden, 'the new album flies into Now Playing'
			assert close(arriving.start, window.grid_case_placement(other)[0]) and close(arriving.end, leaving)
			assert window.grid.album_away(window.album_index(other))
			wait_until(lambda: not window.case_flights)
			assert not window.grid.album_away(slot) and slot not in window.grid.flying_albums and not window.cover.flight_hidden
			window.show_album(playing)
			wait_until(lambda: animation.state() != QAbstractAnimation.Running)
			window.play_album(playing, 0)
			window.player.pause()
			flight = window.case_flights[other.folder]
			assert not flight.into_now_playing and close(flight.start, leaving), 'playing from the open album still sends the old one home'
			assert playing.folder not in window.case_flights and window.cover.opened_elsewhere
			wait_until(lambda: not window.case_flights)
			window.close_album()
			wait_until(lambda: not window.case_flights)
			window.scan(root / 'Other')
			wait_until(lambda: not window.scanners and [album.folder for album in window.albums] == [other.folder])
			window.set_now_playing_height(window.now_playing_limits()[1])
			wait_until(lambda: window.now_playing_case_placement(NOW_PLAYING_LANDING_SHARE) is not None)
			window.open_now_playing_album()
			wait_until(lambda: animation.state() != QAbstractAnimation.Running)
			window.close_album()
			assert window.viewed_album is None and not window.album_page.isVisible(), 'closes when the grid shows another folder'
			wait_until(lambda: not window.case_flights)
			assert not window.cover.flight_hidden and not window.cover.opened_elsewhere
			name_row = window.tree.visualRect(window.files.index(str(playing.folder)))
			window.play_album(other, 0)
			window.player.pause()
			flight = window.case_flights[playing.folder]
			name_on_screen = QRectF(name_row).translated(QPointF(window.tree.viewport().mapToGlobal(QPoint())))
			assert name_on_screen.contains(flight.end.center()) and flight.end.height() <= name_row.height(), 'without its folder open, it shrinks into the folder name'
			assert flight.end_opacity == 0
			wait_until(lambda: not window.case_flights)
	finally:
		window.close()
		wait_until(lambda: not window.scanners)
print('PASS: the playing album flies between Now Playing and the open view, picks up mid-air, and other albums still use the grid')
