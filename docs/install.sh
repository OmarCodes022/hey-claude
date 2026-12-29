#!/bin/bash
# Installs Hey Claude, or updates it:
#
#   curl -fsSL https://omarcodes022.github.io/hey-claude/install.sh | bash
#
# It downloads the finished app from GitHub, checks who signed it, puts it into Applications, and opens it. It needs no password,
# and changes nothing else. To build the app from the code instead: https://github.com/OmarCodes022/hey-claude
set -euo pipefail

repository="OmarCodes022/hey-claude" file="new.dmg"
# The same app under two names, so that GitHub counts installing apart from updating. Older releases only have the second one.
names="Hey-Claude-install.dmg Hey-Claude.dmg"
apps="${HEY_CLAUDE_APPS:-/Applications}"  # for tests, like HEY_CLAUDE_DMG below
app="$apps/Hey Claude.app"
# Only an app with this signature is installed. It is the one that all versions of Hey Claude have.
signed='identifier "local.claude-voice" and certificate leaf = H"7399637680ed496209a6444b666c14b824d62273"'

# Colors, a spinner and a bar only where somebody looks. Everywhere else plain lines.
orange="" green="" dim="" off="" line="" moves=""
if [ -t 1 ] && [ "${TERM:-dumb}" != dumb ]; then
    moves=yes orange=$'\e[38;5;209m' green=$'\e[38;5;114m' dim=$'\e[2m' off=$'\e[0m' line=$'\r\e[K'
fi
done_with() { printf '%s  %s✓%s %s\n' "$line" "$green" "$off" "$1"; }
die() { printf '%s\n  %s\n' "$line" "$1" >&2; [ -z "${2:-}" ] || printf '  %s\n' "$2" >&2; exit 1; }

# during "Text" <size> command...: runs it, and shows meanwhile that something happens. With "download" it shows how much of the file is there.
during() {
    local text="$1" what="$2" turn=0 size=0 have part bar; shift 2
    [ -n "$moves" ] || { printf '  %s\n' "$text"; "$@"; return; }
    "$@" </dev/null & job=$!
    printf '\e[?25l'
    while kill -0 "$job" 2>/dev/null; do
        bar=""
        [ "$what" != download ] || size="$(answer | cut -d" " -f2)"
        if [ "$size" -gt 0 ]; then
            have="$(stat -f %z "$work/$file" 2>/dev/null || echo 0)" part=0
            while [ "$part" -lt 28 ]; do
                [ $((part * size)) -lt $((have * 28)) ] && bar="$bar${orange}━" || bar="$bar$off${dim}━"
                part=$((part + 1))
            done
            bar="  $bar$off  $((have * 100 / size))%  $dim$((have / 1000000)) of $((size / 1000000)) MB$off"
        fi
        printf '%s  %s%s%s %s%s' "$line" "$orange" "$(spin "$turn")" "$off" "$text" "$bar"
        turn=$((turn + 1)); sleep 0.1
    done
    printf '%s\e[?25h' "$line"
    wait "$job"
}
spin() { case $(($1 % 8)) in 0) echo ⣾;; 1) echo ⣽;; 2) echo ⣻;; 3) echo ⢿;; 4) echo ⡿;; 5) echo ⣟;; 6) echo ⣯;; 7) echo ⣷;; esac; }

tidy() {
    [ -z "${job:-}" ] || { pkill -P "$job"; kill "$job"; } 2>/dev/null || true
    [ -z "$moves" ] || printf '\e[?25h'
    hdiutil detach -quiet "$work/disk" 2>/dev/null || true
    rm -rf "$work" "$apps/.Hey Claude new.app"
}

download() {
    if [ -n "${HEY_CLAUDE_DMG:-}" ]; then cp "$HEY_CLAUDE_DMG" "$work/$file"; return; fi
    during "Downloading" download get
}
# Each file is asked for only once: its size comes with it, because a question for the size alone might count as a download too.
get() {
    local name size
    for name in $names; do
        curl -fsL --connect-timeout 15 --speed-limit 1000 --speed-time 30 -D "$work/answer" -o "$work/$file" "https://github.com/$repository/releases/latest/download/$name" && return
        case "$(answer)" in 4*|5*) ;; *) return 1 ;; esac  # only when it is not there. One that broke off has been counted
    done
    # As long as the repository is private, only its members get the file, through GitHub's own program. It asks the terminal for its colors otherwise.
    command -v gh >/dev/null || return 1
    for name in $names; do
        size="$(gh release view -R "$repository" --json assets --jq ".assets[] | select(.name == \"$name\") | .size" 2>/dev/null </dev/null)" || return 1
        [ -n "$size" ] || continue
        printf 'HTTP/2 200\ncontent-length: %s\n' "$size" > "$work/answer"
        gh release download -R "$repository" -p "$name" -O "$work/$file" >/dev/null 2>&1 </dev/null
        return
    done
    return 1
}
# What GitHub has answered last, and how large the file is, like "200 20901939". Before that, and while it sends us on, "0 0".
answer() {
    tr -d '\r' 2>/dev/null < "$work/answer" | awk '/^HTTP/ { code = $2; size = 0 } tolower($1) == "content-length:" { size = $2 } END { print code + 0, (code == 200 ? size + 0 : 0) }'
}

# Copies the app out of the download, and looks at its signature.
take() {
    cp -R "$work/disk/Hey Claude.app" "$1"
    codesign --verify --deep --strict -R="$signed" "$1" 2>/dev/null
}

quit_old() {
    pkill -f "^$app/Contents/MacOS/ClaudeVoice" 2>/dev/null || return 0
    for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do pgrep -qf "^$app/Contents/MacOS/ClaudeVoice" || return 0; sleep 0.5; done
    die "Hey Claude does not close." "Quit it from its menu, and try again."
}

main() {
    printf '\n  %sHey Claude%s\n\n' "$orange" "$off"
    [ "$(uname)" = Darwin ] || die "It only works on a Mac."
    [ "$(sysctl -n hw.optional.arm64 2>/dev/null)" = 1 ] || die "It needs a Mac with an Apple chip, M1 or newer."
    local version; version="$(sw_vers -productVersion)"
    [ "${version%%.*}" -ge 26 ] || die "It needs macOS 26 or newer. This is $version." "Update in System Settings > General > Software Update."
    [ -w "$apps" ] || die "You may not change $apps." "Ask somebody who manages this Mac to run this."

    work="$(mktemp -d)"
    trap tidy EXIT
    download || die "The download did not work." "Check the internet, and try again."
    mkdir "$work/disk"
    hdiutil attach -quiet -nobrowse -readonly -mountpoint "$work/disk" "$work/$file" || die "The download is damaged." "Try again."
    done_with "Downloaded"

    local new="$apps/.Hey Claude new.app"
    rm -rf "$new"
    during "Checking the signature" "" take "$new" || die "This is not the real Hey Claude, or it is damaged. Nothing was installed."

    done_with "It is the real one"

    quit_old
    # The version before goes to the Trash. Settings and voice are kept elsewhere, and stay.
    [ ! -e "$app" ] || /usr/bin/trash "$app" || die "The old version could not go to the Trash." "Move $app there yourself, and try again."
    mv "$new" "$app"
    done_with "Installed, version $(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")"
    [ -n "${HEY_CLAUDE_APPS:-}" ] || open "$app"
    printf '\n  It opens now, and shows you the rest.\n\n'
}

main  # at the very end, so that half a download does nothing
