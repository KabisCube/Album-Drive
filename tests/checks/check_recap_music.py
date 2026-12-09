import os
import tempfile
import wave
from pathlib import Path

os.environ['QT_QPA_PLATFORM'] = 'offscreen'

from PySide6.QtCore import QSettings
from PySide6.QtMultimedia import QMediaPlayer
from PySide6.QtTest import QTest
from PySide6.QtWidgets import QApplication
from shiboken6 import isValid

from listening_stats import Ranked, YearSummary
from main import PlayerWindow
from waiting import wait_for_saved_library, wait_until
from year_recap import CLOSE_FADE_MS, FADE_IN_MS, RecapDialog

SAMPLE_RATE = 8000
SONG_SECONDS = 30
MIDWAY = .5


def make_song(path):
	path.parent.mkdir(parents=True, exist_ok=True)
	with wave.open(str(path), 'wb') as audio:
		audio.setnchannels(1)
		audio.setsampwidth(2)
		audio.setframerate(SAMPLE_RATE)
		audio.writeframes(b'\x00\x10' * SAMPLE_RATE * SONG_SECONDS)


app = QApplication([])
with tempfile.TemporaryDirectory() as directory:
	root = Path(directory)
	playing = root / 'Music' / 'Playing' / '1.wav'
	winner = root / 'Music' / 'Winner' / '1.wav'
	make_song(playing)
	make_song(winner)
	settings = QSettings(str(root / 'settings.ini'), QSettings.IniFormat)
	settings.setValue('folder', str(root / 'Music'))
	settings.setValue('button_sound_volume', 0)
	window = PlayerWindow(settings)
	window.show()
	wait_for_saved_library(window)
	wait_until(lambda: window.albums and not window.scanners)
	album = next(album for album in window.albums if album.folder.name == 'Playing')
	window.play_album(album, 0)
	wait_until(lambda: window.player.playbackState() == QMediaPlayer.PlayingState)
	host_volume = window.audio.volume()
	entry = Ranked('Winner', 'Artist', 3, str(winner.parent), str(winner))
	summary = YearSummary(2026, plays=3, seconds=90, different_songs=1, albums=[entry], songs=[entry])
	dialog = RecapDialog(summary, window, window)
	dialog.show()
	dialog.turn(1)
	QTest.qWait(round(FADE_IN_MS * MIDWAY))
	assert 0 < window.audio.volume() < host_volume, window.audio.volume()
	assert 0 < dialog.music.audio.volume() < host_volume, dialog.music.audio.volume()
	assert window.player.playbackState() == QMediaPlayer.PlayingState
	wait_until(lambda: window.player.playbackState() == QMediaPlayer.PausedState, FADE_IN_MS / 1000 + 2)
	assert abs(window.audio.volume() - host_volume) < .01
	dialog.reject()
	QTest.qWait(round(CLOSE_FADE_MS * MIDWAY))
	assert dialog.isVisible()
	assert 0 < dialog.music.audio.volume() < host_volume
	assert window.player.playbackState() == QMediaPlayer.PausedState
	wait_until(lambda: not isValid(dialog), CLOSE_FADE_MS / 1000 + 2)
	assert window.player.playbackState() == QMediaPlayer.PlayingState
	QTest.qWait(round(FADE_IN_MS * MIDWAY))
	assert 0 < window.audio.volume() < host_volume, window.audio.volume()
	wait_until(lambda: abs(window.audio.volume() - host_volume) < .01, FADE_IN_MS / 1000 + 2)
	window.close()
	wait_until(lambda: not window.scanners)
print('PASS: recap music crossfades with the playing song, fades out before the recap closes, then playback fades back in')
