#!/usr/bin/env bash
# Draws three CD cases with Album Drive's own QPainter code, draws them again with Qt Quick (C++ geometry,
# Qt Quick Shapes on the GPU), and measures the difference. Run from anywhere:
#   run_test.sh <output folder> <python with PySide6 and Pillow>
# The Qt Quick picture is rendered twice: with the shell through a texture like the app, and drawn directly.
set -u

test_folder="$(cd "$(dirname "$0")" && pwd)"
output_folder="${1:?usage: run_test.sh <output folder> <python with PySide6 and Pillow>}"
python="${2:?usage: run_test.sh <output folder> <python with PySide6 and Pillow>}"
build_folder="$test_folder/build"
mkdir -p "$output_folder"

"$python" "$test_folder/reference/make_reference.py" "$output_folder" || { echo "FAIL  reference picture"; exit 1; }
cmake -S "$test_folder" -B "$build_folder" -G Ninja -DCMAKE_BUILD_TYPE=Release >/dev/null || { echo "FAIL  cmake configure"; exit 1; }
cmake --build "$build_folder" >/dev/null || { echo "FAIL  build"; exit 1; }

# Wayland compositors apply their own fractional scale; XWayland with scaling off gives a 1:1 frame
# that lines up with the reference picture pixel for pixel. Windows needs only the scaling off.
if [ "$(uname -s)" = Linux ]; then
	export QT_QPA_PLATFORM=xcb
fi
QT_ENABLE_HIGHDPI_SCALING=0 "$build_folder/case_test" "$output_folder" "$output_folder" \
	|| { echo "FAIL  Qt Quick render"; exit 1; }
"$test_folder/compare_modes.sh" "$output_folder" "$python"
