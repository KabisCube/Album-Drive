"""Counts what you listen to, for the Stats tab in settings and the yearly recap.

A song counts as played once it has been heard for PLAYED_SECONDS, or half of it when it is shorter.
Heard time only grows while the position moves about as fast as the clock, so seeking does not count.
Plays are saved beside the settings in their own SQLite file, which updates and cache clearing leave alone.
"""

from dataclasses import dataclass, field
from datetime import date, datetime
import logging
from pathlib import Path
import sqlite3

import mutagen
from PySide6.QtCore import QElapsedTimer, QObject, QSettings, QStandardPaths
from PySide6.QtMultimedia import QMediaPlayer

from file_paths import filesystem_path
from metadata import read_field, tag_family

TRACKING_KEY = 'listening_stats_enabled'
RECAP_SHOWN_KEY = 'recap_shown_year'
PLAYED_SECONDS = 30
STEP_TOLERANCE_MS = 500
SAVE_EVERY_MS = 60_000
TOP_COUNT = 5
SECONDS_PER_MINUTE = 60
MINUTES_PER_HOUR = 60


@dataclass
class Ranked:
	name: str
	detail: str
	count: int
	folder: str
	path: str


@dataclass
class YearSummary:
	year: int | None
	plays: int = 0
	seconds: float = 0
	different_songs: int = 0
	songs: list = field(default_factory=list)
	albums: list = field(default_factory=list)
	genres: list = field(default_factory=list)


def stats_path(settings):
	if settings.format() == QSettings.IniFormat:
		folder = Path(settings.fileName()).resolve().parent
		return (folder.parent if folder.name == 'themes' else folder) / 'stats' / 'listening.sqlite3'
	return Path(QStandardPaths.writableLocation(QStandardPaths.AppDataLocation)) / 'listening.sqlite3'


def tracking_enabled(settings):
	return settings.value(TRACKING_KEY, True, type=bool)


def listening_time(seconds):
	minutes = round(seconds / SECONDS_PER_MINUTE)
	hours, minutes = divmod(minutes, MINUTES_PER_HOUR)
	if not hours:
		return f'{minutes} min'
	return f'{hours:,} h {minutes} min' if minutes else f'{hours:,} h'


def read_genre(track):
	if track.cd_source:
		return ''
	try:
		audio = mutagen.File(filesystem_path(track.path))
		if audio is None or audio.tags is None:
			return ''
		genre = read_field(audio.tags, tag_family(audio.tags), 'genre')
	except (mutagen.MutagenError, OSError, ValueError, KeyError):
		return ''
	return genre.splitlines()[0].strip() if genre.strip() else ''


class ListeningLog:
	def __init__(self, path):
		path.parent.mkdir(parents=True, exist_ok=True)
		self.database = sqlite3.connect(str(path))
		with self.database:
			self.database.execute(
				'CREATE TABLE IF NOT EXISTS plays (id INTEGER PRIMARY KEY, year INTEGER NOT NULL, '
				'played_at TEXT NOT NULL, title TEXT NOT NULL, artist TEXT NOT NULL, album TEXT NOT NULL, '
				'album_artist TEXT NOT NULL, genre TEXT NOT NULL, seconds REAL NOT NULL, '
				'folder TEXT NOT NULL, path TEXT NOT NULL)')
			self.database.execute('CREATE INDEX IF NOT EXISTS plays_by_year ON plays (year)')

	def close(self):
		self.database.close()

	def add_play(self, title, artist, album, album_artist, genre, seconds, folder, path, when=None):
		when = when or datetime.now()
		with self.database:
			return self.database.execute(
				'INSERT INTO plays (year, played_at, title, artist, album, album_artist, genre, seconds, folder, path) '
				'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
				(when.year, when.isoformat(timespec='seconds'), title, artist, album, album_artist, genre, seconds,
				str(folder), str(path))).lastrowid

	def set_seconds(self, play, seconds):
		with self.database:
			self.database.execute('UPDATE plays SET seconds = ? WHERE id = ?', (seconds, play))

	def years(self):
		return [year for year, in self.database.execute('SELECT DISTINCT year FROM plays ORDER BY year DESC')]

	def has_plays(self, year):
		return self.database.execute('SELECT 1 FROM plays WHERE year = ? LIMIT 1', (year,)).fetchone() is not None

	def clear(self):
		with self.database:
			self.database.execute('DELETE FROM plays')

	def top(self, year, name, detail, limit):
		detail_column = detail or "''"
		entries = []
		for name_value, detail_value, count in self.database.execute(
				f'SELECT {name}, {detail_column}, COUNT(*) AS count FROM plays '
				f'WHERE (? IS NULL OR year = ?) AND {name} != "" '
				f'GROUP BY {name} COLLATE NOCASE, {detail_column} COLLATE NOCASE '
				f'ORDER BY count DESC, SUM(seconds) DESC LIMIT ?', (year, year, limit)):
			folder, path = self.database.execute(
				f'SELECT folder, path FROM plays WHERE (? IS NULL OR year = ?) '
				f'AND {name} = ? COLLATE NOCASE AND {detail_column} = ? COLLATE NOCASE '
				f'GROUP BY path ORDER BY COUNT(*) DESC, MAX(played_at) DESC LIMIT 1',
				(year, year, name_value, detail_value)).fetchone()
			entries.append(Ranked(name_value, detail_value, count, folder, path))
		return entries

	def summary(self, year=None, limit=TOP_COUNT):
		plays, seconds = self.database.execute(
			'SELECT COUNT(*), COALESCE(SUM(seconds), 0) FROM plays WHERE (? IS NULL OR year = ?)', (year, year)).fetchone()
		different_songs, = self.database.execute(
			'SELECT COUNT(*) FROM (SELECT 1 FROM plays WHERE (? IS NULL OR year = ?) '
			'GROUP BY title COLLATE NOCASE, artist COLLATE NOCASE)', (year, year)).fetchone()
		return YearSummary(year, plays, seconds, different_songs,
						songs=self.top(year, 'title', 'artist', limit),
						albums=self.top(year, 'album', 'album_artist', limit),
						genres=self.top(year, 'genre', None, limit))


def read_saved_stats(settings, read):
	path = stats_path(settings)
	if not path.is_file():
		return None
	try:
		log = ListeningLog(path)
		try:
			return read(log)
		finally:
			log.close()
	except (OSError, sqlite3.Error) as error:
		logging.warning('Unable to read listening stats: %s', error)
		return None


def pending_recap(settings, today=None):
	year = (today or date.today()).year - 1
	if not tracking_enabled(settings) or settings.value(RECAP_SHOWN_KEY, 0, type=int) >= year:
		return None
	return read_saved_stats(settings, lambda log: log.summary(year) if log.has_plays(year) else None)


class PlayTracker(QObject):
	def __init__(self, player, settings, parent=None):
		super().__init__(parent)
		self.player = player
		self.settings = settings
		self.log = None
		self.clock = QElapsedTimer()
		self.current = None
		self.play = None
		self.heard_ms = 0
		self.saved_ms = 0
		self.last_position = None
		player.positionChanged.connect(self.position_changed)

	def open_log(self):
		if self.log is None:
			self.log = ListeningLog(stats_path(self.settings))
		return self.log

	def start(self, track, album):
		self.finish()
		self.current = track, album

	def position_changed(self, position):
		if self.current is None:
			return
		previous, self.last_position = self.last_position, position
		elapsed = self.clock.restart() if self.clock.isValid() else None
		if elapsed is None:
			self.clock.start()
		if previous is None or elapsed is None or self.player.playbackState() != QMediaPlayer.PlayingState:
			return
		step = position - previous
		if not 0 < step <= elapsed + STEP_TOLERANCE_MS:
			return
		self.heard_ms += step
		if self.play is None and self.heard_ms >= self.needed_ms():
			self.record()
		elif self.play and self.heard_ms - self.saved_ms >= SAVE_EVERY_MS:
			self.save_heard_time()

	def needed_ms(self):
		length = self.current[0].seconds or self.player.duration() / 1000
		return min(PLAYED_SECONDS, length / 2 if length > 0 else PLAYED_SECONDS) * 1000

	def record(self):
		self.play = 0
		if not tracking_enabled(self.settings):
			return
		track, album = self.current
		try:
			self.play = self.open_log().add_play(
				track.title, track.artist or album.artist, album.title, album.artist or track.artist,
				read_genre(track), self.heard_ms / 1000, album.folder, track.path)
			self.saved_ms = self.heard_ms
		except (OSError, sqlite3.Error) as error:
			logging.warning('Unable to save a play: %s', error)

	def save_heard_time(self):
		try:
			self.open_log().set_seconds(self.play, self.heard_ms / 1000)
			self.saved_ms = self.heard_ms
		except (OSError, sqlite3.Error) as error:
			logging.warning('Unable to save listening time: %s', error)

	def close(self):
		self.finish()
		if self.log is not None:
			self.log.close()
			self.log = None

	def finish(self):
		if self.play and self.heard_ms != self.saved_ms:
			self.save_heard_time()
		self.current = None
		self.play = None
		self.heard_ms = 0
		self.saved_ms = 0
		self.last_position = None
		self.clock.invalidate()
