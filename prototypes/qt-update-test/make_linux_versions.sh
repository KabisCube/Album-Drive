#!/usr/bin/env bash
# Builds update_test twice (versions 1 and 2) and lays them out as a Linux release would be: the program, with
# copies of the Qt libraries it links in lib/ (found through its RPATH $ORIGIN/lib), so an update has to replace
# libraries the running program has loaded. Then packs version 2 as zip archives with one top folder, as the app's
# release archives have:
#   v2-python-unix.zip   Python's zipfile on Linux (made by Unix, file modes stored)
#   v2-infozip.zip       Info-ZIP's zip, if installed (made by Unix)
#   v2-python-dos.zip    Python's zipfile marked as made on MS-DOS/Windows (no Unix modes), as a zip made on Windows
# Then run, for each archive, from a fresh copy of version 1:
#   cp -r <work>/v1 <work>/installed && QT_QPA_PLATFORM=offscreen <work>/installed/update_test apply <archive>
#   (wait a moment) cat <work>/installed/update-log.txt
# Usage: make_linux_versions.sh <minizip-ng install prefix> <work folder>
set -eu
minizip_prefix="${1:?usage: make_linux_versions.sh <minizip-ng install prefix> <work folder>}"
work_folder="${2:?usage: make_linux_versions.sh <minizip-ng install prefix> <work folder>}"
source_folder="$(cd "$(dirname "$0")" && pwd)"
top_folder_name="update-test-v2"
mkdir -p "$work_folder"
work_folder="$(cd "$work_folder" && pwd)"

for version in 1 2; do
	build="$work_folder/build-v$version"
	cmake -S "$source_folder" -B "$build" -G Ninja -DCMAKE_BUILD_TYPE=Release -DTEST_VERSION="$version" \
		-DCMAKE_PREFIX_PATH="$minizip_prefix" > "$work_folder/configure-v$version.txt"
	cmake --build "$build" > "$work_folder/build-v$version.txt"
	deployed="$work_folder/v$version"
	rm -rf "$deployed"
	mkdir -p "$deployed/lib"
	cp "$build/update_test" "$deployed/"
	# Every Qt library the program loads, copied under its soname.
	ldd "$build/update_test" | awk '/libQt6/ {print $1, $3}' | while read -r soname resolved; do
		cp -L "$resolved" "$deployed/lib/$soname"
	done
	# The copied Qt Core looks for plugins relative to itself; point it at the system's (the platform plugins).
	printf '[Paths]\nPlugins = %s\n' "$(qmake6 -query QT_INSTALL_PLUGINS)" > "$deployed/qt.conf"
done

python3 -I - "$work_folder" "$top_folder_name" <<'PYTHON'
import sys
import zipfile
from pathlib import Path

work, top = Path(sys.argv[1]), sys.argv[2]
source = work / 'v2'
MSDOS_HOST = 0   # "version made by" host 0: MS-DOS and Windows FAT, no Unix modes

def pack(archive, host=None):
	with zipfile.ZipFile(archive, 'w', zipfile.ZIP_DEFLATED) as package:
		for path in sorted(source.rglob('*')):
			if not path.is_file():
				continue
			info = zipfile.ZipInfo.from_file(path, f'{top}/{path.relative_to(source).as_posix()}')
			if host is not None:
				info.create_system = host
				info.external_attr = 0
			info.compress_type = zipfile.ZIP_DEFLATED
			with open(path, 'rb') as data:
				package.writestr(info, data.read())

pack(work / 'v2-python-unix.zip')
pack(work / 'v2-python-dos.zip', MSDOS_HOST)
PYTHON

if command -v zip > /dev/null; then
	rm -rf "$work_folder/zip-staging" "$work_folder/v2-infozip.zip"
	mkdir -p "$work_folder/zip-staging"
	cp -a "$work_folder/v2" "$work_folder/zip-staging/$top_folder_name"
	(cd "$work_folder/zip-staging" && zip -q -r "$work_folder/v2-infozip.zip" "$top_folder_name")
	rm -rf "$work_folder/zip-staging"
fi
ls -l "$work_folder"/*.zip
