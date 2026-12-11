import os
import tempfile
from pathlib import Path

os.environ['QT_QPA_PLATFORM'] = 'offscreen'

from PySide6.QtCore import QPoint, QSettings
from PySide6.QtTest import QTest
from PySide6.QtWidgets import QApplication

from listening_stats import Ranked, YearSummary
from main import PlayerWindow
from waiting import wait_for_saved_library, wait_until
from year_recap import CaseView, RecapDialog

SETTLE_MS = 50
LONG_NAME = 'Song Machine Season One (Japanese Edition) [CD-01] with a title long enough to wrap'

app = QApplication([])
with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as directory:
	root = Path(directory)
	(root / 'Music').mkdir()
	settings = QSettings(str(root / 'settings.ini'), QSettings.IniFormat)
	settings.setValue('folder', str(root / 'Music'))
	settings.setValue('button_sound_volume', 0)
	window = PlayerWindow(settings)
	window.show()
	wait_for_saved_library(window)
	albums = [Ranked(name, 'Artist', count, '', '') for name, count in (('Cave World', 24), (LONG_NAME, 20), ('Welfare Jazz', 9))]
	songs = [Ranked(name, '', count, '', '') for name, count in (('Friday 13th', 4), ('Big Boy', 3))]
	summary = YearSummary(2026, plays=30, seconds=900, different_songs=5, albums=albums, songs=songs)
	dialog = RecapDialog(summary, window, window)
	dialog.music.play = lambda path: None
	dialog.show()
	heading_tops = []
	for page in (1, 2):
		dialog.pages.setCurrentIndex(page)
		QTest.qWait(SETTLE_MS)
		header = dialog.pages.currentWidget().findChild(CaseView).header
		heading_tops.append(header.mapTo(dialog, QPoint()).y())
	assert heading_tops[0] == heading_tops[1], heading_tops
	page_colors = {'themeBackground': '#203040', 'textColor': '#f0f0f0', 'themeAccent': '#123456',
				'themeBackgroundAccent': '#654321', 'themeHighlight': '#abcdef'}
	dialog.apply_colors(page_colors)
	assert dialog.next_button.property('faceTextColor') == page_colors['themeAccent'], 'Next takes its text color from the page'
	dialog.apply_colors(None)
	assert dialog.next_button.property('faceTextColor') is None
	dialog.closing = True
	dialog.close()
	window.close()
	wait_until(lambda: not window.scanners)
print('PASS: recap headings sit at the same height on every page, and Next takes its text color from the page')
