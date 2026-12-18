"""Checks the C++ cover theme colours (tests/theme_colors_dump.cpp) against the Python app's
app_theme.artwork_theme_colors, for every JPEG and PNG below the given folders.

Usage: check_theme_colors.py [--mode any|light|dark] <theme_colors_dump program> <folder> [folder ...]
Run with the Python environment the app uses. Prints every difference; exits 1 if there is any."""
import os
import subprocess
import sys
from pathlib import Path

os.environ.setdefault('QT_QPA_PLATFORM', 'offscreen')
sys.path.insert(0, str(Path(__file__).resolve().parents[2] / 'src'))
from app_theme import artwork_theme_colors

ROLES = ('themeBackground', 'textColor', 'themeHighlight', 'themeAccent', 'themeBackgroundAccent')


def python_result(data, mode):
	colors = artwork_theme_colors(data, mode)
	return 'none' if colors is None else ' '.join(colors[role] for role in ROLES)


def main():
	arguments = sys.argv[1:]
	mode = 'any'
	if arguments[:1] == ['--mode']:
		mode, arguments = arguments[1], arguments[2:]
	program, folders = arguments[0], arguments[1:]
	paths = sorted(str(path) for folder in folders for path in Path(folder).rglob('*')
				if path.suffix.lower() in {'.jpg', '.jpeg', '.png'})
	result = subprocess.run([program, '-platform', 'offscreen', '--mode', mode], input='\n'.join(paths) + '\n', capture_output=True,
						text=True, check=True)
	lines = result.stdout.splitlines()
	if len(lines) != len(paths):
		sys.exit(f'{len(lines)} lines for {len(paths)} pictures')
	differences = 0
	for path, line in zip(paths, lines):
		expected = python_result(Path(path).read_bytes(), mode)
		if line != expected:
			differences += 1
			print(f'{path}:\n  python {expected}\n  c++    {line}')
	print(f'{len(paths)} pictures ({mode}): {differences} differences')
	sys.exit(1 if differences else 0)


if __name__ == '__main__':
	main()
