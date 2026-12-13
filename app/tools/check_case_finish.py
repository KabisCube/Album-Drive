"""Checks that the C++ scratches (tests/case_finish_dump.cpp) are the Python app's case_finish.finish_for_album,
for made-up keys and the album folders of any folders given.

Usage: check_case_finish.py <case_finish_dump program> [music folder ...]
Run with the Python environment the app uses (PySide6, mutagen, Pillow). Prints the first difference and exits 1."""
import json
import os
import subprocess
import sys
from pathlib import Path

os.environ.setdefault('QT_QPA_PLATFORM', 'offscreen')
REPO_FOLDER = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(REPO_FOLDER / 'src'))
from case_finish import finish_for_album

MADE_UP_KEY_COUNT = 2000


def made_up_keys():
	keys = ['', 'a', '/music/Artist/Album', 'C:\\Music\\Ärtist\\Albüm', 'x' * 300, '音楽/アルバム']
	keys += [f'/home/user/Music/Artist {index}/Album {index * 7}' for index in range(MADE_UP_KEY_COUNT)]
	return keys


def folder_keys(folders):
	keys = []
	for folder in folders:
		for directory, _, files in os.walk(folder):
			if any(Path(name).suffix.lower() in {'.flac', '.mp3', '.ogg', '.opus', '.m4a', '.wav'} for name in files):
				keys.append(str(Path(directory)))
	return keys


def python_scratches(key):
	# Compared exactly: both sides do the same arithmetic in the same order with the same libm functions.
	return [{'points': [list(point) for point in scratch.points], 'width': scratch.width, 'alphas': list(scratch.alphas)}
			for scratch in finish_for_album(key).scratches]


def main():
	program, folders = sys.argv[1], sys.argv[2:]
	keys = made_up_keys() + folder_keys(folders)
	result = subprocess.run([program], input='\n'.join(keys) + '\n', capture_output=True, text=True, check=True)
	lines = result.stdout.splitlines()
	if len(lines) != len(keys):
		sys.exit(f'{len(lines)} lines for {len(keys)} keys')
	for key, line in zip(keys, lines):
		expected, actual = python_scratches(key), json.loads(line)
		if expected != actual:
			print(f'DIFFERENT for {key!r}:\n python {json.dumps(expected)[:600]}\n c++    {json.dumps(actual)[:600]}')
			sys.exit(1)
	print(f'same scratches for all {len(keys)} keys')


if __name__ == '__main__':
	main()
