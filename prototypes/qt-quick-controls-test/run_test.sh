#!/usr/bin/env bash
# Draws raised controls with Album Drive's own widgets, draws them again with Qt Quick (C++ geometry,
# Qt Quick Shapes on the GPU), and measures the difference. Two scenes: text controls, then icon buttons
# (the icon scene is drawn twice: icons through a texture like the app's QIcon, then directly). Run from anywhere:
#   run_test.sh <output folder> <python with PySide6, Pillow and mutagen>
set -u

test_folder="$(cd "$(dirname "$0")" && pwd)"
usage="usage: run_test.sh <output folder> <python with PySide6, Pillow and mutagen>"
output_folder="${1:?$usage}"
python="${2:?$usage}"
build_folder="$test_folder/build"
mkdir -p "$output_folder/compare"

cmake -S "$test_folder" -B "$build_folder" -G Ninja -DCMAKE_BUILD_TYPE=Release >/dev/null || { echo "FAIL  cmake configure"; exit 1; }
cmake --build "$build_folder" >/dev/null || { echo "FAIL  build"; exit 1; }

# run_scene <folder> [--icons]
run_scene() {
	local folder="$1"
	shift
	mkdir -p "$folder"
	"$python" "$test_folder/reference/make_reference.py" "$folder" "$@" >/dev/null || { echo "FAIL  reference picture"; return 1; }
	# Wayland compositors apply their own fractional scale; XWayland with scaling off gives a 1:1 frame.
	# Windows needs only the scaling off.
	if [ "$(uname -s)" = Linux ]; then
		export QT_QPA_PLATFORM=xcb
	fi
	QT_ENABLE_HIGHDPI_SCALING=0 "$build_folder/controls_test" "$folder" "$folder" \
		|| { echo "FAIL  Qt Quick render"; return 1; }
	for frame in "$folder"/quick-*.png; do
		local mode
		mode="$(basename "$frame" .png)"
		mode="${mode#quick-}"
		mkdir -p "$folder/$mode"
		echo
		echo "=== $mode"
		"$python" -I "$test_folder/compare.py" "$folder/reference.png" "$frame" "$folder/$mode"
	done
}
run_scene "$output_folder/controls"
run_scene "$output_folder/icons" --icons
echo
echo "Pictures: $output_folder/*/*/side_by_side.png, diff.png and zoom.png"
