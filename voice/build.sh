#!/bin/bash
# Builds "build/Claude Voice.app". Needs only Apple's command line tools.
set -euo pipefail
cd "$(dirname "$0")"
bundle="${1:-../build/new}/Claude Voice.app"
mkdir -p "$bundle/Contents/MacOS"
swiftc -O -swift-version 5 -parse-as-library -target arm64-apple-macos26.0 ./*.swift -o "$bundle/Contents/MacOS/ClaudeVoice"
cp Info.plist "$bundle/Contents/Info.plist"
# With a certificate of its own, macOS knows a new build as the same app, and keeps what you allowed it. Without one it asks again.
name="Claude Voice Local Signing"
keychain="${CLAUDE_VOICE_KEYCHAIN:-}"
security find-identity -p codesigning ${keychain:+"$keychain"} | grep -q "$name" || name="-"
codesign --force --sign "$name" ${keychain:+--keychain "$keychain"} --identifier local.claude-voice "$bundle"
