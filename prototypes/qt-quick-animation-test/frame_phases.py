"""Breaks each measured scene's frames into the phases Qt's threaded render loop reports.

Usage: frame_phases.py <log file>
The log is the test's output run with the option "qsgtiming" (desktop: stderr and stdout together,
with QT_FORCE_STDERR_LOGGING=1; Android: adb logcat -d). Qt prints, per frame, with millisecond resolution:
  gui thread:    "Frame prepared, polish=P ms, lock=L ms, blockedForSync=B ms, animations=A ms"
  render thread: "syncAndRender: start, elapsed since last call: E ms"
                 "syncAndRender: frame rendered in T ms, sync=S, render=R, swap=W"
Scenes are the stretches between the test's "measure-begin <key>" and "measure-end" lines.

For each scene, prints the mean, 95th percentile and worst of every phase, and how many frames had each phase
take at least one refresh interval on its own: such a phase alone is enough to miss a refresh."""
import re
import statistics
import sys
from collections import defaultdict

GUI_FRAME = re.compile(r'\[gui thread\] Frame prepared, polish=(\d+) ms, lock=(\d+) ms, blockedForSync=(\d+) ms, animations=(\d+) ms')
RENDER_START = re.compile(r'syncAndRender: start, elapsed since last call: (\d+) ms')
RENDER_FRAME = re.compile(r'syncAndRender: frame rendered in (\d+)ms, sync=(\d+), render=(\d+), swap=(\d+)')
BEGIN = re.compile(r'measure-begin (\S+)')
END = re.compile(r'measure-end')
REFRESH = re.compile(r'screen refresh ([\d.]+) Hz')
MISSED_FACTOR = 1.5  # as frame_meter.cpp: a gap over 1.5 refresh intervals missed at least one refresh
PERCENTILE_95 = 0.95
MILLISECONDS_PER_SECOND = 1000.0
PHASES = ('animations', 'polish', 'blockedForSync', 'sync', 'render', 'swap', 'renderGap')


def percentile(values, share):
	ordered = sorted(values)
	return ordered[min(len(ordered) - 1, int(len(ordered) * share))]


def main():
	refresh_ms = None
	scenes = []
	current = None
	with open(sys.argv[1], errors='replace') as log:
		for line in log:
			if refresh_ms is None and (match := REFRESH.search(line)):
				refresh_ms = MILLISECONDS_PER_SECOND / float(match.group(1))
			if match := BEGIN.search(line):
				current = (match.group(1), defaultdict(list))
				scenes.append(current)
				continue
			if END.search(line):
				current = None
				continue
			if current is None:
				continue
			phases = current[1]
			if match := GUI_FRAME.search(line):
				polish, _, blocked, animations = map(int, match.groups())
				phases['polish'].append(polish)
				phases['blockedForSync'].append(blocked)
				phases['animations'].append(animations)
			elif match := RENDER_START.search(line):
				phases['renderGap'].append(int(match.group(1)))
			elif match := RENDER_FRAME.search(line):
				_, sync, render, swap = map(int, match.groups())
				phases['sync'].append(sync)
				phases['render'].append(render)
				phases['swap'].append(swap)
	if refresh_ms is None:
		raise SystemExit('no "screen refresh" line in the log')
	print(f'refresh interval {refresh_ms:.2f} ms; "slow" = phase took at least one interval; '
		f'"missed" = render-thread gap over {MISSED_FACTOR} intervals')
	for key, phases in scenes:
		gaps = phases['renderGap']
		missed = sum(gap > refresh_ms * MISSED_FACTOR for gap in gaps)
		print(f'\n{key}: {len(phases["animations"])} gui frames, {len(gaps)} render frames, {missed} missed by the render-thread gap')
		for phase in PHASES:
			values = phases[phase]
			if not values:
				continue
			slow = sum(value >= refresh_ms for value in values)
			print(f'  {phase:15s} mean {statistics.fmean(values):6.2f}  p95 {percentile(values, PERCENTILE_95):4d}  '
				f'worst {max(values):4d}  slow {slow}')


if __name__ == '__main__':
	main()
