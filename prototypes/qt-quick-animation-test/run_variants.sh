#!/usr/bin/env bash
# Runs the desktop animation test once per variant and prints each scene's frame summary.
#   run_variants.sh <scene folder> <output folder> <common options> <variant> [<variant> ...]
# A variant is a quoted list of options ("" or "base" for none), e.g.
#   run_variants.sh scene out "scenes=scroll,hover rounds=3" base "scratch=image" "scratch=image async"
# Each run's full output is kept in <output folder>/<variant>.txt.
set -u
test_folder="$(cd "$(dirname "$0")" && pwd)"
usage="usage: run_variants.sh <scene folder> <output folder> <common options> <variant> [<variant> ...]"
scene_folder="${1:?$usage}"
output_folder="${2:?$usage}"
common_options="${3?$usage}"
shift 3
run_limit_seconds=300  # a run that hangs (a QML error stops the scene runner) is cut off after this
mkdir -p "$output_folder"
for variant in "$@"; do
	variant_options="$variant"
	[ "$variant" = base ] && variant_options=""
	log_file="$output_folder/$(echo "${variant:-base}" | sed 's/[ =,]/_/g').txt"
	# shellcheck disable=SC2086  # options are separate words on purpose
	timeout "$run_limit_seconds" "$test_folder/build/animation_test" "$scene_folder" "$output_folder/run" \
		$common_options $variant_options > "$log_file" 2>&1
	echo "== ${variant:-base}  (exit $?)"
	grep -E "^(grid-scroll|hover|theme-fade|case-flight|  hover steps)" "$log_file" \
		| sed -E 's/: ([0-9]+) frames in ([0-9.]+) s at [0-9.]+ Hz \| frame gap median ([0-9.]+) ms, p95 ([0-9.]+), p99 ([0-9.]+), worst ([0-9.]+) \| missed ([0-9.]+) percent.*/: \2 s, median \3, p95 \4, p99 \5, worst \6, missed \7%/'
	grep -E "TypeError|ReferenceError|Error:" "$log_file" | head -3
done
