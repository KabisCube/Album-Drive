"""Measures how far the Qt Quick frame is from the app's QPainter reference, pixel by pixel.

Usage: compare.py <reference.png> <quick.png> <output folder>
Writes diff.png (differences amplified so small ones show), side_by_side.png (reference, Qt Quick, diff)
and zoom.png (a magnified corner of the right-hand case from each picture), and prints statistics.
A pixel's difference is its largest channel difference, 0 to 255."""
import sys

from PIL import Image, ImageChops

DIFF_AMPLIFICATION = 4
DIFFERENCE_LEVELS = (2, 8, 16, 32, 64)
PERCENTILES = (50, 90, 99, 99.9)
ZOOM_FACTOR = 6
# The right-hand case's lower-left corner: tray side, shadow, rim and art edge meet there.
ZOOM_BOX = (668, 255, 748, 320)
# Columns for the three cases in the test scene, for a per-case breakdown.
CASE_COLUMNS = {'left case': (0, 325), 'middle case (tilted 2 degrees)': (325, 660), 'right case': (660, 1000)}


def channel_maximum(difference):
	red, green, blue = difference.split()
	return ImageChops.lighter(ImageChops.lighter(red, green), blue)


def statistics(values):
	ordered = sorted(values)
	count = len(ordered)
	lines = [f'  pixels: {count}, mean difference {sum(ordered) / count:.3f}, largest {ordered[-1]}']
	lines.append('  percentiles: ' + ', '.join(f'{percentile}% <= {ordered[min(count - 1, int(count * percentile / 100))]}'
										for percentile in PERCENTILES))
	lines.append('  share of pixels differing by more than: ' + ', '.join(
		f'{level}: {100 * sum(1 for value in ordered if value > level) / count:.2f}%' for level in DIFFERENCE_LEVELS))
	return lines


def main():
	reference = Image.open(sys.argv[1]).convert('RGB')
	quick = Image.open(sys.argv[2]).convert('RGB')
	output_folder = sys.argv[3]
	if reference.size != quick.size:
		raise SystemExit(f'size mismatch: reference {reference.size}, Qt Quick {quick.size}')
	difference = channel_maximum(ImageChops.difference(reference, quick))
	width, height = difference.size
	values = list(difference.get_flattened_data())

	print('whole picture')
	print('\n'.join(statistics(values)))
	for name, (left, right) in CASE_COLUMNS.items():
		print(name)
		column_values = [values[row * width + column] for row in range(height) for column in range(left, right)]
		print('\n'.join(statistics(column_values)))

	amplified = difference.point(lambda value: min(255, value * DIFF_AMPLIFICATION))
	amplified.save(f'{output_folder}/diff.png')
	side_by_side = Image.new('RGB', (width, height * 3))
	side_by_side.paste(reference, (0, 0))
	side_by_side.paste(quick, (0, height))
	side_by_side.paste(amplified.convert('RGB'), (0, height * 2))
	side_by_side.save(f'{output_folder}/side_by_side.png')
	zoom_width = (ZOOM_BOX[2] - ZOOM_BOX[0]) * ZOOM_FACTOR
	zoom_height = (ZOOM_BOX[3] - ZOOM_BOX[1]) * ZOOM_FACTOR
	zoom = Image.new('RGB', (zoom_width * 3, zoom_height))
	for slot, picture in enumerate((reference, quick, amplified.convert('RGB'))):
		zoom.paste(picture.crop(ZOOM_BOX).resize((zoom_width, zoom_height), Image.NEAREST), (slot * zoom_width, 0))
	zoom.save(f'{output_folder}/zoom.png')


if __name__ == '__main__':
	main()
