"""The main window's raised panels and frame use the theme background and its album area the darker base,
while dialogs keep their frame in the darker shade around content in the theme background."""
import os
import tempfile
from io import BytesIO
from pathlib import Path

os.environ.setdefault('QT_QPA_PLATFORM', 'offscreen')

from PIL import Image
from PySide6.QtCore import QPoint, QSettings, Qt
from PySide6.QtGui import QColor
from PySide6.QtTest import QTest
from PySide6.QtWidgets import QApplication

from color_picker import ColorPickerDialog
from first_run import FirstRunDialog
from main import PlayerWindow
from music_folders import MusicFolderDialog
from test_library import make_wave
from themes import PANEL_SHADE
from waiting import wait_for_saved_library, wait_until
from window_frame import FRAME_BAND

THEMES = ('album-drive-default-light', 'album-drive-default-dark')
ALBUM_COLORS = ('#f4f4f0', '#e04060', '#40c0a0', '#3060d0', '#d0a020', '#a040c0', '#60a030', '#c06030')
SETTLE_MS = 800
OPEN_MS = 2500
PANEL_INSET = 12
EDGE_INSET = 2


def artwork(color):
	data = BytesIO()
	Image.new('RGB', (64, 64), color).save(data, format='PNG')
	return data.getvalue()


def expect(image, name, point, color):
	found = image.pixelColor(point).name()
	assert found == QColor(color).name(), f'{name} at {point.x()},{point.y()}: {found}, expected {QColor(color).name()}'


def on(widget, window, x, y):
	return widget.mapTo(window, QPoint(x, y))


app = QApplication([])
with tempfile.TemporaryDirectory() as directory:
	root = Path(directory)
	for index, color in enumerate(ALBUM_COLORS):
		make_wave(root / 'Music' / f'Album {index}' / '1.wav', f'Song {index}', 1, artwork(color))
	for theme in THEMES:
		settings = QSettings(str(root / f'{theme}.ini'), QSettings.IniFormat)
		settings.setValue('folder', str(root / 'Music'))
		settings.setValue('browser_root', str(root / 'Music'))
		settings.setValue('welcome_complete', True)
		settings.setValue('button_sound_volume', 0)
		settings.setValue('theme_fade_seconds', 0)
		settings.setValue('artwork_theme_enabled', False)
		settings.setValue('selected_color_theme', theme)
		window = PlayerWindow(settings)
		window.resize(1200, 800)
		window.show()
		wait_for_saved_library(window)
		wait_until(lambda: len(window.albums) == len(ALBUM_COLORS) and not window.scanners)
		QTest.qWait(SETTLE_MS)
		background = QColor(app.property('themeBackground'))
		base = background.darker(PANEL_SHADE)
		framed = window.window_frame is not None
		image = window.grab().toImage()
		expect(image, f'{theme} album area', on(window.grid.viewport(), window, EDGE_INSET, window.grid.viewport().height() // 2), base)
		expect(image, f'{theme} gap between panels', QPoint(window.library_area.mapTo(window, QPoint()).x() - EDGE_INSET, 400), base)
		expect(image, f'{theme} file browser panel', on(window.browser_splitter, window, window.browser_splitter.width() - PANEL_INSET, PANEL_INSET), background)
		expect(image, f'{theme} file browser margin', on(window.tree, window, window.tree.width() - PANEL_INSET, window.tree.height() - PANEL_INSET), background)
		# On a frame, the file browser sits on the frame itself rather than on its own panel.
		if not framed:
			panel = window.browser_splitter
			for x, y in ((0, 0), (panel.width() - 1, 0), (0, panel.height() - 1), (panel.width() - 1, panel.height() - 1)):
				expect(image, f'{theme} file browser panel corner', on(panel, window, x, y), base)
		if framed:
			expect(image, f'{theme} frame', QPoint(window.width() // 2, EDGE_INSET), background)
			scroll_bar = window.album_scroll_bar
			assert scroll_bar.isVisible()
			expect(image, f'{theme} album scrollbar on the frame', on(scroll_bar, window, scroll_bar.width() - EDGE_INSET, scroll_bar.height() - EDGE_INSET), background)
			# The album header's controls sit in the title bar, on the frame.
			assert window.header_panel is None
			assert window.album_header.parentWidget() is window.window_frame.title_bar
			expect(image, f'{theme} album header on the frame', QPoint(window.album_header.mapTo(window, QPoint(1, 0)).x(), EDGE_INSET), background)

		cell = window.grid.visualRect(window.grid.indexFromItem(window.grid.item(0)))
		QTest.mouseClick(window.grid.viewport(), Qt.LeftButton, pos=cell.center())
		QTest.qWait(OPEN_MS)
		booklet = window.album_presentation.booklet
		border = QColor(booklet.property('paperThemeBackground'))
		paper = QColor(window.album_table.property('paperBackgroundColor'))
		assert paper.name() == border.darker(PANEL_SHADE).name(), (paper.name(), border.name())
		image = window.grab().toImage()
		table = window.album_table.viewport()
		expect(image, f'{theme} track list paper', on(table, window, table.width() - PANEL_INSET, table.height() - PANEL_INSET), paper)

		window.edit_theme_settings()
		QTest.qWait(SETTLE_MS)
		window.metadata_target = window.albums[0], None
		window.open_metadata_editor()
		QTest.qWait(SETTLE_MS)
		dialogs = (('settings', window.settings_dialog), ('color picker', ColorPickerDialog(QColor('#808080'), window)),
				('music folders', MusicFolderDialog(window, 'Choose folder', str(root / 'Music'))),
				('first run', FirstRunDialog(settings, window)), ('metadata', window.metadata_dialog))
		for name, dialog in dialogs:
			dialog.show()
			QTest.qWait(SETTLE_MS)
			image = dialog.grab().toImage()
			if dialog is window.settings_dialog:
				# Settings works like the main window: its pages sit on the darker base inside a frame in the theme background.
				tabs = dialog.tabs
				expect(image, f'{theme} settings page', tabs.mapTo(dialog, QPoint(EDGE_INSET, tabs.height() // 2)), base)
				if framed:
					expect(image, f'{theme} settings frame', QPoint(dialog.width() // 2, EDGE_INSET), background)
					expect(image, f'{theme} settings frame side', QPoint(EDGE_INSET, dialog.height() // 2), background)
					column = dialog.tab_column
					beside_tabs = column.mapTo(dialog, QPoint(column.width() - PANEL_INSET, column.height() // 2))
					expect(image, f'{theme} settings tabs on the frame', beside_tabs, background)
			else:
				expect(image, f'{theme} {name} content', QPoint(PANEL_INSET, dialog.height() - FRAME_BAND - EDGE_INSET * 2), background)
				if framed:
					expect(image, f'{theme} {name} frame', QPoint(dialog.width() // 2, EDGE_INSET), base)
					expect(image, f'{theme} {name} frame side', QPoint(EDGE_INSET, dialog.height() // 2), base)
			dialog.hide()
		for _, dialog in dialogs:
			dialog.deleteLater()
		window.close()
		window.deleteLater()
		QTest.qWait(SETTLE_MS)

print('PASS: main window panels and frame in the theme background over a darker album area and track list paper; Settings matches the main window and other dialogs keep their darker frame, in light and dark themes', flush=True)
os._exit(0)
