#!/bin/bash
# Installs Hey Claude, updates it, or removes it again.
#
#   ./install.sh            check this Mac, build, install, and open the app
#   ./install.sh --check    only check, and change nothing
#   ./install.sh --remove   take everything away again
set -uo pipefail
cd "$(dirname "$0")"

apps="${CLAUDE_VOICE_APPS:-/Applications}"
data="${CLAUDE_VOICE_DATA:-$HOME/Library/Application Support/Claude Voice}"
work="$HOME/Hey Claude"; [ -d "$HOME/Claude Voice" ] && work="$HOME/Claude Voice"
work="${CLAUDE_VOICE_FOLDER:-$work}"
keychain="${CLAUDE_VOICE_KEYCHAIN:-}"
app="$apps/Hey Claude.app"
certificate="Claude Voice Local Signing"
# The app was called Claude Voice until 26 December 2026. Its settings, its certificate, its id and its program keep that name, or macOS
# would ask for everything again, and your voice and settings would be gone.
old="$apps/Claude Voice.app"
lsregister=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister

bold=$'\e[1m' dim=$'\e[2m' green=$'\e[32m' red=$'\e[31m' off=$'\e[0m'
[ -t 1 ] || bold="" dim="" green="" red="" off=""
title() { printf '\n%s%s%s\n' "$bold" "$1" "$off"; }
ok() { printf '  %s✓%s %s\n' "$green" "$off" "$1"; }
info() { printf '    %s%s%s\n' "$dim" "$1" "$off"; }
missing=0
bad() { printf '  %s✗ %s%s\n' "$red" "$1" "$off"; printf '    %s\n' "$2"; missing=$((missing + 1)); }
die() { printf '\n%s%s%s\n' "$red" "$1" "$off" >&2; exit 1; }
# ask "Question" y: yes is what Enter means. Without somebody to ask, the answer is no.
ask() {
    local hint="y/N" answer=""
    [ "${2:-n}" = y ] && hint="Y/n"
    [ -t 0 ] || return 1
    read -r -p "  $1 [$hint] " answer
    case "${answer:-${2:-n}}" in [yY]*) return 0 ;; *) return 1 ;; esac
}

is_running() { pgrep -qf "$1/Contents/MacOS/ClaudeVoice"; }
quit_app() {
    is_running "$1" || return 0
    pkill -f "$1/Contents/MacOS/ClaudeVoice"
    for _ in 1 2 3 4 5 6 7 8 9 10; do is_running "$1" || return 0; sleep 0.5; done
    die "$(basename "$1" .app) does not close. Quit it from its menu, and try again."
}
# One that was started from somewhere else, such as a folder with the code. Only one can run.
quit_others() {
    pgrep -qf "(Hey Claude|Claude Voice).app/Contents/MacOS/ClaudeVoice" || return 0
    ask "Another copy of the app is running. Close it?" y && pkill -f "(Hey Claude|Claude Voice).app/Contents/MacOS/ClaudeVoice" && sleep 2
}

# What this Mac needs

check() {
    title "Checking this Mac"
    local version
    version="$(sw_vers -productVersion)"
    if [ "${version%%.*}" -ge 26 ]; then ok "macOS $version"; else bad "macOS $version" "It needs macOS 26 or newer. Update in System Settings > General > Software Update."; fi
    if [ "$(sysctl -n hw.optional.arm64 2>/dev/null)" = 1 ]; then ok "Apple chip"; else bad "No Apple chip" "It only works on a Mac with an M1 or newer."; fi
    if xcode-select -p >/dev/null 2>&1 && swiftc --version >/dev/null 2>&1; then
        version="$(xcrun --show-sdk-version 2>/dev/null)"
        if [ "${version%%.*}" -ge 26 ] 2>/dev/null; then ok "Apple's command line tools"; else bad "Apple's command line tools are too old" "Update them in System Settings > General > Software Update."; fi
    else bad "Apple's command line tools are missing" "Run: xcode-select --install"; fi
    check_claude
}

# In the user's own shell, because that is where the app looks for it too.
# Its answer goes through a file: what a shell starts in the background would keep a pipe open.
in_shell() {
    local answer
    answer="$(mktemp)"
    "${SHELL:-/bin/zsh}" -lic "$1" >"$answer" 2>/dev/null </dev/null
    cat "$answer"
    rm -f "$answer"
}

check_claude() {
    local path status plan
    path="$(in_shell 'unalias claude 2>/dev/null; command -v claude' | grep '^/' | tail -1)"
    if [ -z "$path" ]; then bad "Claude Code is not installed" "Get it at https://code.claude.com and open it once."; return; fi
    ok "Claude Code $(in_shell 'claude --version' | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | tail -1)"
    status="$(in_shell 'claude auth status')"
    if ! printf '%s' "$status" | grep -q '"loggedIn": true'; then bad "Claude Code is not signed in" "Run: claude auth login"; return; fi
    if ! printf '%s' "$status" | grep -q '"authMethod": "claude.ai"'; then
        bad "Claude Code uses an API key" "The voice call needs a Claude plan. Run: claude auth login, and take ANTHROPIC_API_KEY out of your shell if it is there."; return
    fi
    plan="$(printf '%s' "$status" | sed -n 's/.*"subscriptionType": "\([^"]*\)".*/\1/p')"
    ok "Signed in${plan:+, with the $plan plan}"
    path="$(/usr/bin/readlink -f "$path")"  # a small one only starts the real one
    if [ "$(stat -f %z "$path")" -lt 1000000 ] || LC_ALL=C /usr/bin/grep -qa "Started a call with Claude" "$path"; then ok "This version of Claude Code knows the voice call"
    else bad "This version of Claude Code has no voice call" "Run: claude update, or with Homebrew: brew upgrade claude-code. If it stays like this, the app cannot work here yet."; fi
}

# Installing

has_certificate() { security find-identity -p codesigning ${keychain:+"$keychain"} | grep -q "\"$certificate\""; }

# macOS remembers what you allowed an app by its certificate. Without one it asks again after every update.
make_certificate() {
    has_certificate && { ok "Certificate for this app"; return; }
    info "macOS remembers permissions by the certificate of an app. One is made now, only for this Mac."; info "Your Mac may ask for your password in the name of codesign. That is this step. Choose Always Allow."
    local folder secret
    folder="$(mktemp -d)" secret="$(uuidgen)"
    cat > "$folder/request" <<END
[req]
distinguished_name = name
x509_extensions = use
prompt = no
[name]
CN = $certificate
[use]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
END
    /usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -config "$folder/request" -keyout "$folder/key" -out "$folder/certificate" 2>/dev/null &&
        /usr/bin/openssl pkcs12 -export -inkey "$folder/key" -in "$folder/certificate" -name "$certificate" -out "$folder/both.p12" -passout "pass:$secret" 2>/dev/null &&
        security import "$folder/both.p12" -P "$secret" -T /usr/bin/codesign ${keychain:+-k "$keychain"} >/dev/null 2>&1
    rm -rf "$folder"
    if has_certificate; then ok "Certificate for this app"; else info "That did not work. The app runs anyway, but macOS asks again after each update."; fi
}

install_app() {
    title "Installing"
    make_certificate
    # After "git pull", the tool for apps has to be the version that belongs to this one too.
    [ ! -e .git ] || git submodule --quiet update --init || die "Mitten, the tool for apps, could not be loaded. Check the internet, and try again."
    info "Building takes about half a minute. If macOS asks whether codesign may use a key, choose Always Allow."
    local built
    built="$(mktemp -d)"
    CLAUDE_VOICE_KEYCHAIN="$keychain" voice/build.sh "$built" >"$built/log" 2>&1 || { tail -20 "$built/log" >&2; die "It could not be built. The reason is above."; }
    # The one with the old name knows whether it starts at login. It is asked while it runs.
    local login=""
    [ -e "$old" ] && is_running "$old" && login="$("$old/Contents/MacOS/ClaudeVoice" --settings start_at_login 2>/dev/null)"
    quit_app "$old"
    quit_app "$app"
    mkdir -p "$apps" && rm -rf "$app" && ditto "$built/Hey Claude.app" "$app" || die "It could not be copied to $apps."
    rm -rf "$built"
    if [ -e "$old" ]; then
        info "The app is called Hey Claude now. Your settings, your voice and its permissions stay."
        "$lsregister" -u "$old" 2>/dev/null
        to_trash "$old"
        case "$login" in *"= on"*) "$app/Contents/MacOS/ClaudeVoice" --start-at-login ;; esac
    fi
    ok "Installed in $apps"
    mkdir -p "$data" "$work"
    # Its own folder, because Claude Code does not remember that you trust your home folder.
    [ -e "$data/settings.json" ] || printf '{\n  "folder": "%s"\n}\n' "$(printf '%s' "$work" | sed 's/[\\"]/\\&/g')" > "$data/settings.json"
    local where; where="$(sed -n 's/.*"folder" *: *"\([^"]*\)".*/\1/p' "$data/settings.json" | sed 's#\\/#/#g')"
    ok "Claude works in ${where:-your home folder}"
}

first_start() {
    title "The setup opens now"
    [ -e "$data/claude.bin" ] || info "It checks everything, learns to hear its name from your voice, and lets you try it."
    printf '  %s\n' "It asks for these, if they are not allowed yet:"
    printf '  %s\n' "1. Three switches in System Settings: your apps, your files, and seeing the screen." \
        "2. Microphone: to hear its name, and you." \
        "3. Sound of other apps: so that a video cannot call it, and to show what Claude says." \
        "4. Claude Code may ask if you trust the folder it works in. Its window opens by itself."
    info "Only you can answer them."
    if [ "${CLAUDE_VOICE_OPEN:-yes}" = yes ]; then
        [ -t 0 ] && read -r -p "  Press Enter to open Hey Claude. " _
        quit_others
        open "$app"
    fi
    title "Ready"
    if [ -e "$data/claude.bin" ]; then printf '  %s\n' 'Say "Claude", wait for the sound, and talk.'
    else printf '  %s\n' "Follow the setup window. After it, say \"Claude\", wait for the sound, and talk."; fi
    info "To update: git pull && ./install.sh      To remove it: ./install.sh --remove"
}

# Removing. Everything goes to the Trash, so nothing is lost by mistake.

to_trash() {
    [ -e "$1" ] || return 0
    mv "$1" "${CLAUDE_VOICE_TRASH:-$HOME/.Trash}/$(basename "$1") $(date '+%Y-%m-%d %H.%M.%S')" && ok "Moved to the Trash: $1" || die "It could not be moved to the Trash: $1"
}

remove() {
    title "Removing Hey Claude"
    [ -e "$old" ] && [ ! -e "$app" ] && app="$old"
    [ -e "$app" ] || info "The app is not in $apps."
    quit_app "$app"
    [ -x "$app/Contents/MacOS/ClaudeVoice" ] && "$app/Contents/MacOS/ClaudeVoice" --give-back  # the hooks of other tools as they were, and no start at login
    to_trash "$app"
    if [ -e "$data" ] && ask "Also its settings, its log, and the sound of your voice?"; then to_trash "$data"; else info "Kept: $data"; fi
    if has_certificate && ask "Also its certificate?"; then security delete-identity -c "$certificate" ${keychain:+"$keychain"} >/dev/null 2>&1 && ok "Certificate removed"; fi
    info "Kept: $work, with what Claude made for you there."
    info "macOS still lists the app under Privacy & Security until you remove it there."
}

case "${1:-}" in
    "") check; [ "$missing" -eq 0 ] || die "Fix what is marked above, and run this again. Nothing was changed."; install_app; first_start ;;
    --check) check; [ "$missing" -eq 0 ] || exit 1 ;;
    --remove) remove ;;
    *) sed -n '2,6s/^# \{0,1\}//p' "$0"; exit 2 ;;
esac
