import os
import tempfile
from pathlib import Path
os.environ['QT_QPA_PLATFORM'] = 'offscreen'
from PySide6.QtCore import QSettings
from PySide6.QtWidgets import QApplication
from main import PlayerWindow
from waiting import wait_until

app = QApplication([])
with tempfile.TemporaryDirectory() as directory:
	root = Path(directory)
	(root / 'Music' / 'Selected').mkdir(parents=True)
	(root / 'Other').mkdir()
	settings = QSettings(str(root / 'settings.ini'), QSettings.IniFormat)
	settings.setValue('browser_root', str(root / 'Music'))
	settings.setValue('folder', str(root / 'Music' / 'Selected'))
	window = PlayerWindow(settings)
	window.show()
	window.edit_theme_settings()
	dialog = window.settings_dialog
	assert dialog.original_library_state[2]
	dialog.library_folder = str(root / 'Other')
	dialog.queue_preview()
	wait_until(lambda: window.current_folder == root / 'Other')
	dialog.reject()
	wait_until(lambda: window.current_folder == root / 'Music' / 'Selected' and not window.scanners, 8, lambda: str(window.current_folder))
	window.close()
	wait_until(lambda: not window.scanners)
print('PASS: Cancel in Settings opened during startup goes back to the saved library still being opened')
