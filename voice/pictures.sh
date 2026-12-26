#!/bin/bash
# Draws the icon of the app and the pictures in docs/images, from the real views. Shows no window. Run it when the look has changed.
set -euo pipefail
cd "$(dirname "$0")"
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
mkdir "$work/code" "$work/home" "$work/AppIcon.iconset"
cp ./*.swift window/*.swift "$work/code"
rm "$work/code/Main.swift"
sed -i '' 's/^ *orderFrontRegardless()//' "$work/code/Popup.swift"  # the pop-up is only drawn
swiftc -swift-version 5 -target arm64-apple-macos26.0 "$work"/code/*.swift pictures/main.swift -o "$work/draw"
CFFIXED_USER_HOME="$work/home" "$work/draw" "$work/AppIcon.iconset" ../docs/images  # a home of its own, so that it finds no settings
iconutil -c icns -o AppIcon.icns "$work/AppIcon.iconset"
