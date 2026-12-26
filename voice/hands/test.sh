#!/bin/bash
# Tests the logic of the tool for apps with a pretended Mac. It controls nothing. The app builds the real one itself (../build.sh).
set -euo pipefail
cd "$(dirname "$0")"
out="$(mktemp -d)"
trap 'rm -rf "$out"' EXIT
swiftc -swift-version 5 -target arm64-apple-macos26.0 core/*.swift tests/*.swift -o "$out/tests"
"$out/tests"
