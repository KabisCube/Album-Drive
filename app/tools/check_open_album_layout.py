"""Compares OpenAlbumLayout (app/src/case/open_album_layout.cpp) with the Python app's open album, as dumped by a
script that opens albums in the Python app at several window sizes (one JSON line per album and size).
Usage: check_open_album_layout.py <open_album_layout_dump> <font file> <dump.jsonl>...
The dumps hold no track numbers; the albums dumped are numbered 1 to N, which is what this feeds."""
import json
import subprocess
import sys

TOLERANCE = 0.01


def rect(value):
	return [value['x'], value['y'], value['width'], value['height']]


def near(a, b):
	return all(abs(x - y) <= TOLERANCE for x, y in zip(a, b)) and len(a) == len(b)


def main():
	program, font, *dumps = sys.argv[1:]
	records = []
	for dump in dumps:
		with open(dump) as lines:
			records.extend(json.loads(line) for line in lines if line.strip())
	inputs = []
	for record in records:
		x, _, width, height = record['presentation']
		inputs.append(json.dumps({'x': x, 'width': width, 'height': height, 'sideRoom': record['side_room'], 'windowWidth': record['window'][0],
			'title': '' if record['title_hidden'] else record['album'],
			'numbers': [str(number) for number in range(1, record['tracks'] + 1)],
			'portrait': record['portrait_mix'] == 1}))
	result = subprocess.run([program, font], input='\n'.join(inputs) + '\n', capture_output=True, text=True, check=True)
	failures = 0
	for record, line in zip(records, result.stdout.splitlines()):
		ours = json.loads(line)
		rest = ours['portrait' if record['portrait_mix'] == 1 else 'landscape']
		inside = ours['inside']
		viewport_width = inside['table']['width'] - inside['leftWall'] - inside['rightWall'] - (
			inside['scrollBarWidth'] if record['bar_visible'] else 0)
		checks = {
			'front': (rect(rest['front']), record['front']),
			'front_image': (rect(rest['caseRect']), [a + b for a, b in zip(record['front_image'][:2], record['front'][:2])] + record['front_image'][2:]),
			'booklet': (rect(rest['booklet']), record['booklet']),
			'face': (rect(inside['face']), record['face']),
			'title': (rect(inside['title']), record['title'] if not record['title_hidden'] else [0, 0, 0, 0]),
			'table': (rect(inside['table']), record['table']),
			'well_offset': ([inside['wellX'], inside['wellY']], record['well_offset']),
			'section': ([inside['section']], [record['default_section']]),
			'line_gap': ([inside['lineGap']], [record['line_gap']]),
			'edge_room': ([inside['firstRowExtra']], [record['edge_room']]),
			'columns': ([inside['numberWidth'], viewport_width - inside['numberWidth']], record['column_widths']),
			'fitted_height': ([inside['fittedHeight']], [record['fitted_paper_height']]),
			'covered': ([rest['covered']], [record['covered']]),
			'overflow': ([rest['overflow']], [record['overflow'][str(record['portrait_mix'] == 1)]]),
		}
		if record['bar_visible']:
			style = record['bar_style']
			margins = [int(part.rstrip('px;')) for part in style.split('margin:')[1].split('}')[0].split()]
			checks['bar_margins'] = ([inside['grooveTop'], inside['scrollBarSide'], inside['grooveBottom']], [margins[0], margins[1], margins[2]])
		wrong = {name: pair for name, pair in checks.items() if not near(*[list(map(float, side)) for side in pair])}
		label = f"{record['size']} {record['tracks']} tracks"
		if wrong:
			failures += 1
			print(label, 'differs:')
			for name, (mine, theirs) in wrong.items():
				print(f'  {name}: ours {mine} python {theirs}')
		else:
			print(label, 'matches')
	print(f'{len(records) - failures} of {len(records)} match')
	return 1 if failures else 0


if __name__ == '__main__':
	sys.exit(main())
