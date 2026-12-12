"""Checks the rewrite's "All tags" tab (TagLib PropertyMap, tag_tool props / setprops) against the app's own reading.

For every input file (from make_check_inputs.py), on copies in the work folder:
  - saving with no changes must leave everything the app reads unchanged (editor fields, library values, cover,
    and mutagen's native tags: same names, values compared as the app's JSON);
  - adding, changing and removing a custom field: what the app sees for it, and that nothing else changes;
  - changing a standard field (TITLE): the app's title field follows;
  - removing each unsupported item on its own: which native tags disappear.
Run with a Python that has the app's requirements (mutagen, Pillow):
  python props_check.py <tag_tool> <inputs folder> <work folder>
"""
import json
import shutil
import subprocess
import sys
import types
from pathlib import Path

REPOSITORY = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(REPOSITORY / 'src'))

import library  # noqa: E402
import metadata  # noqa: E402

from compare import LIBRARY_KEYS, sha1  # noqa: E402

# MOOD is a name TagLib maps to a native tag (ID3 TMOO); ALBUMDRIVE TEST is one it knows in no format.
CUSTOM_NAMES = ['MOOD', 'ALBUMDRIVE TEST']
CUSTOM_VALUES = ['Calm', 'Relaxed']     # two values, to see how each format keeps several
CHANGED_CUSTOM_VALUES = ['Happy']
CHANGED_TITLE = 'Changed title ü'
NATIVE_VALUE_CHARACTERS = 160           # how much of a changed native value to print
SKIPPED_SUFFIXES = {'.aac', '.jpg', '.json'}  # raw AAC has no tags in the app; the rest are not music

failures = []


def check(label, passed, detail=''):
	print(('PASS ' if passed else 'FAIL ') + label + ('' if passed or not detail else '\n       ' + detail))
	if not passed:
		failures.append(label)


def tool_json(tool, *arguments):
	result = subprocess.run([str(tool), *map(str, arguments)], capture_output=True, text=True)
	return json.loads(result.stdout.strip().splitlines()[-1])


def set_properties(tool, path, work, changes=None, remove_unsupported=None):
	request = work / 'props-request.json'
	request.write_text(json.dumps({'set': changes or {}, 'remove_unsupported': remove_unsupported or []}, ensure_ascii=False))
	return tool_json(tool, 'setprops', path, request)


def app_view(path):
	"""Everything the app reads from the file."""
	document = metadata.read_document(types.SimpleNamespace(path=path, cd_source=''))
	track, art, album_artist = library._read_track(path, True)
	library_values = {'title': track.title, 'artist': track.artist, 'album': track.album, 'release_date': track.release_date,
					'album_artist': album_artist, 'number': track.number, 'disc': track.disc}
	return {'fields': dict(document.fields), 'library': {key: library_values[key] for key in LIBRARY_KEYS},
			'art': sha1(art), 'native': dict(document.tags)}


def short(value):
	return value if len(value) <= NATIVE_VALUE_CHARACTERS else value[:NATIVE_VALUE_CHARACTERS] + '…'


def view_differences(before, after, ignore_native=()):
	"""What changed between two app views, as readable lines."""
	lines = []
	for part in ('fields', 'library'):
		for key in sorted(set(before[part]) | set(after[part])):
			if before[part].get(key) != after[part].get(key):
				lines.append(f'{part} {key}: {before[part].get(key)!r} -> {after[part].get(key)!r}')
	if before['art'] != after['art']:
		lines.append(f'cover {before["art"] or "none"} -> {after["art"] or "none"}')
	for key in sorted(set(before['native']) | set(after['native'])):
		if key in ignore_native or before['native'].get(key) == after['native'].get(key):
			continue
		if key not in after['native']:
			lines.append(f'native {key} removed')
		elif key not in before['native']:
			lines.append(f'native {key} added: {short(after["native"][key])}')
		else:
			lines.append(f'native {key} changed: {short(before["native"][key])} -> {short(after["native"][key])}')
	return lines


def fresh_copy(source, work, label):
	# Same file name in its own folder: untagged files get their title from the name.
	folder = work / label
	folder.mkdir(exist_ok=True)
	path = folder / source.name
	shutil.copy(source, path)
	return path


def run_file(tool, source, work):
	name = source.name
	original = app_view(source)
	before = tool_json(tool, 'props', source)
	if not before['opened']:
		check(f'{name}: TagLib opens the tag', False)
		return
	print(f'---- {name}: unsupported {before["unsupported"]}')

	path = fresh_copy(source, work, 'noop')
	result = set_properties(tool, path, work)
	changes = view_differences(original, app_view(path))
	check(f'{name}: saving without changes keeps what the app reads', not result['error'] and not changes,
		'; '.join(([result['error']] if result['error'] else []) + changes))
	check(f'{name}: saving without changes rejects nothing', not result['rejected'], str(result['rejected']))

	for custom_name in CUSTOM_NAMES:
		path = fresh_copy(source, work, 'custom')
		result = set_properties(tool, path, work, {custom_name: CUSTOM_VALUES})
		added = app_view(path)
		taglib_after = tool_json(tool, 'props', path)['properties']
		check(f'{name}: custom {custom_name} added, TagLib reads it back', not result['error'] and taglib_after.get(custom_name) == CUSTOM_VALUES,
			f'error {result["error"]!r}, rejected {result["rejected"]}, TagLib reads {taglib_after.get(custom_name)!r}')
		print(f'    app sees after adding {custom_name}: ' + ('; '.join(view_differences(original, added)) or 'nothing'))
		result = set_properties(tool, path, work, {custom_name: CHANGED_CUSTOM_VALUES})
		taglib_after = tool_json(tool, 'props', path)['properties']
		check(f'{name}: custom {custom_name} changed', not result['error'] and taglib_after.get(custom_name) == CHANGED_CUSTOM_VALUES,
			f'TagLib reads {taglib_after.get(custom_name)!r}')
		result = set_properties(tool, path, work, {custom_name: []})
		changes = view_differences(original, app_view(path))
		check(f'{name}: custom {custom_name} removed, the rest as before', not result['error'] and not changes, '; '.join(changes))

	path = fresh_copy(source, work, 'title')
	# WMA lists its own names (see asfProperties in tag_fields.cpp); the other formats TagLib's generic ones.
	title_name = 'Title' if source.suffix == '.wma' else 'TITLE'
	result = set_properties(tool, path, work, {title_name: [CHANGED_TITLE]})
	after = app_view(path)
	others = [line for line in view_differences(original, after) if not line.startswith(('fields title', 'library title'))]
	check(f'{name}: {title_name} changed, the app reads it', not result['error'] and after['fields']['title'] == CHANGED_TITLE
		and after['library']['title'] == CHANGED_TITLE, f'app title {after["fields"]["title"]!r}, error {result["error"]!r}')
	print('    other changes after setting TITLE: ' + ('; '.join(others) or 'none'))

	for item in before['unsupported']:
		path = fresh_copy(source, work, 'unsupported')
		result = set_properties(tool, path, work, remove_unsupported=[item])
		after_props = tool_json(tool, 'props', path)
		check(f'{name}: unsupported {item} removed', not result['error'] and item not in after_props['unsupported'],
			f'still listed: {after_props["unsupported"]}')
		print(f'    app sees after removing {item}: ' + ('; '.join(view_differences(original, app_view(path))) or 'nothing'))


def main():
	tool, inputs, work = Path(sys.argv[1]), Path(sys.argv[2]), Path(sys.argv[3])
	work.mkdir(parents=True, exist_ok=True)
	for source in sorted(inputs.iterdir()):
		if source.suffix in SKIPPED_SUFFIXES or source.name.startswith(('back', 'png', 'request')):
			continue
		run_file(tool, source, work)
	print(f'{len(failures)} failures')
	for label in failures:
		print('  ' + label)


if __name__ == '__main__':
	main()
