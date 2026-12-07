from datetime import date, datetime
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest

from PySide6.QtCore import QObject, QSettings, Signal
from PySide6.QtMultimedia import QMediaPlayer

from library import Album, Track
from listening_stats import RECAP_SHOWN_KEY, TRACKING_KEY, ListeningLog, PlayTracker, pending_recap, stats_path


class FakePlayer(QObject):
	positionChanged = Signal('qint64')

	def __init__(self):
		super().__init__()
		self.state = QMediaPlayer.PlayingState

	def playbackState(self):
		return self.state

	def duration(self):
		return 0


class FakeClock:
	def __init__(self):
		self.now = 0
		self.last = None

	def isValid(self):
		return self.last is not None

	def start(self):
		self.last = self.now

	def restart(self):
		elapsed, self.last = self.now - self.last, self.now
		return elapsed

	def invalidate(self):
		self.last = None


def add(log, title, artist, album, genre='Rock', year=2026, seconds=200, folder='/music/a'):
	log.add_play(title, artist, album, artist, genre, seconds, folder, folder + '/01.flac', datetime(year, 5, 1))


class StatsTests(unittest.TestCase):
	def setUp(self):
		self.directory = TemporaryDirectory()
		self.settings = QSettings(str(Path(self.directory.name) / 'settings.ini'), QSettings.IniFormat)

	def tearDown(self):
		self.settings = None
		self.directory.cleanup()

	def test_summary_ranks_by_plays_and_keeps_years_apart(self):
		log = ListeningLog(stats_path(self.settings))
		for _ in range(3):
			add(log, 'Song A', 'Band', 'First', folder='/music/first')
		add(log, 'Song B', 'band', 'Second', genre='Jazz', folder='/music/second')
		add(log, 'Old', 'Other', 'Past', year=2025)
		year = log.summary(2026)
		self.assertEqual((year.plays, year.seconds, year.different_songs), (4, 800, 2))
		self.assertEqual(year.songs[0].name, 'Song A')
		self.assertEqual(year.albums[0].folder, '/music/first')
		self.assertEqual([entry.name for entry in year.genres], ['Rock', 'Jazz'])
		self.assertEqual(log.summary().plays, 5)
		self.assertEqual(log.years(), [2026, 2025])
		log.close()

	def test_recap_shows_once_for_last_year(self):
		log = ListeningLog(stats_path(self.settings))
		add(log, 'Song', 'Band', 'Album', year=2026)
		log.close()
		new_year = date(2027, 1, 1)
		self.assertEqual(pending_recap(self.settings, new_year).year, 2026)
		self.assertIsNone(pending_recap(self.settings, date(2026, 12, 31)))
		self.settings.setValue(RECAP_SHOWN_KEY, 2026)
		self.assertIsNone(pending_recap(self.settings, new_year))
		self.settings.setValue(RECAP_SHOWN_KEY, 0)
		self.settings.setValue(TRACKING_KEY, False)
		self.assertIsNone(pending_recap(self.settings, new_year))

	def listen(self, tracker, player, clock, steps):
		for position, elapsed in steps:
			clock.now += elapsed
			player.positionChanged.emit(position)

	def make_tracker(self):
		player = FakePlayer()
		tracker = PlayTracker(player, self.settings)
		tracker.clock = FakeClock()
		return player, tracker

	def test_counts_a_play_after_thirty_seconds_but_not_seeking(self):
		player, tracker = self.make_tracker()
		track = Track(Path('/music/a/01.flac'), 'Song', 'Band', seconds=240)
		tracker.start(track, Album(Path('/music/a'), 'Album', 'Band', [track]))
		self.listen(tracker, player, tracker.clock, [(0, 0), (60_000, 200)])
		self.assertIsNone(tracker.play)
		self.listen(tracker, player, tracker.clock, [(60_000 + step * 1000, 1000) for step in range(1, 31)])
		self.assertTrue(tracker.play)
		tracker.finish()
		summary = tracker.log.summary(datetime.now().year)
		self.assertEqual(summary.plays, 1)
		self.assertAlmostEqual(summary.seconds, 30)
		tracker.log.close()

	def test_paused_or_disabled_tracking_saves_nothing(self):
		self.settings.setValue(TRACKING_KEY, False)
		player, tracker = self.make_tracker()
		track = Track(Path('/music/a/01.flac'), 'Song', 'Band', seconds=40)
		tracker.start(track, Album(Path('/music/a'), 'Album', 'Band', [track]))
		self.listen(tracker, player, tracker.clock, [(step * 1000, 1000) for step in range(40)])
		tracker.finish()
		self.assertIsNone(tracker.log)
		self.assertFalse(stats_path(self.settings).exists())


if __name__ == '__main__':
	unittest.main()
