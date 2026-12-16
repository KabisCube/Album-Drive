#!/bin/sh
# Builds the Qt rewrite of Album Drive (app/) and opens it on the test albums.
# Any arguments are passed on to the app, for example:
#   ./open-album-drive.sh --frame system
#   ./open-album-drive.sh --music ~/Music
# (a later --music overrides the test albums).
set -e

repo_app="$(cd "$(dirname "$0")" && pwd)/app"
test_music="$HOME/.cache/album-drive-qt-android/reference-app/home/Music"

cmake --build "$repo_app/build"
cd "$repo_app"
exec ./build/album-drive --music "$test_music" "$@"
