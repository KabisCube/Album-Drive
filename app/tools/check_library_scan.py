"""Checks the C++ library scan (tests/library_scan_dump.cpp) against the Python app's library.scan_library.

Usage: check_library_scan.py <library_scan_dump program> <music folder>
Run with the Python environment the app uses. Both sides only read the folder. Track lengths come from different
readers (TagLib and mutagen), so they are compared with a tolerance and the largest difference is printed.
Exits 1 on any other difference."""
import hashlib
import json
import os
import subprocess
import sys
from pathlib import Path

os.environ.setdefault('QT_QPA_PLATFORM', 'offscreen')
sys.path.insert(0, str(Path(__file__).resolve().parents[2] / 'src'))
from library import scan_library

SECONDS_TOLERANCE = 0.5


def python_albums(root):
	albums, _ = scan_library(Path(root))
	return [{'folder': str(album.folder), 'title': album.title, 'artist': album.artist,
			'has_album_title': album.has_album_title, 'release_date': album.release_date,
			'artwork': hashlib.md5(album.artwork).hexdigest(),
			'tracks': [{'path': str(track.path), 'title': track.title, 'artist': track.artist, 'album': track.album,
						'disc': track.disc, 'number': track.number, 'seconds': track.seconds,
						'release_date': track.release_date} for track in album.tracks]} for album in albums]


def main():
	program, root = sys.argv[1], sys.argv[2]
	result = subprocess.run([program, '-platform', 'offscreen'], input=root + '\n', capture_output=True, text=True, check=True)
	actual, expected = json.loads(result.stdout), python_albums(root)
	problems, largest_gap = [], 0.0
	if [album['folder'] for album in actual] != [album['folder'] for album in expected]:
		problems.append(f'album order or set differs:\n python {[a["folder"] for a in expected]}\n c++    {[a["folder"] for a in actual]}')
	for mine, theirs in zip(actual, expected):
		for key in ('title', 'artist', 'has_album_title', 'release_date', 'artwork'):
			if mine[key] != theirs[key]:
				problems.append(f'{theirs["folder"]}: {key} python {theirs[key]!r}, c++ {mine[key]!r}')
		if [t['path'] for t in mine['tracks']] != [t['path'] for t in theirs['tracks']]:
			problems.append(f'{theirs["folder"]}: track order differs')
			continue
		for my_track, their_track in zip(mine['tracks'], theirs['tracks']):
			for key in ('title', 'artist', 'album', 'disc', 'number', 'release_date'):
				if my_track[key] != their_track[key]:
					problems.append(f'{their_track["path"]}: {key} python {their_track[key]!r}, c++ {my_track[key]!r}')
			gap = abs(my_track['seconds'] - their_track['seconds'])
			largest_gap = max(largest_gap, gap)
			if gap > SECONDS_TOLERANCE:
				problems.append(f'{their_track["path"]}: seconds python {their_track["seconds"]}, c++ {my_track["seconds"]}')
	tracks = sum(len(album['tracks']) for album in expected)
	print('\n'.join(problems))
	print(f'{len(expected)} albums, {tracks} tracks: {len(problems)} differences; largest length gap {largest_gap:.3f} s')
	sys.exit(1 if problems else 0)


if __name__ == '__main__':
	main()
