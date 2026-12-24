#!/bin/bash
# Compiles everything but the entry point together with the tests, and runs them.
set -euo pipefail
cd "$(dirname "$0")/.."
out="$(mktemp -d)"
trap 'rm -rf "$out"' EXIT
swiftc -swift-version 5 -target arm64-apple-macos26.0 $(ls ./*.swift window/*.swift | grep -v Main.swift) tests/main.swift -o "$out/tests"
"$out/tests"
