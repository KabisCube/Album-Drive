"""Writes a folder of awkward library layouts for tools/check_library_scan.py: disc folders, an album inside an
album, untagged and damaged files, competing cover names, a symbolic link loop, mixed and missing artists,
dates only in folder names, and names that sort differently as numbers and as text.

Usage: make_scan_cases.py <output folder> <folder of pictures>
  each competing cover gets a different picture (the first ones in name order), so a wrong choice shows
Needs ffmpeg on the PATH and mutagen. Never writes outside the output folder."""
import shutil
import subprocess
import sys
from pathlib import Path

from mutagen.flac import FLAC
from mutagen.id3 import ID3, TALB, TIT2, TPE1, TPE2, TRCK

SECONDS = 2


def tone(path):
	codec = {'.flac': ['-c:a', 'flac'], '.mp3': ['-c:a', 'libmp3lame', '-b:a', '128k'],
			'.ogg': ['-c:a', 'libvorbis']}[path.suffix]
	path.parent.mkdir(parents=True, exist_ok=True)
	subprocess.run(['ffmpeg', '-hide_banner', '-loglevel', 'error', '-y', '-f', 'lavfi', '-i',
		f'sine=frequency=440:duration={SECONDS}', *codec, str(path)], check=True)


def flac(path, **tags):
	tone(path)
	audio = FLAC(path)
	for key, value in tags.items():
		audio[key] = value
	audio.save()


def mp3(path, title=None, artist=None, album=None, album_artist=None, track=None):
	tone(path)
	tags = ID3()
	for frame, value in ((TIT2, title), (TPE1, artist), (TALB, album), (TPE2, album_artist), (TRCK, track)):
		if value is not None:
			tags.add(frame(encoding=3, text=value))
	tags.save(path)


def main():
	output = Path(sys.argv[1])
	pictures = sorted(path for path in Path(sys.argv[2]).iterdir() if path.suffix.lower() in {'.jpg', '.jpeg', '.png'})
	cover = pictures[0]
	if output.exists():
		sys.exit(f'{output} exists; give a new folder')
	# Two discs in named disc folders, with track numbers that restart.
	for disc in (1, 2):
		for number in (1, 2):
			flac(output / 'Band A' / 'Double Album' / f'Disc {disc}' / f'{number:02d} Song.flac',
				title=f'Disc {disc} song {number}', artist='Band A', album='Double Album', tracknumber=str(number))
	shutil.copyfile(cover, output / 'Band A' / 'Double Album' / 'folder.jpg')
	# An album inside an album: the inner one keeps its own cover, the outer one must not borrow it.
	flac(output / 'Band B' / 'Outer' / '01 Outer.flac', title='Outer', artist='Band B', album='Outer')
	flac(output / 'Band B' / 'Outer' / 'Bonus' / '01 Inner.flac', title='Inner', artist='Band B', album='Bonus')
	shutil.copyfile(pictures[1], output / 'Band B' / 'Outer' / 'Bonus' / 'cover.jpg')
	# Untagged files, names sorting as numbers, a date only in the folder name, no artist anywhere.
	for name in ('10 ten.mp3', '2 two.mp3', '1 one.mp3'):
		tone(output / 'Music' / 'Untitled (1999.04.07)' / name)
	# Competing covers: a front cover beats cover.jpg, a "back front" picture is not a front cover.
	for number in (1, 2):
		mp3(output / 'Band C' / 'Covers' / f'0{number}.mp3', title=f'Song {number}', artist='Band C', album='Covers', track=str(number))
	for picture, name in zip(pictures[2:], ('cover.jpg', 'Front Cover.PNG', 'back front.jpg', 'scan.jpg', '.hidden front.jpg')):
		shutil.copyfile(picture, output / 'Band C' / 'Covers' / name)
	# Two front covers at different depths: the shallower one wins.
	(output / 'Band C' / 'Covers' / 'Scans').mkdir()
	shutil.copyfile(pictures[7], output / 'Band C' / 'Covers' / 'Scans' / 'front.jpg')
	# Mixed artists without an album artist, and an album artist that wins over track artists.
	mp3(output / 'Mixes' / 'Various' / '01.mp3', title='One', artist='Singer One', album='Various')
	mp3(output / 'Mixes' / 'Various' / '02.mp3', title='Two', artist='Singer Two', album='Various')
	mp3(output / 'Mixes' / 'Led' / '01.mp3', title='One', artist='Guest', album='Led', album_artist='Leader')
	mp3(output / 'Mixes' / 'Led' / '02.mp3', title='Two', album='Led')
	# A damaged file next to a good one: it is still listed, under its file name.
	mp3(output / 'Band D' / 'Damaged' / '01 Good.mp3', title='Good', artist='Band D', album='Damaged')
	(output / 'Band D' / 'Damaged' / '02 Broken.mp3').write_bytes(b'ID3\x04\x00\x00\x00\x00\x00\x10' + b'\x00' * 32)
	# A symbolic link back up the tree, which must not be followed, and a damaged cover that must be skipped.
	(output / 'Band D' / 'loop').symlink_to('..', target_is_directory=True)
	(output / 'Band D' / 'Damaged' / 'cover.jpg').write_bytes(b'\xff\xd8\xff\xe0 not really a jpeg')
	# Albums whose titles differ only by numbers and case.
	for title in ('Part 10', 'part 9', 'Part 9b'):
		flac(output / 'Band E' / title / '01.flac', title='x', artist='Band E', album=title)
	print(f'scan cases in {output}')


if __name__ == '__main__':
	main()
