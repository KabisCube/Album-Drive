#!/bin/sh
# Builds the Qt rewrite of Album Drive (app/) and opens it as a normal run: your own settings and saved music folder.
# Any arguments are passed on to the app, for example:
#   ./open-album-drive.sh --frame system
#   ./open-album-drive.sh --music ~/Music   (that folder for this run only)
set -e

repo_app="$(cd "$(dirname "$0")" && pwd)/app"

cmake --build "$repo_app/build"
cd "$repo_app"
exec ./build/album-drive "$@"
