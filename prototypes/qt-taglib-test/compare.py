"""Compares tag_tool (TagLib, C++) with Album Drive's own mutagen code (src/metadata.py, src/library.py).

For every format file it checks, both ways round:
  - app writes (write_metadata), TagLib reads: TagLib must see what the app itself reads back;
  - TagLib writes, app reads: the app must see what it would have seen after writing the same values itself;
  - clearing every field and the cover, in both directions;
  - a PNG cover over a file that also holds a back cover, which must survive;
  - side effects: no ID3v1 added to MP3, WAV's RIFF INFO chunk kept, the audio still decodes (ffmpeg).
Run with a Python that has the app's requirements (mutagen, Pillow):
  python compare.py <tag_tool> <folder of format-* files> <work folder>
"""
import base64
import hashlib
import io
import json
import shutil
import subprocess
import sys
import types
from pathlib import Path

REPOSITORY = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(REPOSITORY / 'src'))

import mutagen  # noqa: E402
from mutagen import asf, id3  # noqa: E402
from mutagen.flac import Picture  # noqa: E402
from mutagen.mp4 import MP4Cover  # noqa: E402
from PIL import Image  # noqa: E402

import library  # noqa: E402
import metadata  # noqa: E402

# Editor values that exercise what differs between formats: non-ASCII text, several values (lines),
# number/total pairs, an integer BPM, freeform MP4 atoms, multi-line comment and lyrics with a blank line.
VALUES = {
	'title': 'Tïtle — 日本語 ünïcode',
	'artist': 'Artist One\nArtist Two',
	'albumartist': 'Album Ärtist',
	'album': 'Album Name',
	'date': '2021-03-04',
	'originaldate': '1999-05-06',
	'tracknumber': '3/12',
	'discnumber': '1/2',
	'genre': 'Rock',
	'composer': 'Composer Name',
	'conductor': 'Conductor Name',
	'lyricist': 'Lyricist Name',
	'grouping': 'Grouping Name',
	'bpm': '128',
	'isrc': 'USRC17607839',
	'copyright': '© 2021 Label',
	'publisher': 'Label Records',
	'comment': 'Comment line one\nComment line two',
	'lyrics': 'Verse one\nVerse two\n\nChorus',
}
CLEARED = {field: '' for field in VALUES}
LIBRARY_KEYS = ('title', 'artist', 'album', 'release_date', 'album_artist', 'number', 'disc')
EDITOR_FIELD = {'title': 'title', 'artist': 'artist', 'album': 'album', 'album_artist': 'albumartist'}
SECONDS_TOLERANCE = 0.1   # TagLib and mutagen estimate lengths independently
BACK_COVER_TYPE = 4       # ID3/FLAC picture type "Cover (back)"
FRONT_COVER_TYPE = 3
COVER_SIZES = {'jpeg': (300, 300), 'png': (200, 120), 'back': (64, 64)}

failures = []


def check(label, passed, detail=''):
	print(('PASS ' if passed else 'FAIL ') + label + ('' if passed or not detail else '\n       ' + detail))
	if not passed:
		failures.append(label)


def sha1(data):
	return hashlib.sha1(data).hexdigest() if data else ''


def make_covers(folder):
	covers = {}
	for name, size in COVER_SIZES.items():
		mode, color, image_format = ('RGBA', (40, 120, 200, 128), 'PNG') if name == 'png' else ('RGB', (200, 80, 40), 'JPEG')
		path = folder / (name + ('.png' if image_format == 'PNG' else '.jpg'))
		Image.new(mode, size, color).save(path, image_format)
		covers[name] = path
	return covers


def tag_tool(tool, *arguments):
	result = subprocess.run([str(tool), *map(str, arguments)], capture_output=True, text=True)
	return json.loads(result.stdout) if result.stdout.strip() else {'error': result.stderr.strip() or 'no output'}


def taglib_write(tool, path, fields, artwork, work):
	request = work / 'request.json'
	request.write_text(json.dumps({'fields': fields, 'artwork': None if artwork is None else str(artwork)}))
	return tag_tool(tool, 'write', path, request).get('error', '')


def app_document(path):
	return metadata.read_document(types.SimpleNamespace(path=path, cd_source=''))


def app_write(path, fields, artwork):
	"""The editor's save: write_metadata on one freshly read document."""
	saved, errors = metadata.write_metadata([app_document(path)], fields, {}, artwork)
	return '; '.join(errors)


def app_library(path):
	track, art, album_artist = library._read_track(path, True)
	values = {'title': track.title, 'artist': track.artist, 'album': track.album, 'release_date': track.release_date,
			'album_artist': album_artist, 'number': track.number, 'disc': track.disc}
	return values, track.seconds, sha1(art)


def app_pictures(path):
	"""Every embedded picture as (type, sha1), read with mutagen, to see what a write kept."""
	audio = mutagen.File(path)
	tags = audio.tags or {}
	found = [(picture.type, sha1(picture.data)) for picture in getattr(audio, 'pictures', [])]
	if hasattr(tags, 'getall'):
		found += [(frame.type, sha1(frame.data)) for frame in tags.getall('APIC')]
	found += [('covr', sha1(bytes(cover))) for cover in tags.get('covr', [])] if not hasattr(tags, 'getall') else []
	for value in tags.get('WM/Picture', []) if isinstance(tags, asf.ASFTags) else []:
		data = value.value
		found.append((data[0], sha1(data[-int.from_bytes(data[1:5], 'little'):])))
	if not isinstance(tags, (asf.ASFTags, id3.ID3Tags)) and not hasattr(audio, 'pictures'):
		for encoded in tags.get('metadata_block_picture', []):
			picture = Picture(base64.b64decode(encoded))
			found.append((picture.type, sha1(picture.data)))
	return sorted(found, key=str)


def add_back_cover(path, data):
	"""Adds a non-front cover with mutagen, the way another tagger would have left one."""
	audio = mutagen.File(path)
	if audio.tags is None:
		audio.add_tags()
	family = metadata.tag_family(audio.tags)
	if family == 'id3':
		audio.tags.add(id3.APIC(encoding=3, mime='image/jpeg', type=BACK_COVER_TYPE, desc='Back', data=data))
	elif family == 'mp4':
		# covr has no picture types; replace_artwork keeps every cover after the first.
		audio.tags['covr'] = list(audio.tags.get('covr', [])) + [MP4Cover(data, imageformat=MP4Cover.FORMAT_JPEG)]
	elif family == 'asf':
		value = mutagen.asf.ASFByteArrayAttribute(
			bytes([BACK_COVER_TYPE]) + len(data).to_bytes(4, 'little') + 'image/jpeg\0Back\0'.encode('utf-16-le') + data)
		audio.tags['WM/Picture'] = list(audio.tags.get('WM/Picture', [])) + [value]
	else:
		picture = Picture()
		picture.type, picture.mime, picture.desc, picture.data = BACK_COVER_TYPE, 'image/jpeg', 'Back', data
		with Image.open(io.BytesIO(data)) as image:
			picture.width, picture.height = image.size
		picture.depth = 24
		if hasattr(audio, 'add_picture'):
			audio.add_picture(picture)
		else:
			audio.tags['metadata_block_picture'] = list(audio.tags.get('metadata_block_picture', [])) + [base64.b64encode(picture.write()).decode()]
	audio.save()


def decodes(path):
	result = subprocess.run(['ffmpeg', '-hide_banner', '-v', 'error', '-i', str(path), '-f', 'null', '-'], capture_output=True, text=True)
	return result.returncode == 0 and not result.stderr.strip(), result.stderr.strip()[:300]


def differences(expected, actual, keys):
	return [f'{key}: expected {expected.get(key)!r}, got {actual.get(key)!r}' for key in keys if expected.get(key) != actual.get(key)]


def native_keys(path):
	document = app_document(path)
	family = document.family
	return {key.lower() if family == 'vorbis' else key: value for key, value in document.tags.items()}


def run_format(tool, source, covers, work):
	name = source.name
	stem = source.stem
	original_seconds = app_library(source)[1]
	print(f'\n== {name}')

	if source.suffix == '.aac':
		copy = work / f'{stem}-refused{source.suffix}'
		shutil.copy(source, copy)
		document = app_document(copy)
		error = taglib_write(tool, copy, VALUES, covers['jpeg'], work)
		check(f'{name}: app and TagLib both treat it as read-only', not document.writable and bool(error),
			f'app writable={document.writable} ({document.reason}); TagLib: {error or "wrote it"}')
		taglib = tag_tool(tool, 'read', copy)
		app_values, app_seconds, _ = app_library(copy)
		check(f'{name}: library read matches', not differences(app_values, taglib['library'], LIBRARY_KEYS),
			'; '.join(differences(app_values, taglib['library'], LIBRARY_KEYS)))
		print(f'     length: mutagen {app_seconds:.3f} s, TagLib {taglib["library"]["seconds"]:.3f} s')
		return

	# 1. The app writes, TagLib reads.
	by_app = work / f'{stem}-app{source.suffix}'
	shutil.copy(source, by_app)
	error = app_write(by_app, VALUES, str(covers['jpeg']))
	check(f'{name}: app write', not error, error)
	expected_fields = app_document(by_app).fields
	expected_library, _, expected_art = app_library(by_app)
	check(f'{name}: app reads back its cover', expected_art == sha1(covers['jpeg'].read_bytes()))
	taglib = tag_tool(tool, 'read', by_app)
	check(f'{name}: TagLib reads the app\'s fields', taglib['fields'] == expected_fields,
		'; '.join(differences(expected_fields, taglib['fields'], VALUES)))
	check(f'{name}: TagLib reads the app\'s cover', taglib['artwork_sha1'] == expected_art)
	# Where the app's library scan disagrees with its own editor (and TagLib agrees with the editor), the app
	# is the one that is off: noted, not counted against TagLib.
	app_library_misses = [key for key in LIBRARY_KEYS if key in EDITOR_FIELD and expected_library[key] != taglib['library'][key]
						and taglib['library'][key] == expected_fields[EDITOR_FIELD[key]].split('\n')[0]]
	for key in app_library_misses:
		print(f'     NOTE the app\'s library scan reads {key} as {expected_library[key]!r}, its own editor as {taglib["library"][key]!r}')
	library_keys = [key for key in LIBRARY_KEYS if key not in app_library_misses]
	check(f'{name}: TagLib library read matches the app\'s', not differences(expected_library, taglib['library'], library_keys),
		'; '.join(differences(expected_library, taglib['library'], library_keys)))

	# 2. TagLib writes, the app reads.
	by_taglib = work / f'{stem}-taglib{source.suffix}'
	shutil.copy(source, by_taglib)
	error = taglib_write(tool, by_taglib, VALUES, covers['jpeg'], work)
	check(f'{name}: TagLib write', not error, error)
	fields = app_document(by_taglib).fields
	check(f'{name}: app reads TagLib\'s fields as its own', fields == expected_fields,
		'; '.join(differences(expected_fields, fields, VALUES)))
	library_values, seconds, art = app_library(by_taglib)
	check(f'{name}: app library read of TagLib\'s file', not differences(expected_library, library_values, library_keys),
		'; '.join(differences(expected_library, library_values, library_keys)))
	check(f'{name}: app reads TagLib\'s cover', art == expected_art)
	check(f'{name}: length unchanged after TagLib write', abs(seconds - original_seconds) <= SECONDS_TOLERANCE, f'{original_seconds} -> {seconds}')
	ok, message = decodes(by_taglib)
	check(f'{name}: audio still decodes after TagLib write', ok, message)
	taglib_self = tag_tool(tool, 'read', by_taglib)
	check(f'{name}: TagLib reads its own write', taglib_self['fields'] == expected_fields,
		'; '.join(differences(expected_fields, taglib_self['fields'], VALUES)))
	if source.suffix == '.mp3':
		check(f'{name}: no ID3v1 tag added', not taglib_self['has_id3v1'])
	if source.suffix == '.wav':
		check(f'{name}: RIFF INFO chunk kept', taglib_self['has_riff_info'] == tag_tool(tool, 'read', source)['has_riff_info'])
	original_keys = set(native_keys(source))
	kept = original_keys <= set(native_keys(by_taglib))
	check(f'{name}: TagLib keeps the tags it was not asked to change', kept, f'lost: {sorted(original_keys - set(native_keys(by_taglib)))}')
	app_native, taglib_native = native_keys(by_app), native_keys(by_taglib)
	different = sorted(key for key in set(app_native) | set(taglib_native) if app_native.get(key) != taglib_native.get(key))
	print(f'     stored differently than the app stores it (informational): {different or "nothing"}')
	for key in different:
		print(f'       {key}:\n         app    {str(app_native.get(key))[:160]}\n         TagLib {str(taglib_native.get(key))[:160]}')

	# 2b. A file the old app wrote, edited by TagLib in one field only: every other field must survive the save.
	partial = work / f'{stem}-partial{source.suffix}'
	shutil.copy(source, partial)
	app_write(partial, VALUES, str(covers['jpeg']))
	error = taglib_write(tool, partial, {'title': 'Only the title changed'}, None, work)
	fields = app_document(partial).fields
	expected_partial = dict(expected_fields, title='Only the title changed')
	check(f'{name}: TagLib edits one field of an app-written file, the rest survives', not error and fields == expected_partial,
		error or '; '.join(differences(expected_partial, fields, VALUES)))

	# 3. Clearing everything, both ways.
	error = taglib_write(tool, by_app, CLEARED, '', work)
	document = app_document(by_app)
	check(f'{name}: TagLib clears, app sees nothing', not error and all(value == '' for value in document.fields.values()) and not document.artwork,
		error or str({key: value for key, value in document.fields.items() if value}) + f' artwork bytes {len(document.artwork)}')
	error = app_write(by_taglib, CLEARED, '')
	taglib = tag_tool(tool, 'read', by_taglib)
	check(f'{name}: app clears, TagLib sees nothing', not error and all(value == '' for value in taglib['fields'].values()) and not taglib['artwork_sha1'],
		error or str({key: value for key, value in taglib['fields'].items() if value}))

	# 4. A PNG front cover over a file that also has a back cover: the back cover must survive, both ways.
	for writer in ('app', 'TagLib'):
		path = work / f'{stem}-png-{writer}{source.suffix}'
		shutil.copy(source, path)
		app_write(path, {}, str(covers['jpeg']))
		add_back_cover(path, covers['back'].read_bytes())
		error = app_write(path, {}, str(covers['png'])) if writer == 'app' else taglib_write(tool, path, {}, covers['png'], work)
		pictures = app_pictures(path)
		hashes = [value for _, value in pictures]
		png_sha1 = sha1(covers['png'].read_bytes())
		taglib_shows = tag_tool(tool, 'read', path)['artwork_sha1']
		check(f'{name}: {writer} sets a PNG cover, TagLib shows it, back cover kept, old front gone',
			not error and taglib_shows == png_sha1 and sha1(covers['back'].read_bytes()) in hashes and sha1(covers['jpeg'].read_bytes()) not in hashes,
			error or f'TagLib shows {taglib_shows}, pictures now {pictures}')
		app_shows = app_library(path)[2]
		if app_shows != png_sha1:
			shown = 'the back cover' if app_shows == sha1(covers['back'].read_bytes()) else app_shows
			print(f'     NOTE the app itself shows {shown} instead of the new front cover ({writer} wrote it)')
		if writer == 'TagLib':
			reference = app_pictures(work / f'{stem}-png-app{source.suffix}')
			check(f'{name}: TagLib leaves the same pictures as the app', pictures == reference, f'app {reference}, TagLib {pictures}')


OTHER_PICTURE_TYPE = 0
ID3_LATIN1 = 0
ID3_V23 = 3


def tag_foreign(path, covers):
	"""Tags the way other taggers leave files, which the app's own writes never produce."""
	audio = mutagen.File(path)
	if audio.tags is None:
		audio.add_tags()
	tags = audio.tags
	jpeg = covers['jpeg'].read_bytes()
	family = metadata.tag_family(tags)
	if family == 'id3':
		# ID3v2.3, Latin-1 text holding a Windows-1252 apostrophe (0x92), year and day-month in TYER/TDAT,
		# a described iTunNORM comment before the plain one, and a cover stored as picture type "Other".
		tags.add(id3.TIT2(encoding=ID3_LATIN1, text='Don\x92t Stop'))
		tags.add(id3.TPE1(encoding=ID3_LATIN1, text='Caf\xe9 Band'))
		tags.add(id3.TYER(encoding=ID3_LATIN1, text='1987'))
		tags.add(id3.TDAT(encoding=ID3_LATIN1, text='0403'))
		tags.add(id3.TRCK(encoding=ID3_LATIN1, text='7'))
		tags.add(id3.COMM(encoding=ID3_LATIN1, lang='eng', desc='iTunNORM', text=' 00000001 00000002'))
		tags.add(id3.COMM(encoding=ID3_LATIN1, lang='eng', desc='', text='Plain comment'))
		tags.add(id3.APIC(encoding=ID3_LATIN1, mime='image/jpeg', type=OTHER_PICTURE_TYPE, desc='', data=jpeg))
		audio.save(v2_version=ID3_V23)
		return
	if family == 'mp4':
		tags['\xa9nam'] = ['MP4 title']
		tags['\xa9day'] = ['2010-05-06T07:00:00Z']
		tags['trkn'] = [(4, 0)]
		tags['disk'] = [(1, 1)]
		tags['covr'] = [MP4Cover(covers['png'].read_bytes(), imageformat=MP4Cover.FORMAT_PNG)]
	elif family == 'asf':
		tags['WM/TrackNumber'] = [asf.ASFDWordAttribute(9)]
		tags['WM/Year'] = ['1999']
		tags['WM/AlbumTitle'] = ['WMA album']
	else:
		tags['TITLE'] = ['Upper-case keys']
		tags['ARTIST'] = ['First artist', 'Second artist']
		tags['TRACKNUMBER'] = ['5']
		tags['TRACKTOTAL'] = ['10']
		tags['DISCNUMBER'] = ['2/3']
		tags['YEAR'] = ['2001']
		if 'date' in tags:
			del tags['date']
		if hasattr(audio, 'add_picture'):
			picture = Picture()
			picture.type, picture.mime, picture.data = OTHER_PICTURE_TYPE, 'image/jpeg', jpeg
			audio.add_picture(picture)
		else:
			# The old COVERART comment: base64 image data without picture type.
			tags['COVERART'] = [base64.b64encode(jpeg).decode()]
			tags['COVERARTMIME'] = ['image/jpeg']
	audio.save()


def run_foreign(tool, source, covers, work):
	if source.suffix == '.aac':
		return
	path = work / f'{source.stem}-foreign{source.suffix}'
	shutil.copy(source, path)
	tag_foreign(path, covers)
	expected_fields = app_document(path).fields
	expected_library, _, expected_art = app_library(path)
	taglib = tag_tool(tool, 'read', path)
	label = f'{source.name}: other taggers\' tags'
	check(f'{label}: editor fields match', taglib['fields'] == expected_fields,
		'; '.join(differences(expected_fields, taglib['fields'], VALUES)))
	check(f'{label}: library values match', not differences(expected_library, taglib['library'], LIBRARY_KEYS),
		'; '.join(differences(expected_library, taglib['library'], LIBRARY_KEYS)))
	check(f'{label}: same cover', taglib['artwork_sha1'] == expected_art, f'app {expected_art or "none"}, TagLib {taglib["artwork_sha1"] or "none"}')


def main():
	tool, tracks, work = (Path(argument) for argument in sys.argv[1:4])
	work.mkdir(parents=True, exist_ok=True)
	covers = make_covers(work)
	for source in sorted(tracks.glob('format-*')):
		run_format(tool, source, covers, work)
	print('\n== Tags written the way other taggers write them')
	for source in sorted(tracks.glob('format-*')):
		run_foreign(tool, source, covers, work)
	print(f'\n{len(failures)} failed' + (':\n  ' + '\n  '.join(failures) if failures else ''))
	return 1 if failures else 0


if __name__ == '__main__':
	sys.exit(main())
