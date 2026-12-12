"""Compares TagLib with the app's mutagen code on real music files, read-only.

For every file in the sample folder (copies of files from the phone's music folder):
  - the phone's TagLib scan (scan.jsonl from the APK) against desktop TagLib on the copy: same build, same result?
  - TagLib against the app's own reading: editor fields (metadata.read_document), library values
    (library._read_track) and the cover (library.embedded_art), and the length.
Nothing is written. Run with a Python that has the app's requirements (mutagen, Pillow):
  python compare_real.py <tag_tool> <sample folder> <phone scan.jsonl> <phone folder the sample came from>
"""
import collections
import json
import subprocess
import sys
import types
from pathlib import Path

REPOSITORY = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(REPOSITORY / 'src'))

import library  # noqa: E402
import metadata  # noqa: E402

from compare import LIBRARY_KEYS, sha1  # noqa: E402

SECONDS_TOLERANCE = 0.5   # lengths are estimated independently; differences above this are listed
EXAMPLES_PER_KIND = 4     # mismatch examples printed per field


def main():
	tool, sample, scan_path, phone_root = Path(sys.argv[1]), Path(sys.argv[2]), Path(sys.argv[3]), sys.argv[4].rstrip('/')
	phone = {}
	for line in scan_path.open():
		report = json.loads(line)
		phone[report.pop('path')] = report
	files = sorted(path for path in sample.rglob('*') if path.is_file())
	mismatches = collections.defaultdict(list)
	length_differences = []
	errors = []
	counts = collections.Counter()
	for path in files:
		relative = path.relative_to(sample).as_posix()
		counts['files'] += 1
		result = subprocess.run([str(tool), 'read', str(path)], capture_output=True, text=True)
		taglib = json.loads(result.stdout)
		taglib.pop('path')
		phone_report = phone.get(f'{phone_root}/{relative}')
		if phone_report is None:
			counts['not in phone scan'] += 1
		elif phone_report != taglib:
			mismatches['phone TagLib vs desktop TagLib'].append(relative)
		if not taglib['opened']:
			errors.append(f'TagLib cannot open {relative} ({taglib["file_type"]})')
		try:
			document = metadata.read_document(types.SimpleNamespace(path=path, cd_source=''))
			track, art, album_artist = library._read_track(path, True)
		except Exception as error:  # the app's own reading failing is a result too
			errors.append(f'app cannot read {relative}: {type(error).__name__}: {error}')
			continue
		if not taglib['opened']:
			continue
		counts['compared'] += 1
		for field, value in document.fields.items():
			if taglib['fields'].get(field) != value:
				mismatches[f'field {field}'].append(f'{relative}: app {value!r}, TagLib {taglib["fields"].get(field)!r}')
		app_library = {'title': track.title, 'artist': track.artist, 'album': track.album, 'release_date': track.release_date,
					'album_artist': album_artist, 'number': track.number, 'disc': track.disc}
		for key in LIBRARY_KEYS:
			if taglib['library'][key] != app_library[key]:
				mismatches[f'library {key}'].append(f'{relative}: app {app_library[key]!r}, TagLib {taglib["library"][key]!r}')
		if taglib['artwork_sha1'] != sha1(art):
			mismatches['cover'].append(f'{relative}: app {len(art)} bytes, TagLib {taglib["artwork_bytes"]} bytes')
		counts['with cover (app)'] += bool(art)
		difference = abs(taglib['library']['seconds'] - track.seconds)
		if difference > SECONDS_TOLERANCE:
			length_differences.append(f'{relative}: app {track.seconds:.2f} s, TagLib {taglib["library"]["seconds"]:.2f} s')
	print(dict(counts))
	for error in errors:
		print('ERROR', error)
	if not mismatches:
		print('No mismatches.')
	for kind, items in sorted(mismatches.items()):
		print(f'MISMATCH {kind}: {len(items)} files')
		for item in items[:EXAMPLES_PER_KIND]:
			print('    ' + item)
	print(f'Lengths more than {SECONDS_TOLERANCE} s apart: {len(length_differences)}')
	for item in length_differences[:EXAMPLES_PER_KIND * 2]:
		print('    ' + item)


if __name__ == '__main__':
	main()
