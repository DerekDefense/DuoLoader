#!/bin/bash
# Can an agent use a Mac app on a GitHub Mac as a person would, and compare it with the ones Apple makes?
set -uo pipefail
source "$(dirname "$0")/../tools/mac.sh"
sw_vers; xcodebuild -version; system_profiler SPDisplaysDataType | grep -E 'Resolution|Looks|Type'
cd "$root"; hand_ready; screen desk-before; desk; screen desk-after

echo "--- what Apple's tools offer"
xcrun devicectl list devices --json-output "$out/devices.json"; head -c 600 "$out/devices.json"
for words in "" "list" "device" "device install" "device install app" "device info" "device process launch" "manage"; do echo "== devicectl help $words"; xcrun devicectl help $words 2>&1 | head -60 | cut -c1-200; done
xcodebuild -help 2>&1 | grep -iE -A2 'provision|authenticationKey|exportArchive' | head -50

echo "--- the trial app"
build trial/Trial.xcodeproj Trial 'generic/platform=macOS' ONLY_ACTIVE_ARCH=YES || exit 1
open build/Trial/Build/Products/Release/Trial.app; sleep 5
screen whole; window Trial trial-start; hand tree Trial | head -60
hand press Trial Update; hand press Trial Update; hand press Trial "A word"; hand type "Hello, Liquid Glass"
echo hi >"$out/chosen.txt"; hand press Trial "Choose File"; sleep 2; screen trial-choosing
hand key cmd+shift+g; sleep 1; hand type "$out/chosen.txt"; sleep 1; hand key return; sleep 1; hand key return; sleep 2
window Trial trial-used; hand tree Trial | grep -iE 'updated|chose|hello'
echo "--- dropping a file on it"
mkdir -p "$out/drop"; echo hi >"$out/drop/dropped.txt"; open "$out/drop"; sleep 3
osascript -e 'tell application "Finder" to set bounds of front window to {20, 60, 420, 360}' -e 'tell application "Finder" to set current view of front window to icon view'; sleep 1
from=$(hand find Finder dropped.txt); to=$(hand find Trial "A word" || true); echo "from $from to $to"
hand drag $from ${to:-600 500}; sleep 1; screen trial-dropped; hand tree Trial | grep -iE 'dropped'
echo "--- its menu bar item"
osascript -e 'tell application "Finder" to close windows'
hand press Trial Trial || true; sleep 1; screen trial-menu; hand press Trial "Update from Menu"; sleep 1; hand tree Trial | grep -i updated
osascript -e 'tell application "System Events" to tell appearance preferences to set dark mode to true'; sleep 2; window Trial trial-dark
osascript -e 'tell application "System Events" to tell appearance preferences to set dark mode to false' -e 'tell application "Trial" to quit'

echo "--- Apple's own apps"
for name in "System Settings" Passwords Reminders Shortcuts Podcasts "App Store" "Find My" Finder Tips; do
	open -a "$name" || continue; sleep 8
	[[ $name == Finder ]] && { open /Applications; sleep 2; }
	picture=apple-$(tr -d ' ' <<<"$name"); window "$name" "$picture" || screen "$picture"
	[[ $name == Finder ]] || osascript -e "tell application \"$name\" to quit" >/dev/null 2>&1 &
	sleep 1
done
say done
