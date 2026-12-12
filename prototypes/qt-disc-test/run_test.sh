#!/usr/bin/env bash
# Compares the C++ CD code with the current app's Python code on the inserted audio CD:
# the disc list (drive, title, table-of-contents identity, tracks), then two tracks copied to WAV by both,
# byte for byte, plus a second C++ copy to see that reading repeats exactly, then playback of a copy.
# Usage: run_test.sh <output folder> [eject]
set -euo pipefail

output_folder=$1
test_folder=$(cd "$(dirname "$0")" && pwd)
app_python="$test_folder/../../.venv-windows/Scripts/python"
disc_test="$test_folder/build/disc_test"
tracks_to_copy=(1 12)
failures=0

mkdir -p "$output_folder"
cmake --build "$test_folder/build" >/dev/null

"$disc_test" list > "$output_folder/list-cpp.txt"
PYTHONUTF8=1 "$app_python" "$test_folder/app_reference.py" list > "$output_folder/list-app.txt"
if diff "$output_folder/list-app.txt" "$output_folder/list-cpp.txt"; then
	echo "PASS disc list matches the app ($(head -n 1 "$output_folder/list-cpp.txt"))"
else
	echo "FAIL disc list differs"
	failures=$((failures + 1))
fi

for track in "${tracks_to_copy[@]}"; do
	app_copy="$output_folder/track-$track-app.wav"
	rm -f "$app_copy"
	"$disc_test" read "$track" "$output_folder/track-$track-cpp.wav"
	"$disc_test" read "$track" "$output_folder/track-$track-cpp-again.wav"
	PYTHONUTF8=1 "$app_python" "$test_folder/app_reference.py" read "$track" "$app_copy"
	if cmp -s "$app_copy" "$output_folder/track-$track-cpp.wav"; then
		echo "PASS track $track WAV is identical to the app's ($(stat -c %s "$app_copy") bytes)"
	else
		echo "FAIL track $track WAV differs from the app's"
		failures=$((failures + 1))
	fi
	if cmp -s "$output_folder/track-$track-cpp.wav" "$output_folder/track-$track-cpp-again.wav"; then
		echo "PASS track $track reads the same twice"
	else
		echo "FAIL track $track reads differently the second time"
		failures=$((failures + 1))
	fi
done

if "$disc_test" play "$output_folder/track-${tracks_to_copy[0]}-cpp.wav"; then
	echo "PASS the copy plays"
else
	echo "FAIL the copy does not play"
	failures=$((failures + 1))
fi

if [ "${2:-}" = eject ]; then
	drive=$(head -n 1 "$output_folder/list-cpp.txt" | cut -d' ' -f2)
	"$disc_test" eject "$drive" || failures=$((failures + 1))
fi

echo "$failures failed"
exit $((failures > 0))
