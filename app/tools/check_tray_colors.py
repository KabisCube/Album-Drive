"""Checks the C++ tray colours (tests/tray_color_dump.cpp) against the Python app's case_shell.artwork_tray_color,
and the 48 x 48 sample behind them against Pillow's resize, for every JPEG and PNG below the given folders.

Usage: check_tray_colors.py <tray_color_dump program> <folder> [folder ...]
Run with the Python environment the app uses. Prints every difference; exits 1 if there is any."""
import hashlib
import os
import subprocess
import sys
from io import BytesIO
from pathlib import Path

os.environ.setdefault('QT_QPA_PLATFORM', 'offscreen')
sys.path.insert(0, str(Path(__file__).resolve().parents[2] / 'src'))
from PIL import Image
from case_shell import artwork_tray_color

SAMPLE_SIDE = 48


def python_result(data):
	tray = artwork_tray_color(data) or 'none'
	with Image.open(BytesIO(data)) as source:
		image = source.convert('RGBA')
		side = min(image.size)
		left, top = (image.width - side) // 2, (image.height - side) // 2
		image = image.crop((left, top, left + side, top + side)).resize((SAMPLE_SIDE, SAMPLE_SIDE))
	return tray, hashlib.md5(image.tobytes()).hexdigest()


def main():
	program, folders = sys.argv[1], sys.argv[2:]
	paths = sorted(str(path) for folder in folders for path in Path(folder).rglob('*')
				if path.suffix.lower() in {'.jpg', '.jpeg', '.png'})
	result = subprocess.run([program, '-platform', 'offscreen'], input='\n'.join(paths) + '\n', capture_output=True,
						text=True, check=True)
	lines = result.stdout.splitlines()
	if len(lines) != len(paths):
		sys.exit(f'{len(lines)} lines for {len(paths)} pictures')
	trays = samples = coloured = 0
	for path, line in zip(paths, lines):
		tray, sample = line.split(' ')
		expected_tray, expected_sample = python_result(Path(path).read_bytes())
		coloured += expected_tray != 'none'
		if tray != expected_tray:
			trays += 1
			print(f'TRAY {path}: python {expected_tray}, c++ {tray}')
		if sample != expected_sample:
			samples += 1
			print(f'SAMPLE {path}: the 48 x 48 pixels differ')
	print(f'{len(paths)} pictures ({coloured} with a coloured tray in Python): {trays} tray and {samples} sample differences')
	sys.exit(1 if trays or samples else 0)


if __name__ == '__main__':
	main()
