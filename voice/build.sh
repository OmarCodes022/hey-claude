#!/bin/bash
# Builds "build/new/Hey Claude.app". Needs only Apple's command line tools.
set -euo pipefail
cd "$(dirname "$0")"
bundle="${1:-../build/new}/Hey Claude.app"
mkdir -p "$bundle/Contents/MacOS"
swiftc -O -swift-version 5 -parse-as-library -target arm64-apple-macos26.0 ./*.swift window/*.swift -o "$bundle/Contents/MacOS/ClaudeVoice"
swiftc -O -wmo -swift-version 5 -target arm64-apple-macos26.0 hands/core/*.swift hands/mac/*.swift -o "$bundle/Contents/MacOS/hands"  # the tool for apps
cp Info.plist "$bundle/Contents/Info.plist"
mkdir -p "$bundle/Contents/Resources"
cp AppIcon.icns "$bundle/Contents/Resources/"
cp learning/*.bin learning/*.lzma learning/*.m4a learning/sounds.txt learning/README.md "$bundle/Contents/Resources/"  # to learn a voice, and who made the sounds
# With a certificate of its own, macOS knows a new build as the same app, and keeps what you allowed it. Without one it asks again.
name="Claude Voice Local Signing"
keychain="${CLAUDE_VOICE_KEYCHAIN:-}"
security find-identity -p codesigning ${keychain:+"$keychain"} | grep -q "$name" || name="-"
codesign --force --sign "$name" ${keychain:+--keychain "$keychain"} --identifier local.claude-voice.hands "$bundle/Contents/MacOS/hands"
codesign --force --sign "$name" ${keychain:+--keychain "$keychain"} --identifier local.claude-voice "$bundle"
