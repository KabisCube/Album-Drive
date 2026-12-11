import os
import tempfile
import time
from pathlib import Path

os.environ['QT_QPA_PLATFORM'] = 'offscreen'

from PySide6.QtCore import QSettings, Qt
from PySide6.QtTest import QTest
from PySide6.QtWidgets import QApplication
from main import PlayerWindow
from test_library import make_wave
from theme_settings import ThemeSettingsDialog, saved_color_themes
from themes import COLOR_SETTINGS


app = QApplication([])
app.setStyle('Fusion')
with tempfile.TemporaryDirectory() as directory:
	root = Path(directory)
	make_wave(root / 'Music' / 'Test Album' / '1.wav')
	settings = QSettings(str(root / 'settings.ini'), QSettings.IniFormat)
	settings.setValue('folder', str(root / 'Music'))
	window = PlayerWindow(settings)
	window.show()
	deadline = time.monotonic() + 5
	while (not window.albums or window.scanners) and time.monotonic() < deadline:
		QTest.qWait(20)
		time.sleep(.005)
	assert window.albums and not window.scanners
	album = window.albums[0]
	window.queue = [(album.tracks[0], album)]
	window.queue_index = 0
	snapshot = {key: app.property(prop) for _, _, key, prop, _ in COLOR_SETTINGS}
	dynamic = settings.value('artwork_theme_enabled')
	selected = settings.value('selected_color_theme')
	assert not hasattr(window, 'save_theme_button'), 'saving a theme lives in Settings'
	dialog = ThemeSettingsDialog(settings, window)
	dialog.show()
	QTest.qWait(150)
	button = dialog.save_theme_button
	if dialog.current_theme_saved():
		app.setProperty(COLOR_SETTINGS[0][3], '#123456')
		snapshot[COLOR_SETTINGS[0][2]] = '#123456'
		dialog.update_save_theme_button()
	assert button.text() == 'Save' and button.isEnabled()
	QTest.mouseClick(button, Qt.LeftButton)
	presets = saved_color_themes(settings)
	assert len(presets) == 3
	assert presets[-1]['name'] == album.title
	assert presets[-1]['colors'] == snapshot
	assert dialog.saved_theme_choice.findText(album.title) >= 0
	assert button.text() == 'Theme saved' and not button.isEnabled()
	assert settings.value('artwork_theme_enabled') == dynamic
	assert settings.value('selected_color_theme') == selected
	app.setProperty(COLOR_SETTINGS[0][3], '#654321')
	dialog.update_save_theme_button()
	assert button.text() == 'Save' and button.isEnabled()
	QTest.mouseClick(button, Qt.LeftButton)
	assert len(saved_color_themes(settings)) == 4
	assert dialog.saved_theme_choice.findText(f'{album.title} (2)') >= 0
	dialog.reject()
	assert len(saved_color_themes(settings)) == 4, 'a saved theme stays saved when Settings is cancelled'
	window.close()
	QTest.qWait(100)
print('PASS: Settings saves the current theme under the album name, shows when it is already saved, and keeps it on cancel')
