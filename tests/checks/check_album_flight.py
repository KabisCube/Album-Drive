import os
import tempfile
from io import BytesIO
from pathlib import Path

os.environ['QT_QPA_PLATFORM'] = 'offscreen'

from PIL import Image
from PySide6.QtCore import QPoint, QPointF, QRectF, QSettings, Qt
from PySide6.QtTest import QTest
from PySide6.QtWidgets import QApplication

from case_shell import fitted_case_rect
from main import ALBUM_BACKDROP_OPACITY, PlayerWindow
from open_case import CASE_FLIGHT_MS, FLIGHT_MS, PAPER_DELAY_MS, case_duration
from theme_settings import NumericSlider
from themes import CASE_SPEED_INSTANT
from test_library import make_wave
from waiting import wait_for_saved_library, wait_until

ALBUM_COLORS = ('#c04040', '#40a060', '#4060c0', '#c0a040')
MIDWAY = CASE_FLIGHT_MS / FLIGHT_MS / 2
TOLERANCE = 1
HOVER_MS = 400
PRESS_MS = 150
SLOWEST_SPEED = 50


def artwork(color):
	data = BytesIO()
	Image.new('RGB', (64, 64), color).save(data, format='PNG')
	return data.getvalue()


def close(first, second):
	return all(abs(a - b) <= TOLERANCE for a, b in zip(first.getRect(), second.getRect()))


def case_on_screen(presentation):
	front = presentation.front
	return front.image_rect().translated(QPointF(front.mapToGlobal(QPoint())))


app = QApplication([])
with tempfile.TemporaryDirectory() as directory:
	root = Path(directory)
	for index, color in enumerate(ALBUM_COLORS):
		make_wave(root / 'Music' / f'Album {index}' / '1.wav', f'Song {index}', 1, artwork(color))
	settings = QSettings(str(root / 'settings.ini'), QSettings.IniFormat)
	settings.setValue('folder', str(root / 'Music'))
	settings.setValue('button_sound_volume', 0)
	window = PlayerWindow(settings)
	window.resize(1200, 800)
	window.show()
	wait_for_saved_library(window)
	wait_until(lambda: len(window.albums) == len(ALBUM_COLORS) and not window.scanners)
	item = window.grid.item(1)
	cell = window.grid.visualRect(window.grid.indexFromItem(item))
	QTest.mouseMove(window.grid.viewport(), cell.center())
	QTest.qWait(HOVER_MS)
	QTest.mousePress(window.grid.viewport(), Qt.LeftButton, pos=cell.center())
	QTest.qWait(PRESS_MS)
	for animation in [*window.grid.animations.values(), *window.grid.tilt_animations.values()]:
		animation.stop()
	cell = window.grid.visualRect(window.grid.indexFromItem(item))
	grid_case, grid_angle = window.grid.case_geometry(cell, 1)
	grid_case = grid_case.translated(QPointF(window.grid.viewport().mapToGlobal(QPoint())))
	presentation = window.album_presentation
	QTest.mouseRelease(window.grid.viewport(), Qt.LeftButton, pos=cell.center())
	animation = presentation.animation
	animation.pause()
	animation.setCurrentTime(0)
	assert close(case_on_screen(presentation), grid_case), (case_on_screen(presentation), grid_case)
	assert abs(presentation.front.flight_angle - grid_angle) < .01
	assert not presentation.booklet.isVisible()
	animation.setCurrentTime(PAPER_DELAY_MS // 2)
	assert presentation.progress == 0
	animation.setCurrentTime(round(animation.duration() * MIDWAY))
	middle = case_on_screen(presentation)
	assert not close(middle, grid_case)
	assert presentation.progress > 0, 'the track list starts before the case lands'
	animation.setCurrentTime(animation.duration())
	animation.stop()
	presentation.finish()
	landed = case_on_screen(presentation)
	front = presentation.front
	assert front.flight_rect is None and front.flight_angle == 0
	assert close(landed, fitted_case_rect(QRectF(front.rect())).translated(QPointF(front.mapToGlobal(QPoint()))))
	assert min(grid_case.left(), landed.left()) <= middle.left() <= max(grid_case.left(), landed.left())
	assert presentation.booklet.isVisible() and presentation.progress == 1
	wait_until(lambda: window.view_fade is None)
	assert abs(window.library_opacity.opacity() - ALBUM_BACKDROP_OPACITY) < .01
	cell = window.grid.visualRect(window.grid.indexFromItem(item))
	resting_case = window.grid.case_geometry(cell, 1)[0].translated(QPointF(window.grid.viewport().mapToGlobal(QPoint())))
	open_case = case_on_screen(presentation)
	QTest.mouseClick(presentation, Qt.LeftButton, pos=QPoint(2, 2))
	assert window.viewed_album is None and not window.album_page.isVisible()
	flight = window.case_flights[window.albums[1].folder]
	assert close(flight.case_on_screen(), open_case)
	assert 1 in window.grid.flying_albums
	flight.animation.pause()
	assert flight.paper_out() == 1
	flight.animation.setCurrentTime(round(flight.case_delay_ms))
	assert close(flight.case_on_screen(), open_case) and flight.paper_out() > 0
	flight.animation.setCurrentTime(flight.animation.duration() - PAPER_DELAY_MS)
	assert flight.paper_out() == 0 and not close(flight.case_on_screen(), resting_case), 'the track list is tucked before the case lands'
	flight.animation.setCurrentTime(flight.animation.duration())
	assert close(flight.case_on_screen(), resting_case), (flight.case_on_screen(), resting_case)
	flight.animation.resume()
	wait_until(lambda: not window.case_flights and window.view_fade is None)
	assert not window.grid.flying_albums and window.grid.suppressed_album is None
	assert window.library_opacity.opacity() == 1
	window.open_album(item)
	animation.pause()
	animation.setCurrentTime(round(animation.duration() * MIDWAY))
	mid_flight = case_on_screen(presentation)
	dimmed = window.library_opacity.opacity()
	QTest.keyClick(window.album_table, Qt.Key_Escape)
	flight = window.case_flights[window.albums[1].folder]
	assert close(flight.case_on_screen(), mid_flight), 'Esc flies back from where the case was'
	assert abs(window.library_opacity.opacity() - dimmed) < .01
	window.open_album(window.grid.item(2))
	assert window.case_flights and window.viewed_album is window.albums[window.grid.item(2).data(Qt.UserRole)]
	assert window.album_page.isVisible()
	wait_until(lambda: not window.case_flights)
	animation.setCurrentTime(animation.duration())
	animation.stop()
	presentation.finish()
	window.show_albums()
	window.show_album(window.albums[0], play_sound=False)
	assert presentation.flight_origin is not None
	window.show_album(window.albums[2], play_sound=False)
	assert presentation.flight_origin is None
	window.show_albums()
	settings.setValue('case_speed', SLOWEST_SPEED)
	window.apply_settings()
	assert case_duration(FLIGHT_MS) == 2 * FLIGHT_MS
	settings.setValue('case_speed', CASE_SPEED_INSTANT)
	window.apply_settings()
	window.open_album(item)
	assert presentation.progress == 1 and presentation.flight_origin is None
	assert window.library_opacity.opacity() == ALBUM_BACKDROP_OPACITY
	window.close_album()
	wait_until(lambda: not window.case_flights)
	assert window.library_opacity.opacity() == 1 and not window.grid.flying_albums
	speed = NumericSlider(100, SLOWEST_SPEED, CASE_SPEED_INSTANT, ' %', 1, maximum_text='Instant')
	speed.setValue(CASE_SPEED_INSTANT)
	assert speed.label.text() == 'Instant'
	window.close()
	wait_until(lambda: not window.scanners)
print('PASS: albums fly between grid and open case and back from wherever they are, several at once, with the track list tucking away first and the grid fading behind, at the chosen speed')
