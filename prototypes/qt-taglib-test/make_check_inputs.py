"""Makes the inputs for "tag_tool check", the batch run identically on the desktop and on the phone.

The folder gets, for every format-* file: the untouched file, a copy written by the app's own write_metadata
(app-<name>) and a copy tagged the way other taggers do (foreign-<name>), plus the covers and request.json
(compare.py's editor values and the JPEG cover). About three times the size of the format files (~25 MB).
Run with a Python that has the app's requirements (mutagen, Pillow):
  python make_check_inputs.py <folder of format-* files> <output folder>
"""
import json
import shutil
import sys
from pathlib import Path

import compare


def main():
	tracks, output = Path(sys.argv[1]), Path(sys.argv[2])
	output.mkdir(parents=True, exist_ok=True)
	covers = compare.make_covers(output)
	(output / 'request.json').write_text(json.dumps({'fields': compare.VALUES, 'artwork': covers['jpeg'].name}, ensure_ascii=False))
	for source in sorted(tracks.glob('format-*')):
		shutil.copy(source, output / source.name)
		if source.suffix == '.aac':
			continue  # no writable tags in the app
		app_written = output / ('app-' + source.name)
		shutil.copy(source, app_written)
		error = compare.app_write(app_written, compare.VALUES, str(covers['jpeg']))
		if error:
			sys.exit(f'app write failed for {source.name}: {error}')
		foreign = output / ('foreign-' + source.name)
		shutil.copy(source, foreign)
		compare.tag_foreign(foreign, covers)
	print(f'{len(list(output.iterdir()))} files in {output}')


if __name__ == '__main__':
	main()
