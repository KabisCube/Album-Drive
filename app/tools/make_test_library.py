"""Writes a small made-up music library for trying the app: artist folders with album folders, short FLAC tracks
(a quiet tone with a one-second beep, so gaps can be heard) tagged with title, artist, album and track number,
and a cover.jpg in each album taken from a folder of pictures.

Usage: make_test_library.py <output folder> <cover folder> [--artists N] [--albums-per-artist N] [--tracks N] [--seconds S]
  <cover folder>  JPEG or PNG pictures, used in name order, one per album (reused if there are fewer)
Needs ffmpeg on the PATH and mutagen in the Python environment. Never writes outside the output folder."""
import argparse
import shutil
import subprocess
import sys
from pathlib import Path

from mutagen.flac import FLAC

DEFAULT_ARTISTS = 4
DEFAULT_ALBUMS_PER_ARTIST = 3
DEFAULT_TRACKS = 4
DEFAULT_SECONDS = 20
SAMPLE_RATE = 44100
TONE_HZ = 440
COVER_SUFFIXES = {'.jpg', '.jpeg', '.png'}

ARTIST_NAMES = ['Paper Lanterns', 'The Quiet Hours', 'Northern Static', 'Mira Holt', 'Glass Orchard', 'Low Tide Choir',
	'Velvet Signal', 'Old Harbour']
ALBUM_WORDS = ['Morning', 'Copper', 'Distant', 'Hollow', 'Bright', 'Winter', 'Silent', 'Golden', 'Paper', 'Second']
ALBUM_NOUNS = ['Rooms', 'Rivers', 'Signals', 'Gardens', 'Letters', 'Lights', 'Roads', 'Islands', 'Machines', 'Songs']
TRACK_WORDS = ['Opening', 'Undertow', 'Late Train', 'Small Hours', 'Fault Lines', 'Homecoming', 'Static', 'Afterglow',
	'Window Seat', 'Closing']


def natural_cover_files(cover_folder):
	return sorted((path for path in cover_folder.iterdir() if path.suffix.lower() in COVER_SUFFIXES),
		key=lambda path: (len(path.stem), path.stem))


def encode_track(path, seconds):
	tone = f'sine=frequency={TONE_HZ}:sample_rate={SAMPLE_RATE}:duration={seconds}'
	beep = "volume='0.25*lt(mod(t,1),0.5)':eval=frame"
	subprocess.run(['ffmpeg', '-hide_banner', '-loglevel', 'error', '-y', '-f', 'lavfi', '-i', tone, '-af', beep,
		'-ac', '2', '-c:a', 'flac', str(path)], check=True)


def main():
	parser = argparse.ArgumentParser()
	parser.add_argument('output', type=Path)
	parser.add_argument('covers', type=Path)
	parser.add_argument('--artists', type=int, default=DEFAULT_ARTISTS)
	parser.add_argument('--albums-per-artist', type=int, default=DEFAULT_ALBUMS_PER_ARTIST)
	parser.add_argument('--tracks', type=int, default=DEFAULT_TRACKS)
	parser.add_argument('--seconds', type=int, default=DEFAULT_SECONDS)
	options = parser.parse_args()
	if options.artists > len(ARTIST_NAMES):
		sys.exit(f'at most {len(ARTIST_NAMES)} artists')
	covers = natural_cover_files(options.covers)
	if not covers:
		sys.exit(f'no pictures in {options.covers}')
	options.output.mkdir(parents=True, exist_ok=True)
	album_number = 0
	for artist in ARTIST_NAMES[:options.artists]:
		for _ in range(options.albums_per_artist):
			title = f'{ALBUM_WORDS[album_number % len(ALBUM_WORDS)]} {ALBUM_NOUNS[(album_number * 3) % len(ALBUM_NOUNS)]}'
			album_folder = options.output / artist / title
			album_folder.mkdir(parents=True, exist_ok=True)
			cover = covers[album_number % len(covers)]
			shutil.copyfile(cover, album_folder / f'cover{cover.suffix.lower()}')
			for track_number in range(1, options.tracks + 1):
				track_title = TRACK_WORDS[(album_number + track_number) % len(TRACK_WORDS)]
				path = album_folder / f'{track_number:02d} - {track_title}.flac'
				encode_track(path, options.seconds)
				tags = FLAC(path)
				tags['title'], tags['artist'], tags['album'] = track_title, artist, title
				tags['tracknumber'] = str(track_number)
				tags.save()
			album_number += 1
	print(f'{album_number} albums in {options.output}')


if __name__ == '__main__':
	main()
