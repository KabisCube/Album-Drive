import os
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch

os.environ['QT_QPA_PLATFORM'] = 'offscreen'

from PIL import Image
from PySide6.QtCore import QAbstractAnimation, QSettings, Qt
from PySide6.QtWidgets import QApplication

from main import PlayerWindow
from test_library import make_wave
from waiting import wait_for_saved_library, wait_until

app = QApplication([])
app.setStyle('Fusion')
with TemporaryDirectory() as directory:
	root = Path(directory) / 'Music'
	for folder, names in (('Rock', ('Loud', 'Louder')), ('Jazz', ('Smooth',))):
		for name in names:
			make_wave(root / folder / name / '1.wav')
			Image.new('RGB', (32, 32), '#405060').save(root / folder / name / 'cover.png')
	settings = QSettings(str(Path(directory) / 'settings.ini'), QSettings.IniFormat)
	settings.setValue('folder', str(root))
	settings.setValue('browser_root', str(root))
	settings.setValue('welcome_complete', True)
	settings.setValue('button_sound_volume', 0)
	window = PlayerWindow(settings)
	try:
		window.show()
		wait_for_saved_library(window)
		window.select_folder(root, root / 'Rock')
		wait_until(lambda: len(window.albums) == 2 and not window.scanners)
		album = next(album for album in window.albums if album.folder.name == 'Louder')
		with patch('main.play_case_sound'):
			window.show_album(album)
			window.play_album(album, 0)
			window.select_folder(root, root / 'Jazz')
			wait_until(lambda: len(window.albums) == 1 and not window.scanners)
			window.show_playing_metadata_menu(window.cover.rect().center())
			assert window.navigate_action.isVisible()
			window.metadata_menu.hide()
			window.navigate_action.trigger()
			wait_until(lambda: len(window.albums) == 2 and not window.scanners and window.album_to_reveal is None)
			assert window.current_folder.resolve() == (root / 'Rock').resolve()
			assert Path(window.files.filePath(window.tree.currentIndex())).resolve() == (root / 'Rock').resolve()
			assert window.albums[window.grid.currentItem().data(Qt.UserRole)].folder == album.folder
			window.show_album(window.albums[0])
			window.navigate_action.trigger()
			assert window.viewed_album is None
			assert window.albums[window.grid.currentItem().data(Qt.UserRole)].folder == album.folder
			window.show_album_metadata_menu(window.grid.visualItemRect(window.grid.item(0)).center())
			assert not window.navigate_action.isVisible()
			window.metadata_menu.hide()
			window.open_now_playing_album()
			presentation = window.album_presentation
			wait_until(lambda: presentation.animation.state() != QAbstractAnimation.Running)
			window.open_now_playing_album()
			assert presentation.animation.state() != QAbstractAnimation.Running and presentation.progress == 1, 'the open album does not reopen'
	finally:
		window.close()
		wait_until(lambda: not window.scanners)
print('PASS: Navigate to album returns the browser to the folder the album was played from and selects it, and clicking Now Playing leaves an open album alone')
