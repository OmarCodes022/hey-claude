#!/bin/bash
# Builds "build/Claude Voice Hands.app". Only run it when these files change: macOS then asks for the
# Accessibility switch again.
set -euo pipefail
cd "$(dirname "$0")"
bundle="../build/Claude Voice Hands.app/Contents"
mkdir -p "$bundle/MacOS"
swiftc -O -swift-version 5 -parse-as-library -target arm64-apple-macos26.0 ./*.swift ../app/Link.swift \
    -o "$bundle/MacOS/ClaudeVoiceHands"
cp Info.plist "$bundle/Info.plist"
codesign --force --sign - --identifier local.claude-voice.hands "../build/Claude Voice Hands.app"
