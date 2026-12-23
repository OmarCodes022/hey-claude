#!/bin/bash
# Builds "build/Claude Voice.app". Needs only Apple's command line tools.
set -euo pipefail
cd "$(dirname "$0")"
bundle="../build/Claude Voice.app/Contents"
mkdir -p "$bundle/MacOS"
swiftc -O -swift-version 5 -parse-as-library -target arm64-apple-macos26.0 ./*.swift -o "$bundle/MacOS/ClaudeVoice"
cp Info.plist "$bundle/Info.plist"
codesign --force --sign - --identifier local.claude-voice "../build/Claude Voice.app"
