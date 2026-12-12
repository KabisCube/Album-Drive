#!/usr/bin/env bash
# Runs the installed animation test on the connected Android phone once per variant and prints each scene's
# frame summary. The phone must be awake and unlocked.
#   run_phone.sh <output folder> <common options> <variant> [<variant> ...]
# A variant is a quoted list of options ("base" for none). Options reach the app through the intent's
# testOptions extra (see main.cpp). Each run's log lines (from logcat, the app's process only) are kept in
# <output folder>/<variant>.txt, for frame_phases.py when the run used the "qsgtiming" option.
set -u
usage="usage: run_phone.sh <output folder> <common options> <variant> [<variant> ...]"
output_folder="${1:?$usage}"
common_options="${2?$usage}"
shift 2
package=org.qtproject.example.animation_test
activity=org.qtproject.qt.android.bindings.QtActivity
start_limit_seconds=20   # the process must appear within this
run_limit_seconds=600    # and exit within this, or the run is reported as hung
poll_seconds=2
mkdir -p "$output_folder"

wait_seconds() { python3 -c "import time, sys; time.sleep(float(sys.argv[1]))" "$1"; }

for variant in "$@"; do
	variant_options="$variant"
	[ "$variant" = base ] && variant_options=""
	log_file="$output_folder/$(echo "$variant" | sed 's/[ =,]/_/g').txt"
	adb shell am force-stop "$package"
	adb logcat -c
	adb shell am start -n "$package/$activity" --es testOptions "'$common_options $variant_options'" > /dev/null
	process_id=""
	for _ in $(seq 1 $((start_limit_seconds / poll_seconds))); do
		process_id="$(adb shell pidof "$package" | tr -d '\r')"
		[ -n "$process_id" ] && break
		wait_seconds "$poll_seconds"
	done
	if [ -z "$process_id" ]; then
		echo "== $variant  FAIL: the app did not start"
		continue
	fi
	finished=no
	for _ in $(seq 1 $((run_limit_seconds / poll_seconds))); do
		if [ -z "$(adb shell pidof "$package" | tr -d '\r')" ]; then
			finished=yes
			break
		fi
		wait_seconds "$poll_seconds"
	done
	adb logcat -d --pid="$process_id" > "$log_file" 2>/dev/null || adb logcat -d | grep -E "^\S+ \S+ +$process_id " > "$log_file"
	# logcat --pid only works while the process exists; fall back to filtering the whole buffer by process id.
	[ -s "$log_file" ] || adb logcat -d | grep -E "^\S+ \S+ +$process_id " > "$log_file"
	echo "== $variant  (finished: $finished)"
	grep -oE "(Options: .*|  hover steps: .*|(grid-scroll|hover|theme-fade|case-flight)[^:]*: .*)" "$log_file" \
		| sed -E 's/: ([0-9]+) frames in ([0-9.]+) s at [0-9.]+ Hz \| frame gap median ([0-9.]+) ms, p95 ([0-9.]+), p99 ([0-9.]+), worst ([0-9.]+) \| missed ([0-9.]+) percent.*/: \2 s, median \3, p95 \4, p99 \5, worst \6, missed \7%/'
	grep -E "TypeError|ReferenceError|FAIL" "$log_file" | head -3
done
