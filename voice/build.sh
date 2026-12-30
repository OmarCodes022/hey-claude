#!/bin/bash
# Builds "build/new/Hey Claude.app". Needs only Apple's command line tools.
set -euo pipefail
cd "$(dirname "$0")"
bundle="${1:-../build/new}/Hey Claude.app"
mkdir -p "$bundle/Contents/MacOS"
swiftc -O -swift-version 5 -parse-as-library -target arm64-apple-macos26.0 app/*/*.swift -o "$bundle/Contents/MacOS/ClaudeVoice"
# The tool for apps is Mitten, a project of its own. Git fetches the version that belongs to this one.
[ -f mitten/core/Act.swift ] || git submodule --quiet update --init mitten || { echo "Mitten is missing. Get the project with git clone, not as an archive." >&2; exit 1; }
swiftc -O -wmo -swift-version 5 -target arm64-apple-macos26.0 mitten/core/*.swift mitten/mac/*.swift -o "$bundle/Contents/MacOS/hands"
cp Info.plist "$bundle/Contents/Info.plist"
mkdir -p "$bundle/Contents/Resources"
cp AppIcon.icns "$bundle/Contents/Resources/"
cp -R fr.lproj "$bundle/Contents/Resources/"  # the reasons that macOS shows in its own questions
cp ../LICENSE learning/LICENSE-APACHE-2.0.txt "$bundle/Contents/Resources/"
cp learning/*.bin learning/*.lzma learning/*.m4a learning/sounds.txt learning/README.md "$bundle/Contents/Resources/"  # to learn a voice, and who made the sounds
# With a certificate of its own, macOS knows a new build as the same app, and keeps what you allowed it. Without one it asks again.
name="Claude Voice Local Signing"
keychain="${CLAUDE_VOICE_KEYCHAIN:-}"
security find-identity -p codesigning ${keychain:+"$keychain"} | grep -q "$name" || name="-"
codesign --force --sign "$name" ${keychain:+--keychain "$keychain"} --identifier local.claude-voice.hands "$bundle/Contents/MacOS/hands"
codesign --force --sign "$name" ${keychain:+--keychain "$keychain"} --identifier local.claude-voice "$bundle"
