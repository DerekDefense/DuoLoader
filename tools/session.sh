#!/bin/bash
# Goes through everything DuoLoader is for, in the visible app on a GitHub Mac, with real builds and simulated devices.
set -uo pipefail
source "$(dirname "$0")/mac.sh"; source "$root/tools/pretend/mac.sh"
cd "$root"
build DuoLoader.xcodeproj DuoLoader 'generic/platform=macOS' || exit 1
app=build/DuoLoader/Build/Products/Release/DuoLoader.app
codesign -dv "$app" 2>&1 | grep -E 'Identifier|Signature|flags'
# With an entitlement such as get-task-allow, or without the hardened runtime, other programs could take control of DuoLoader.
rights=$(codesign -d --entitlements - --xml "$app" 2>/dev/null)
[[ -z $rights ]] && codesign -dv "$app" 2>&1 | grep -qE 'flags=.*runtime' || { echo "WRONG this build has entitlements or isn't hardened: $rights"; exit 1; }
say "OK    no entitlements, and hardened"
ditto -c -k --keepParent build/DuoLoader/Build/Products/Release/DuoLoader.app "$out/DuoLoader.zip"
hand_ready; desk >/dev/null 2>&1

places() { osascript -e 'tell application "System Events" to tell process "DuoLoader" to set position of window 1 to {330, 110}' >/dev/null 2>&1; }
say "=== 0. The real GitHub, only to list what is there"
duoloader; sleep 6; places; hand type "https://github.com/utmapp/UTM"; hand key return; sleep 6; window DuoLoader 00-real-github; hand tree DuoLoader | grep -iE 'ipa|github' | head; hand press DuoLoader Back; sleep 1; hand key cmd+q; sleep 2

pretend_ready; apps_ready || exit 1
problems=0
show_trouble() { grep -h -B3 -A3 technical ~/Library/Application\ Support/DuoLoader/Library.json | head -30; }
expect() { for _ in $(seq "${3:-1}"); do eval "$2" && break; sleep 2; done; if eval "$2"; then say "OK    $1"; else say "WRONG $1"; problems=$((problems + 1)); fi; }     # what, a test, [how often to look, every two seconds]
sees() { if hand wait DuoLoader "$1" "${2:-30}" >/dev/null 2>&1; then say "OK    it says: $1"; else say "WRONG it doesn't say: $1"; show_trouble; hand tree DuoLoader | head -60; screen "wrong-$((++problems))"; fi; }
on() { pretend show | awk -v d="$1:" '/^i/{on=($1==d)} on' | grep -q "$2"; }
dark() { osascript -e "tell application \"System Events\" to tell appearance preferences to set dark mode to $1"; sleep 2; }
# The selected app is blue once the sidebar has the keyboard, which it gets when the window is opened again.
blue() { hand key cmd+w; sleep 2; hand menu DuoLoader; sleep 2; hand press DuoLoader "Open DuoLoader"; sleep 3; window DuoLoader "$1-light"; dark true; window DuoLoader "$1-dark"; dark false; }

say "=== 1. Start fresh"
release 1.0 "First build of Trail Notes.\n\n- Write notes on a walk\n- Works without a connection\n"
duoloader; sleep 6; places; window DuoLoader 01-first
printf 'https://github.com/pat-example/trail-notes' | pbcopy; hand key cmd+v; sleep 1; window DuoLoader 02-pasted; hand key return
sees "Trail Notes" 40; sleep 2; window DuoLoader 03-ready
hand press DuoLoader "Install on iPhone and iPad"; sleep 3; window DuoLoader 04-installing
sees "Allow it once on Pat’s iPhone Duo and Pat’s iPad" 120; window DuoLoader 05-installed; screen 05-screen; pretend show
expect "both devices have 1.0" 'on iPhone "Trail Notes 1.0" && on iPad "Trail Notes 1.0"'
((problems)) && { tail -20 "$PRETEND/log"; echo "stopping: the rest needs this"; exit 1; }
hand press DuoLoader Done; sees "Up to date"; window DuoLoader 06-fine
hand tree DuoLoader | head -80

say "=== 1b. A local IPA"
pretend set used=5 again=1          # the next two profiles have only two of their seven days left, for the renewal later
mkdir -p ~/Builds; ipa radio "Pocket Radio" 2.3 ~/Builds/PocketRadio-2.3.ipa; before=$(shasum ~/Builds/PocketRadio-2.3.ipa)
hand press DuoLoader "Add App"; sleep 2; window DuoLoader 07-add
hand press DuoLoader "Choose File or Folder…"; sleep 2; hand key cmd+shift+g; sleep 2; screen 08-goto; hand type "$HOME/Builds/PocketRadio-2.3.ipa"; sleep 2; hand key return; sleep 2; hand key return; sleep 3
sees "Pocket Radio"; window DuoLoader 09-local
hand press DuoLoader "Install on iPhone and iPad"; expect "both devices have Pocket Radio" 'on iPhone "Pocket Radio 2.3" && on iPad "Pocket Radio 2.3"' 40; sleep 2; window DuoLoader 10-both-apps
expect "the original IPA is untouched" '[[ $before == $(shasum ~/Builds/PocketRadio-2.3.ipa) ]]'

say "=== 2. Its own name and icon"
hand press DuoLoader "Trail Notes"; sleep 1; hand press DuoLoader "Name and Icon"; sleep 2; window DuoLoader 11-look
hand press DuoLoader "Choose Picture…"; sleep 2; hand key cmd+shift+g; sleep 1; hand type "$root/tools/testapp/picture.png"; sleep 1; hand key return; sleep 1; hand key return; sleep 2
read -r x y < <(hand find DuoLoader Icon); echo "canvas at $x $y"; hand drag "$x" "$y" $((x - 60)) $((y + 10)); sleep 1
hand press DuoLoader Name; hand key cmd+a; hand type "Hills"; sleep 1; window DuoLoader 12-look-chosen; hand press DuoLoader Save; expect "both have the name and icon, and their data" 'on iPhone "Hills 1.0.*DuoLoaderIcon" && on iPad "Hills 1.0.*DuoLoaderIcon"' 30; sleep 2; window DuoLoader 13-look-done

say "=== 3. Window closed, iPad away, one click in the menu bar"
hand key cmd+w; sleep 2; pretend set iPad.near=false
release 1.1 "- Notes can have pictures\n- Fixes a crash when a walk was very long\n"
check() { hand menu DuoLoader; sleep 2; screen panel; hand tree DuoLoader | head -40; hand press DuoLoader "Check All for Updates"; sleep 5; }
check; screen 14-menu; hand tree DuoLoader | head -60
sees "1.1 is ready"; screen 15-menu-ready
hand press DuoLoader Update; sleep 4; screen 16-menu-updating; sees "Pat’s iPad gets 1.1 when it’s back" 90; screen 17-menu-waiting
expect "only the iPhone has 1.1" 'on iPhone "Hills 1.1" && on iPad "Hills 1.0"'

say "=== 4. A newer one still, and DuoLoader quit in between"
# GitHub's API is used up, as it can be behind a VPN, so this one is read from the page for browsers. Later the API gives the same file another number.
release 1.2 "- Search\n"; touch "$PRETEND/limit"; hand key escape; sleep 1; check; sees "1.2 is ready"; screen 18-newer; rm "$PRETEND/limit"
expect "it was read from the page" 'grep -q "github.com/pat-example/trail-notes/releases/expanded_assets/v\{0,1\}1.2" "$PRETEND/log"'
hand press DuoLoader More; sleep 1; hand press DuoLoader "Quit DuoLoader"; sleep 3; pgrep -x DuoLoader && echo "still running"
pretend set iPad.near=true account=out; duoloader; sleep 8; places; hand press DuoLoader "Pocket Radio"; sees "Sign in to Xcode again" 60; window DuoLoader 19-signed-out
expect "the iPad got 1.2, once" 'on iPad "Hills 1.2.*installed 3 times"'

say "=== 5. Renewing"
screen 20-notified; pretend set account=in; hand press DuoLoader "Try Again"; expect "Pocket Radio was renewed on both, still 2.3" 'on iPhone "Pocket Radio 2.3.*installed 2 times" && on iPad "Pocket Radio 2.3.*installed 2 times"' 40; sleep 2; window DuoLoader 21-renewed

say "=== 5b. Looking for updates of one app, and of all"
looked() { grep -c "api.github.com/repos/$1/releases" "$PRETEND/log"; }
hand press DuoLoader Hills; sleep 1; one=$(looked pat-example/trail-notes) own=$(looked DerekDefense/DuoLoader)
hand press DuoLoader "Check Hills for Updates"; window DuoLoader 21-checking; sees "Checked just now"; expect "GitHub was asked about this app, and about nothing else" '(($(looked pat-example/trail-notes) == one + 1 && $(looked DerekDefense/DuoLoader) == own))'; sleep 1; window DuoLoader 21-checked
hand press DuoLoader "Check All for Updates"; sleep 3; expect "all asks about DuoLoader too" '(($(looked pat-example/trail-notes) == one + 2 && $(looked DerekDefense/DuoLoader) > own))'; window DuoLoader 21-checked-all
hand press DuoLoader "Pocket Radio"; sleep 1; expect "a file from this Mac has nothing to check" '! hand tree DuoLoader | grep -q "Check Pocket Radio for Updates"'

say "=== 6. An update that would erase data"
pretend set team=NEWTEAM999; hand press DuoLoader "Hills"; sleep 1; kept=$(pretend show | grep Hills)
hand press DuoLoader Update; sees "Updating would erase its data" 60; window DuoLoader 22-would-erase; blue 22-attention; hand press DuoLoader "Review…"; sleep 2; screen 23-asks; hand press DuoLoader "Keep My Data"; sleep 2; window DuoLoader 24-kept
expect "nothing changed" '[[ $kept == "$(pretend show | grep Hills)" ]] && ! grep -q ERASED "$PRETEND/log"'

say "=== 7. The rest of what a newcomer meets"
hand press DuoLoader More; sleep 1; screen 24-more; hand press DuoLoader "Choose Another Version…"; sleep 3; window DuoLoader 24-versions; hand key escape; sleep 1
kit="$PRETEND/github/pat-example/kit/v1.0"; ipa radio "Kit Lite" 1.0 "$kit/Kit-Lite.ipa"; ipa trail "Kit Pro" 1.0 "$kit/Kit-Pro.ipa"
hand key cmd+n; sleep 2; hand type "pat-example/kit"; hand key return; sleep 4; window DuoLoader 24-files; hand press DuoLoader "Kit-Pro.ipa"; sleep 3; window DuoLoader 24-file-picked; hand press DuoLoader Cancel; sleep 1
open ~/Builds; sleep 3; osascript -e 'tell application "Finder" to set bounds of front window to {1250, 200, 1800, 600}'; sleep 1
hand drag $(hand find Finder PocketRadio-2.3.ipa) 780 500; sleep 5; screen 24-dropped; sees "Pocket Radio is already in DuoLoader"; hand press DuoLoader Cancel; osascript -e 'tell application "Finder" to close windows'

say "=== 8. A folder, being told, and everything at once"
pretend set team=TEAM123456          # the first account again
hand press DuoLoader "Pocket Radio"; sleep 1; hand press DuoLoader "When there’s a newer build"; sleep 1; hand press DuoLoader "Tell me"; sleep 1; hand key cmd+w
ipa radio "Pocket Radio" 2.4 ~/Builds/PocketRadio-2.4.ipa; sleep 35; screen 27-told; defaults read com.apple.ncprefs 2>/dev/null | grep -iA4 duoloader | head; log show --last 15m --predicate 'process == "usernoted" AND eventMessage CONTAINS[c] "duoloader"' 2>/dev/null | cut -c1-260 | tail -12
hand menu DuoLoader; sleep 2; sees "2.4 is ready"; hand press DuoLoader Update; sleep 1; screen 27-updating
expect "the folder's newer build is on both" 'on iPhone "Pocket Radio 2.4" && on iPad "Pocket Radio 2.4"' 40; sleep 2; screen 27-quiet
hand press DuoLoader "Open DuoLoader"; sleep 2; hand press DuoLoader Hills; sleep 1; hand key "cmd+,"; sleep 2; screen 25-settings; hand key cmd+w; sleep 1; window DuoLoader 26-light
dark true; window DuoLoader 26-dark
dark false
for shade in Blue Violet Mint Graphite Dusk Sunset; do
	hand key "cmd+,"; sleep 1; hand press DuoLoader $shade; sleep 1; [[ $shade == Violet ]] && screen 33-chosen; hand key cmd+w; sleep 1
	[[ $shade == Sunset ]] || { window DuoLoader 33-$shade-light; dark true; window DuoLoader 33-$shade-dark; dark false; }
done
expect "the colour is remembered" '[[ $(defaults read io.github.derekdefense.duoloader shade) == sunset ]]'
pretend show; echo "$problems problems"; cat "$PRETEND/log" | tail -40

say "=== 8b. An iPad that sleeps, and a signing certificate that ends"
# Another account, a paid one, so that its certificate is over long before Apple's permission for the app.
certificate short 20 OTHERTEAM9; pretend set team=OTHERTEAM9 free=false days=365 'certificates=["short"]' iPad.asleep=true
mkdir -p ~/Trips; ipa trail "Day Trips" 1.0 ~/Trips/DayTrips-1.0.ipa com.example.daytrips; open -a "$root/$app" ~/Trips/DayTrips-1.0.ipa; sees "Day Trips"; sleep 2
hand press DuoLoader "Install on iPhone and iPad"; expect "the iPhone has Day Trips" 'on iPhone "Day Trips 1.0"' 40; sees "Pat’s iPad doesn’t answer" 60; window DuoLoader 34-asleep
pretend set iPad.asleep=false; expect "the iPad has it within half a minute of waking" 'on iPad "Day Trips 1.0"' 15
sees "Your signing certificate ends"; sleep 1; window DuoLoader 34-certificate-light; dark true; window DuoLoader 34-certificate-dark; dark false
hand press DuoLoader Renew; sleep 6; expect "renewing changes nothing without a newer certificate" 'on iPhone "Day Trips 1.0.*installed 1 times" && on iPad "Day Trips 1.0.*installed 1 times"'
certificate long 365 OTHERTEAM9; pretend set 'certificates=["short", "long"]'; hand press DuoLoader Renew
expect "both changed to the newer one, after one click" 'on iPhone "Day Trips 1.0.*installed 2 times" && on iPad "Day Trips 1.0.*installed 2 times"' 60; sees "Up to date"; window DuoLoader 34-renewed
pretend set team=TEAM123456 free=true days=7 'certificates=["cert"]'

say "=== 9. An IPA with links that lead outside"
dark false; mkdir -p ~/outside ~/linked/Payload; echo mine >~/outside/InfoPlist.strings; cp tools/testapp/picture.png ~/outside/mine.png; kept=$(cd ~/outside && ls && shasum *)
cp -R "$out/trail.app" ~/linked/Payload/Linked.app; ln -s ~/outside/mine.png ~/linked/Payload/Linked.app/DuoLoaderIcon60x60@2x.png; ln -s ~/outside ~/linked/Payload/Linked.app/en.lproj
(cd ~/linked && ditto -c -k --norsrc --keepParent Payload Linked.ipa); unzip -Z ~/linked/Linked.ipa | grep '^l'
open -a "$root/$app" ~/linked/Linked.ipa; sees "This file is damaged"; window DuoLoader 28-linked
expect "the files outside are unchanged" '[[ $kept == "$(cd ~/outside && ls && shasum *)" ]]'
hand press DuoLoader Cancel

say "=== 10. DuoLoader updates itself, from Applications and with Gatekeeper on, as on anyone's Mac"
osascript -e 'tell application "DuoLoader" to quit'; sleep 2; sudo spctl --global-enable; spctl --status; csrutil status
mine=/Applications/DuoLoader.app; trusting "$mine"
version() { defaults read "$mine/Contents/Info" CFBundleShortVersionString; }
item() { osascript -e "tell application \"System Events\" to tell process \"DuoLoader\" to click menu item \"$1\" of menu 1 of menu bar item 2 of menu bar 1" >/dev/null; }
flip() { # a switch in Settings, and what is seen then. If its words were hit and not the switch, that one is at the end of the row
	local x y; read -r x y < <(hand find DuoLoader "$1"); hand click "$x" "$y"; hand wait DuoLoader "$2" 5 >/dev/null 2>&1 && return
	x=$(osascript -e 'tell application "System Events" to tell process "DuoLoader" to tell window 1 to return (item 1 of (get position)) + (item 1 of (get size))'); hand click $((x - 45)) "$y"
}
frame() { osascript -e 'tell application "System Events" to tell process "DuoLoader" to tell window 1 to return (item 1 of (get position)) & (item 2 of (get position)) & (item 1 of (get size)) & (item 2 of (get size))' | tr -d ,; }
within() { local x y left top wide high; read -r x y < <(hand find DuoLoader "$1") && read -r left top wide high < <(frame) && say "      $1 is at $x $y, the window at $left $top, $wide by $high" && ((x > left && x < left + wide && y > top + 60 && y < top + high - 20)); }
resized() { osascript -e "tell application \"System Events\" to tell process \"DuoLoader\" to set size of window 1 to {$1, $2}"; sleep 1; }
now=$(version); newer "$now" "This one.\n"; duoloader "$mine"; sleep 6; places
item "Check for Updates…"; sees "DuoLoader $now is the newest version"; sleep 1; window DuoLoader 40-newest; hand key return; sleep 1
newer 9.0.0 "DuoLoader updates itself.\n\n- A notice in the window and the menu bar\n- A button to check at once\n\n**For** Macs with macOS 26 or later.\n"; newer 9.1.0 "An early look.\n" prerelease
hand key "cmd+,"; sleep 2; hand press DuoLoader "Check for Updates"; sees "DuoLoader 9.0.0 is available"; sleep 1; screen 41-settings
flip "Include prereleases of DuoLoader" "DuoLoader 9.1.0 is available"; sees "DuoLoader 9.1.0 is available"; sleep 1; screen 41-prerelease; flip "Include prereleases of DuoLoader" "DuoLoader 9.0.0 is available"; sees "DuoLoader 9.0.0 is available"; hand key cmd+w; sleep 1
expect "the notice's button can be seen" 'within "More about 9.0.0"'; hand tree DuoLoader | grep -iE "window|splitgroup|scrollarea|9\.0\.0|You have" | cut -c1-160 | head -20
resized 760 520; expect "in a small window too" 'within "More about 9.0.0"'; window DuoLoader 42-notice-small; resized 900 680
window DuoLoader 42-notice-light; dark true; window DuoLoader 42-notice-dark; dark false
hand menu DuoLoader; sleep 2; screen 43-panel; hand key escape; sleep 1
item "Check for Updates…"; sleep 3; window DuoLoader 44-asks; screen 44-screen
expect "nothing is changed before the yes" '[[ $(version) == "$now" ]]'; hand key return
expect "the new one is in Applications" '[[ $(version) == 9.0.0 ]]' 20; sleep 6; sees "DuoLoader is now 9.0.0"; sleep 2; places; sleep 1; window DuoLoader 45-updated; screen 45-screen
expect "it is the one that runs, alone, and nothing of the old one is left" '[[ $(ps -axo comm= | grep -c "/DuoLoader$") == 1 && $(ps -axo comm= | grep "/DuoLoader$") == "$mine"/* && $(ls -a /Applications | grep -c DuoLoader) == 1 ]]'
expect "the apps are still there" 'hand tree DuoLoader | grep -q Hills'
xattr -l "$mine"; log show --last 4m --predicate 'eventMessage CONTAINS "SystemPolicyAppBundles" OR eventMessage CONTAINS[c] "prevented from modifying"' 2>/dev/null | cut -c1-260 | tail -5
osascript -e 'tell application "DuoLoader" to quit'; sleep 2; rm -rf "$mine"
support=~/Library/Application\ Support/DuoLoader; mv "$support" "$support-aside"; trusting "$mine"; duoloader "$mine"; sees "DuoLoader 9.0.0 is available"; sleep 2; places
expect "on the first page the notice can be seen too, without being asked for" 'within "More about 9.0.0"'; window DuoLoader 46-first-notice
osascript -e 'tell application "DuoLoader" to quit'; sleep 2; rm -rf "$mine"; ditto "$app" "$mine"; duoloader "$mine"; sleep 6; places
item "Check for Updates…"; sees "DuoLoader 9.0.0 can’t be trusted"; sleep 1; window DuoLoader 47-not-signed; hand key return; sleep 1
osascript -e 'tell application "DuoLoader" to quit'; sleep 2; rm -rf "$mine" "$support"; mv "$support-aside" "$support"

say "=== What macOS says the first time a downloaded copy is opened"
osascript -e 'tell application "System Events" to tell appearance preferences to set dark mode to false' 
spctl --status
mkdir -p ~/Downloads/first; ditto -x -k "$out/DuoLoader.zip" ~/Downloads/first; xattr -w com.apple.quarantine "0083;$(printf %x "$(date +%s)");Safari;$(uuidgen)" ~/Downloads/first/DuoLoader.app
open ~/Downloads/first/DuoLoader.app & sleep 10; screen 30-blocked
hand click 960 453; sleep 2; open "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Security"; sleep 8; screen 31-open-anyway; hand press "System Settings" "Open Anyway"; sleep 3; screen 32-open-anyway-asks
ls ~/Library/Application\ Support/DuoLoader; say done; exit $((problems > 0))
