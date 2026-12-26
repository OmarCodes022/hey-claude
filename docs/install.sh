#!/bin/bash
# Installs Hey Claude, or updates it:
#
#   curl -fsSL https://omarcodes022.github.io/hey-claude/install.sh | bash
#
# It downloads the finished app from GitHub, checks who signed it, puts it into Applications, and opens it. It needs no password,
# and changes nothing else. To build the app from the code instead: https://github.com/OmarCodes022/hey-claude
set -euo pipefail

repository="OmarCodes022/hey-claude" file="Hey-Claude.dmg"
apps="${HEY_CLAUDE_APPS:-/Applications}"  # for tests, like HEY_CLAUDE_DMG below
app="$apps/Hey Claude.app"
# Only an app with this signature is installed. It is the one that all versions of Hey Claude have.
signed='identifier "local.claude-voice" and certificate leaf = H"7399637680ed496209a6444b666c14b824d62273"'

say() { printf '  %s\n' "$1"; }
die() { printf '\n  %s\n' "$1" >&2; [ -z "${2:-}" ] || printf '  %s\n' "$2" >&2; exit 1; }

tidy() {
    hdiutil detach -quiet "$work/disk" 2>/dev/null || true
    rm -rf "$work" "$apps/.Hey Claude new.app"
}

download() {
    [ -z "${HEY_CLAUDE_DMG:-}" ] || { cp "$HEY_CLAUDE_DMG" "$work/$file"; return; }
    local from="https://github.com/$repository/releases/latest/download/$file"
    if curl -fsIL -o /dev/null "$from"; then curl -fL --progress-bar -o "$work/$file" "$from"; return; fi
    # As long as the repository is private, only its members get the file, through GitHub's own program.
    command -v gh >/dev/null && gh release download -R "$repository" -p "$file" -D "$work" 2>/dev/null
}

quit_old() {
    pkill -f "^$app/Contents/MacOS/ClaudeVoice" 2>/dev/null || return 0
    for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do pgrep -qf "^$app/Contents/MacOS/ClaudeVoice" || return 0; sleep 0.5; done
    die "Hey Claude does not close." "Quit it from its menu, and try again."
}

main() {
    printf '\nHey Claude\n\n'
    [ "$(uname)" = Darwin ] || die "It only works on a Mac."
    [ "$(sysctl -n hw.optional.arm64 2>/dev/null)" = 1 ] || die "It needs a Mac with an Apple chip, M1 or newer."
    local version; version="$(sw_vers -productVersion)"
    [ "${version%%.*}" -ge 26 ] || die "It needs macOS 26 or newer. This is $version." "Update in System Settings > General > Software Update."
    [ -w "$apps" ] || die "You may not change $apps." "Ask somebody who manages this Mac to run this."

    work="$(mktemp -d)"
    trap tidy EXIT
    say "Downloading, about 20 MB"
    download || die "The download did not work." "Check the internet, and try again."
    mkdir "$work/disk"
    hdiutil attach -quiet -nobrowse -readonly -mountpoint "$work/disk" "$work/$file" || die "The download is damaged." "Try again."

    say "Checking the signature"
    local new="$apps/.Hey Claude new.app"
    rm -rf "$new"
    cp -R "$work/disk/Hey Claude.app" "$new"
    codesign --verify --deep --strict -R="$signed" "$new" 2>/dev/null || die "This is not the real Hey Claude, or it is damaged. Nothing was installed."

    quit_old
    # The version before goes to the Trash. Settings and voice are kept elsewhere, and stay.
    [ ! -e "$app" ] || /usr/bin/trash "$app" || die "The old version could not go to the Trash." "Move $app there yourself, and try again."
    mv "$new" "$app"
    say "Installed: version $(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")"
    [ -n "${HEY_CLAUDE_APPS:-}" ] || open "$app"
    printf '\n  It opens now, and shows you the rest.\n\n'
}

main  # at the very end, so that half a download does nothing
