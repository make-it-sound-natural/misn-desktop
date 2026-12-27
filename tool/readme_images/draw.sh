#!/bin/bash
# Draws the pictures of the README: draw.sh OUTPUT_FOLDER, or `make readme-images`.
#
# Everything is drawn off-screen, so no window opens and no permission is needed.
# The pages, the bubble, and the window buttons are the real ones. The shadows
# are drawn here, and the text window under the bubble is only an example, not a
# real app. Texts are in texts.json, window sizes in pages_test.dart.
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
output="$(mkdir -p "$1" && cd "$1" && pwd)"
cd "$here/../.."
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

# FLUTTER can be two words, such as `fvm flutter`.
PAGES_FOLDER="$work" PAGES_TEXTS="$here/texts.json" \
  ${FLUTTER:-flutter} test --no-pub "$here/pages_test.dart" &
pages=$!

runner=macos/Runner
swiftc -swift-version 5 -target arm64-apple-macosx12.0 \
  -module-cache-path "$work/modules" -o "$work/main" "$here/main.swift" \
  $runner/{AppFont,BubbleLabelView,BubblePalette,BubbleView,FrameClock}.swift \
  $runner/{MarkMotion,MarkView,PillMotion,PointerTracking,StyleKeyButton}.swift \
  $runner/{StyleKeysView,StyleMotion,StyleTone,TextLine,WindowTitleBar}.swift

wait "$pages"
"$work/main" assets/fonts "$here/texts.json" "$work" "$output"
