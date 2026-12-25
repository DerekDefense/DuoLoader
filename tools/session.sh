#!/bin/bash
# The session in BRIEF.md, through the visible app on a GitHub Mac, with real builds and pretend devices.
set -uo pipefail
source "$(dirname "$0")/mac.sh"; source "$root/tools/pretend/mac.sh"
cd "$root"
build DuoLoader.xcodeproj DuoLoader 'generic/platform=macOS' || exit 1
codesign -dv build/DuoLoader/Build/Products/Release/DuoLoader.app 2>&1 | grep -E 'Identifier|Signature'
hand_ready; desk >/dev/null 2>&1
pretend_ready; apps_ready || exit 1
problems=0
expect() { if eval "$2"; then say "OK    $1"; else say "WRONG $1"; problems=$((problems + 1)); fi; }     # what, a test
sees() { if hand wait DuoLoader "$1" "${2:-30}" >/dev/null 2>&1; then say "OK    it says: $1"; else say "WRONG it doesn't say: $1"; hand tree DuoLoader | head -90; screen "wrong-$((++problems))"; fi; }
on() { pretend show | awk -v d="$1:" '/^i/{on=($1==d)} on' | grep -q "$2"; }
places() { osascript -e 'tell application "System Events" to tell process "DuoLoader" to set position of window 1 to {330, 110}' >/dev/null 2>&1; }

say "=== 1. Start fresh"
release 1.0 "First build of Trail Notes.\n\n- Write notes on a walk\n- Works without a connection\n"
duoloader; sleep 6; places; window DuoLoader 01-first
printf 'https://github.com/pat-example/trail-notes' | pbcopy; hand key cmd+v; sleep 1; window DuoLoader 02-pasted; hand key return
sees "Trail Notes" 40; sleep 2; window DuoLoader 03-ready
hand press DuoLoader "Install on iPhone and iPad"; sleep 3; window DuoLoader 04-installing
sees "Allow it once on Pat’s iPhone Duo" 120; window DuoLoader 05-installed; pretend show
expect "both devices have 1.0" 'on iPhone "Trail Notes 1.0" && on iPad "Trail Notes 1.0"'
hand press DuoLoader Done; sleep 1; hand press DuoLoader Done; sees "Up to date"; window DuoLoader 06-fine
hand tree DuoLoader | head -80

say "=== 1b. A local IPA"
mkdir -p ~/Builds; ipa radio "Pocket Radio" 2.3 ~/Builds/PocketRadio-2.3.ipa; before=$(shasum ~/Builds/PocketRadio-2.3.ipa)
hand press DuoLoader "Add App"; sleep 2; window DuoLoader 07-add
hand press DuoLoader "Choose File or Folder…"; sleep 2; hand key cmd+shift+g; sleep 2; screen 08-goto; hand type "$HOME/Builds/PocketRadio-2.3.ipa"; sleep 2; hand key return; sleep 2; hand key return; sleep 3
sees "Pocket Radio"; window DuoLoader 09-local
hand press DuoLoader "Install on iPhone and iPad"; sleep 25; window DuoLoader 10-both-apps
expect "both devices have Pocket Radio" 'on iPhone "Pocket Radio 2.3" && on iPad "Pocket Radio 2.3"'
expect "the original IPA is untouched" '[[ $before == $(shasum ~/Builds/PocketRadio-2.3.ipa) ]]'
pretend show; echo "$problems problems"; cat "$PRETEND/log" | tail -40
ls ~/Library/Application\ Support/DuoLoader; say done
