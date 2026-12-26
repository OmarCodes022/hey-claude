#!/bin/bash
# Builds "build/Hey Claude.dmg", to install like any other app: open it, and drag the app to the applications.
set -euo pipefail
cd "$(dirname "$0")"
stage="$(mktemp -d)"; trap 'rm -rf "$stage"' EXIT
./build.sh "$stage"
ln -s /Applications "$stage/Applications"
cp AppIcon.icns "$stage/.VolumeIcon.icns"
image="$(mktemp -d)"; trap 'rm -rf "$stage" "$image"' EXIT
hdiutil create -quiet -volname "Hey Claude" -srcfolder "$stage" -format UDRW "$image/open.dmg"
# The disk shows the armchair too. That can only be said on the disk itself.
mkdir "$image/disk" && hdiutil attach -quiet -nobrowse -mountpoint "$image/disk" "$image/open.dmg"
xcrun SetFile -a C "$image/disk"
hdiutil detach -quiet "$image/disk"
rm -f "../build/Hey Claude.dmg"
hdiutil convert -quiet "$image/open.dmg" -format UDZO -o "../build/Hey Claude.dmg"
