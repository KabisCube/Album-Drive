#!/usr/bin/env bash
# Builds the Windows test and runs its automatic checks: once at the screen's own scale, once at 1.5x (Qt's scale
# factor) so the logical/physical pixel conversions are covered, then the report on Qt's own ExpandedClientAreaHint.
# Needs MSVC, CMake, Ninja and Qt on PATH (CMAKE_PREFIX_PATH set to Qt). Run from Git Bash:
#   run_test.sh <output folder>
# The test window comes to the front for a few seconds per run.
set -u
test_folder="$(cd "$(dirname "$0")" && pwd)"
output_folder="${1:?usage: run_test.sh <output folder>}"
build_folder="$test_folder/build"
mkdir -p "$output_folder"

cmake -S "$test_folder" -B "$build_folder" -G Ninja -DCMAKE_BUILD_TYPE=Release >/dev/null || { echo "FAIL  cmake configure"; exit 1; }
cmake --build "$build_folder" >/dev/null || { echo "FAIL  build"; exit 1; }

failed=0
echo "=== screen scale"
"$build_folder/windows_test" "$output_folder/native" check || failed=1
echo
echo "=== Qt scale factor 1.5"
QT_SCALE_FACTOR=1.5 "$build_folder/windows_test" "$output_folder/native-scaled" check || failed=1
echo
echo "=== Qt's own ExpandedClientAreaHint (report only)"
"$build_folder/windows_test" "$output_folder/qt-hints" check frame=qt
exit $failed
