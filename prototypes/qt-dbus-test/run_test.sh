#!/usr/bin/env bash
# Builds mpris_test, starts it, and checks it from outside with busctl and dbus-monitor (separate D-Bus clients).
# Prints PASS or FAIL for each check and exits non-zero if any check fails.
# Usage: run_test.sh [qt_prefix]
#   qt_prefix  optional Qt install folder (e.g. an official Qt download); without it the system Qt is used.
set -u

test_folder="$(cd "$(dirname "$0")" && pwd)"
qt_prefix="${1:-}"
if [ -n "$qt_prefix" ]; then
	build_folder="$test_folder/build-custom-qt"
	qt_prefix_argument=(-DCMAKE_PREFIX_PATH="$qt_prefix")
else
	build_folder="$test_folder/build"
	qt_prefix_argument=()
fi
app_log="$build_folder/app.log"
signal_log="$build_folder/signals.log"
service="org.mpris.MediaPlayer2.albumdrive_qt_dbus_test"
object_path="/org/mpris/MediaPlayer2"
root_interface="org.mpris.MediaPlayer2"
player_interface="org.mpris.MediaPlayer2.Player"
startup_wait_steps=50      # times 0.1 s = up to 5 s for the app to claim its name
exit_wait_steps=30         # times 0.1 s = up to 3 s for the app to quit
signal_listen_seconds=3
poll_seconds=0.1
failures=0

check() {
	local description="$1" expected="$2" actual="$3"
	if [[ "$actual" == *"$expected"* ]]; then
		echo "PASS  $description"
	else
		echo "FAIL  $description"
		echo "      expected to contain: $expected"
		echo "      got: $actual"
		failures=$((failures + 1))
	fi
}

for tool in cmake busctl dbus-monitor; do
	command -v "$tool" >/dev/null || { echo "FAIL  required tool missing: $tool"; exit 1; }
done

cmake -S "$test_folder" -B "$build_folder" -G Ninja -DCMAKE_BUILD_TYPE=Release "${qt_prefix_argument[@]}" >/dev/null || { echo "FAIL  cmake configure"; exit 1; }
cmake --build "$build_folder" >/dev/null || { echo "FAIL  build"; exit 1; }
echo "PASS  built against Qt6::DBus"
echo "      Qt6DBus package used: $(grep '^Qt6DBus_DIR' "$build_folder/CMakeCache.txt" | cut -d= -f2)"
echo "      libQt6DBus loaded:    $(ldd "$build_folder/mpris_test" | grep libQt6DBus | awk '{print $3}')"

"$build_folder/mpris_test" >"$app_log" 2>&1 &
app_pid=$!

for _ in $(seq "$startup_wait_steps"); do
	busctl --user list --no-legend 2>/dev/null | grep -q "^$service " && break
	sleep "$poll_seconds"
done
check "service name is visible on the session bus" "$service" "$(busctl --user list --no-legend 2>/dev/null | grep "^$service ")"

check "root Identity property readable" '"Album Drive D-Bus test"' \
	"$(busctl --user get-property "$service" "$object_path" "$root_interface" Identity 2>&1)"
check "PlaybackStatus starts as Paused" '"Paused"' \
	"$(busctl --user get-property "$service" "$object_path" "$player_interface" PlaybackStatus 2>&1)"
check "Metadata readable with title" 'Test track' \
	"$(busctl --user get-property "$service" "$object_path" "$player_interface" Metadata 2>&1)"
check "mpris:length sent as 64-bit integer (x)" '"mpris:length" x' \
	"$(busctl --user get-property "$service" "$object_path" "$player_interface" Metadata 2>&1)"

timeout "$signal_listen_seconds" dbus-monitor --session \
	"type='signal',path='$object_path',interface='org.freedesktop.DBus.Properties',member='PropertiesChanged'" \
	>"$signal_log" 2>&1 &
monitor_pid=$!
sleep "$poll_seconds"
busctl --user call "$service" "$object_path" "$player_interface" PlayPause >/dev/null 2>&1
check "PlayPause call changes PlaybackStatus to Playing" '"Playing"' \
	"$(busctl --user get-property "$service" "$object_path" "$player_interface" PlaybackStatus 2>&1)"
wait "$monitor_pid" 2>/dev/null
check "PropertiesChanged signal seen by another client" 'string "Playing"' "$(cat "$signal_log")"

busctl --user call "$service" "$object_path" "$root_interface" Quit >/dev/null 2>&1
for _ in $(seq "$exit_wait_steps"); do
	kill -0 "$app_pid" 2>/dev/null || break
	sleep "$poll_seconds"
done
if kill -0 "$app_pid" 2>/dev/null; then
	echo "FAIL  app did not quit after Quit call"
	kill "$app_pid"
	failures=$((failures + 1))
else
	wait "$app_pid"
	exit_code=$?
	if [ "$exit_code" -eq 0 ]; then
		echo "PASS  app exited cleanly after Quit call"
	else
		echo "FAIL  app exited with code $exit_code after Quit call"
		failures=$((failures + 1))
	fi
fi
if busctl --user list --no-legend 2>/dev/null | grep -q "^$service "; then
	echo "FAIL  service name still on the bus after quit"
	failures=$((failures + 1))
else
	echo "PASS  service name released after quit"
fi

echo
echo "App log:"
sed 's/^/  /' "$app_log"
echo
if [ "$failures" -eq 0 ]; then
	echo "RESULT: all checks passed"
else
	echo "RESULT: $failures check(s) failed"
fi
exit "$failures"
