"""Checks the C++ colour rules (tests/color_rules_dump.cpp) against the Python app's color_rules and
open_case.readable_paper_text, on random colours, palettes and contrast floors (the same ones each run).

Usage: check_color_rules.py <color_rules_dump program> [count]
Run with the Python environment the app uses. Prints every difference; exits 1 if there is any."""
import os
import random
import subprocess
import sys
from pathlib import Path

os.environ.setdefault('QT_QPA_PLATFORM', 'offscreen')
sys.path.insert(0, str(Path(__file__).resolve().parents[2] / 'src'))
from PySide6.QtGui import QColor
from color_rules import artwork_text_color, color_contrast
from open_case import readable_paper_text

DEFAULT_COUNT = 20000
SEED = 20261213
LONGEST_PALETTE = 6
MOST_BACKGROUNDS = 3
MINIMUMS = (3, 4.5, 4.6, 7, 12, 21)


def random_color(rng):
	kind = rng.random()
	if kind < .2:
		level = rng.randint(0, 255)
		return '#%02x%02x%02x' % (level, level, level)
	if kind < .3:
		return '#%02x%02x%02x' % tuple(rng.choice((0, 1, 2, 15, 16, 17, 243, 244, 245, 254, 255)) for _ in range(3))
	return '#%02x%02x%02x' % tuple(rng.randint(0, 255) for _ in range(3))


def main():
	program = sys.argv[1]
	count = int(sys.argv[2]) if len(sys.argv) > 2 else DEFAULT_COUNT
	rng = random.Random(SEED)
	questions, answers = [], []
	for _ in range(count):
		kind = rng.choice(('readable', 'text', 'contrast'))
		if kind == 'readable':
			background, preferred = random_color(rng), random_color(rng)
			questions.append(f'readable {background} {preferred}')
			answers.append(readable_paper_text(QColor(background), QColor(preferred)).name())
		elif kind == 'text':
			minimum = rng.choice(MINIMUMS)
			backgrounds = [random_color(rng) for _ in range(rng.randint(1, MOST_BACKGROUNDS))]
			palette = [random_color(rng) for _ in range(rng.randint(0, LONGEST_PALETTE))]
			questions.append(f'text {minimum} {",".join(backgrounds)} {",".join(palette) or "-"}')
			answers.append(artwork_text_color([QColor(name) for name in backgrounds], [QColor(name) for name in palette],
											minimum).name())
		else:
			first, second = random_color(rng), random_color(rng)
			questions.append(f'contrast {first} {second}')
			answers.append(repr(color_contrast(QColor(first), QColor(second))))
	result = subprocess.run([program], input='\n'.join(questions) + '\n', capture_output=True, text=True, check=True)
	lines = result.stdout.splitlines()
	if len(lines) != len(questions):
		sys.exit(f'{len(lines)} answers for {len(questions)} questions')
	differences = 0
	for question, expected, line in zip(questions, answers, lines):
		if line != expected and not (question.startswith('contrast') and float(line) == float(expected)):
			differences += 1
			print(f'{question}: python {expected}, c++ {line}')
	print(f'{len(questions)} questions: {differences} differences')
	sys.exit(1 if differences else 0)


if __name__ == '__main__':
	main()
