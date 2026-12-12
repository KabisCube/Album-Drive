"""Runs the current app's own CD code (src/optical_discs.py) to give the C++ test something to compare with.

Usage: app_reference.py list
       app_reference.py read <track number> <output.wav>
"""

from pathlib import Path
import sys
from types import SimpleNamespace

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / 'src'))
from optical_discs import discover_discs, prepare_audio


def audio_disc():
	return next(disc for disc in discover_discs() if disc.audio)


def list_discs():
	for disc in discover_discs():
		print(f'disc {disc.root} title={disc.title} identity={disc.identity} tracks={len(disc.audio)}')
		for number, start, count in disc.audio:
			print(f'track {number} start={start} sectors={count}')


def read_track(number, target):
	disc = audio_disc()
	_, start, count = next(entry for entry in disc.audio if entry[0] == number)
	track = SimpleNamespace(path=Path(target), cd_source=disc.root, cd_start=start, cd_sectors=count,
							cd_disc_id=disc.identity)
	prepare_audio(track)


if sys.argv[1] == 'list':
	list_discs()
else:
	read_track(int(sys.argv[2]), sys.argv[3])
