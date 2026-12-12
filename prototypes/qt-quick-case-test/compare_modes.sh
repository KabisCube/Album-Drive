#!/usr/bin/env bash
# Compares each quick-<mode>.png in a folder with reference.png there, writing pictures into <folder>/<mode>/.
#   compare_modes.sh <folder> <python with Pillow>
set -u
test_folder="$(cd "$(dirname "$0")" && pwd)"
folder="${1:?usage: compare_modes.sh <folder> <python with Pillow>}"
python="${2:?usage: compare_modes.sh <folder> <python with Pillow>}"
for frame in "$folder"/quick-*.png; do
	mode="$(basename "$frame" .png)"
	mode="${mode#quick-}"
	mkdir -p "$folder/$mode"
	echo
	echo "=== $mode"
	"$python" -I "$test_folder/compare.py" "$folder/reference.png" "$frame" "$folder/$mode"
done
echo
echo "Pictures: $folder/*/side_by_side.png, diff.png and zoom.png"
