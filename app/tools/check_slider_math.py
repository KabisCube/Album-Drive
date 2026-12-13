"""Checks the C++ slider maths (tests/slider_math_dump.cpp) against PySide's QStyle.sliderPositionFromValue and
sliderValueFromPosition, on random ranges, values, positions and spans plus edge cases (the same ones each run).

Usage: check_slider_math.py <slider_math_dump program> [count]
Run with the Python environment the app uses. Prints every difference; exits 1 if there is any."""
import random
import subprocess
import sys

from PySide6.QtWidgets import QStyle

DEFAULT_COUNT = 200000
SEED = 20261213
# Ranges a timeline (milliseconds, up to many hours) and a volume slider have, plus the edges of the arithmetic.
LARGEST_RANGE = 2 ** 31 - 1
EXACT_RANGE_LIMIT = (2 ** 31 - 1) // 4096
LARGEST_SPAN = 8192


def random_case(rng):
	kind = rng.random()
	if kind < .3:
		minimum, maximum = 0, rng.randint(0, 100)
	elif kind < .7:
		minimum, maximum = 0, rng.randint(0, 3 * 60 * 60 * 1000)
	elif kind < .8:
		minimum, maximum = 0, EXACT_RANGE_LIMIT + rng.randint(-3, 3)
	else:
		minimum = rng.randint(-LARGEST_RANGE // 2, LARGEST_RANGE // 2)
		maximum = minimum + rng.randint(-5, LARGEST_RANGE // 2)
	span = rng.choice((rng.randint(-2, 2), rng.randint(0, 4096), rng.randint(0, LARGEST_SPAN)))
	upside_down = rng.random() < .2
	if rng.random() < .5:
		low, high = min(minimum, maximum), max(minimum, maximum)
		value = rng.randint(low - 10, high + 10) if rng.random() < .9 else rng.choice((low, high))
		value = max(-2 ** 31, min(2 ** 31 - 1, value))
		return 'position', minimum, maximum, value, span, upside_down
	position = rng.randint(-5, max(0, span) + 5)
	return 'value', minimum, maximum, position, span, upside_down


def main():
	program = sys.argv[1]
	count = int(sys.argv[2]) if len(sys.argv) > 2 else DEFAULT_COUNT
	rng = random.Random(SEED)
	cases = [random_case(rng) for _ in range(count)]
	text = ''.join(f'{q} {a} {b} {c} {d} {int(e)}\n' for q, a, b, c, d, e in cases)
	answers = subprocess.run([program], input=text, capture_output=True, text=True, check=True).stdout.split()
	differences = 0
	for (question, minimum, maximum, given, span, upside_down), answer in zip(cases, answers, strict=True):
		if question == 'position':
			expected = QStyle.sliderPositionFromValue(minimum, maximum, given, span, upside_down)
		else:
			expected = QStyle.sliderValueFromPosition(minimum, maximum, given, span, upside_down)
		if int(answer) != expected:
			differences += 1
			if differences <= 20:
				print('difference:', question, minimum, maximum, given, span, upside_down, 'C++', answer, 'Python', expected)
	print(f'{len(cases)} cases, {differences} differences')
	return 1 if differences else 0


if __name__ == '__main__':
	sys.exit(main())
