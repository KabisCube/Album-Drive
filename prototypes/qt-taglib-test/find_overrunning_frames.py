"""Finds MP3 files whose ID3v2 tag has a frame that runs past the tag's declared size.

TagLib stops reading at the declared size and drops such a frame; mutagen (the current app) still reads it.
The Windows library had one such ID3v2.2 file (its TRK frame ended 2 bytes past the tag), which this finds again.
Read-only: every file is opened with "rb", and only the tag (header, declared size, plus a little more) is read,
so it is safe to run over a real library.
Run with any Python 3:
  python find_overrunning_frames.py <folder> [<folder> ...]
Prints one line per problem frame: the path, the tag version, the frame, and how many bytes it runs over.
"""
import sys
from pathlib import Path

HEADER_BYTES = 10
EXTRA_BYTES_READ = 4096  # read this much past the declared size, enough to see an overrunning frame end
UNSYNCHRONISATION_FLAG = 0x80
EXTENDED_HEADER_FLAG = 0x40  # ID3v2.3 and 2.4 only
FRAME_LAYOUT = {  # version: (frame id length, size length, flags length)
	2: (3, 3, 0),
	3: (4, 4, 2),
	4: (4, 4, 2),
}
BITS_PER_BYTE = 8
SYNCSAFE_BITS = 7


def syncsafe(data):
	value = 0
	for byte in data:
		value = (value << SYNCSAFE_BITS) | (byte & 0x7F)
	return value


def plain(data):
	value = 0
	for byte in data:
		value = (value << BITS_PER_BYTE) | byte
	return value


def overrunning_frames(path):
	"""(version, frame id, frame end, declared size, note) for each frame past the declared size."""
	with open(path, 'rb') as music_file:
		header = music_file.read(HEADER_BYTES)
		if len(header) < HEADER_BYTES or header[:3] != b'ID3' or header[3] not in FRAME_LAYOUT:
			return []
		version, flags = header[3], header[5]
		declared_size = syncsafe(header[6:10])
		tag = music_file.read(declared_size + EXTRA_BYTES_READ)
	note = 'unsynchronised tag, sizes may be off' if flags & UNSYNCHRONISATION_FLAG else ''
	id_length, size_length, flags_length = FRAME_LAYOUT[version]
	frame_header_bytes = id_length + size_length + flags_length
	position = 0
	if version >= 3 and flags & EXTENDED_HEADER_FLAG:
		extended_size_bytes = tag[0:4]
		position = syncsafe(extended_size_bytes) if version == 4 else plain(extended_size_bytes) + len(extended_size_bytes)
	found = []
	while position + frame_header_bytes <= declared_size:
		frame_id = tag[position:position + id_length]
		if not frame_id or frame_id[0] == 0:  # padding
			break
		size_bytes = tag[position + id_length:position + id_length + size_length]
		frame_size = syncsafe(size_bytes) if version == 4 else plain(size_bytes)
		frame_end = position + frame_header_bytes + frame_size
		if frame_end > declared_size:
			found.append((version, frame_id.decode('latin-1'), frame_end, declared_size, note))
		position = frame_end
	return found


def main(folders):
	checked = 0
	for folder in folders:
		for path in sorted(Path(folder).rglob('*')):
			if path.suffix.lower() != '.mp3' or not path.is_file():
				continue
			checked += 1
			try:
				problems = overrunning_frames(path)
			except OSError as error:
				print(f'cannot read {path}: {error}')
				continue
			for version, frame_id, frame_end, declared_size, note in problems:
				over = frame_end - declared_size
				print(f'{path}\tID3v2.{version}\t{frame_id}\t{over} bytes past the declared size {declared_size}' + (f'\t{note}' if note else ''))
	print(f'{checked} mp3 files checked', file=sys.stderr)


if __name__ == '__main__':
	if len(sys.argv) < 2:
		sys.exit(__doc__)
	main(sys.argv[1:])
