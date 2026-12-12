"""Makes the awkward Windows folders the app copes with through '\\\\?\\' paths (src/file_paths.py), each holding a
copy of the same two music files, and writes manifest.txt (case name, tab, folder path without the prefix).

Usage: make_folders.py <output folder> <music file> [<music file> ...]
The music files are only read.
"""

import os
from pathlib import Path
import shutil
import sys

LONG_PATH_TARGET = 300
LONG_PART = 'Long folder name for the path length test'


def extended(path):
	# No abspath here: it drops the trailing dots and spaces this test needs.
	return '\\\\?\\' + path


def make_case(root, name, parts, music):
	folder = os.path.join(root, *parts)
	os.makedirs(extended(folder), exist_ok=True)
	for source in music:
		shutil.copyfile(source, extended(os.path.join(folder, Path(source).name)))
	return f'{name}\t{folder}\n'


root = os.path.normpath(os.path.abspath(sys.argv[1]))
music = sys.argv[2:]
os.makedirs(root, exist_ok=True)
long_parts = []
while len(os.path.join(root, 'long', *long_parts)) < LONG_PATH_TARGET:
	long_parts.append(LONG_PART)
cases = [
	('plain', ['Plain album']),
	('trailing dot', ['Album.']),
	('trailing space', ['Album ']),
	('device name', ['AUX']),
	('long path', ['long', *long_parts]),
	('non-ASCII', ['アルバム Альбом']),
]
with open(os.path.join(root, 'manifest.txt'), 'w', encoding='utf-8') as manifest:
	for name, parts in cases:
		manifest.write(make_case(root, name, parts, music))
