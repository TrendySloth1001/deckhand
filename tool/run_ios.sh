#!/bin/sh
# Builds and opens Deckhand on one iPhone simulator: tool/run_ios.sh <device id>
# Builds for that device only, because building for every processor type fails with some Xcode versions.
set -e
cd "$(dirname "$0")/.."
flutter run --debug --no-resident -d "$1" --dart-define=DECKHAND_NO_LOCK=true
