#!/bin/bash
# Compares what macOS notes about permissions for DuoLoader with what it notes about an app that does nothing, and answers what watch.sh left open.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); cd "$here/../.."
source tools/mac.sh; W=$HOME/watch; mkdir -p "$W"
curl -sSfL -o "$W/DuoLoader.zip" "https://github.com/DerekDefense/DuoLoader/releases/download/$TAG/DuoLoader.zip"; shasum -a 256 "$W/DuoLoader.zip"; ditto -x -k "$W/DuoLoader.zip" "$W"
app=$W/DuoLoader.app; empty=$W/Empty.app; mkdir -p "$empty/Contents/MacOS"
swiftc -O -parse-as-library "$here/empty.swift" -o "$empty/Contents/MacOS/Empty" 2>&1 | grep error:
plutil -create xml1 "$empty/Contents/Info.plist"; for pair in CFBundleIdentifier=com.example.empty CFBundleName=Empty CFBundleExecutable=Empty CFBundlePackageType=APPL CFBundleShortVersionString=1.0 LSMinimumSystemVersion=26.0; do plutil -insert "${pair%%=*}" -string "${pair#*=}" "$empty/Contents/Info.plist"; done
codesign --force --sign - "$empty"; hand_ready

notes() { # bundle identifier, since
	sleep 3; log show --start "$2" --info --debug --predicate "subsystem == \"com.apple.TCC\" AND eventMessage CONTAINS \"$1\"" 2>/dev/null >"$W/notes"
	echo "lines: $(grep -c kTCCService "$W/notes"), by permission:"; grep -oE 'kTCCService[A-Za-z]+' "$W/notes" | sort | uniq -c
}
try() { # title, app, name, bundle identifier, touch or alone
	echo; say "=== $1"; local since; since=$(date '+%Y-%m-%d %H:%M:%S'); open "$2"; sleep 25
	if [[ $5 == touch ]]; then hand tree "$3" | head -5; hand type hello; window "$3" "a-$3"; fi
	osascript -e "tell application id \"$4\" to quit" >/dev/null 2>&1; sleep 1; pkill -x "$3"; notes "$4" "$since"
}
try "Empty, left alone" "$empty" Empty com.example.empty alone; cp "$W/notes" "$W/notes-empty"
try "DuoLoader, left alone" "$app" DuoLoader io.github.derekdefense.duoloader alone; cp "$W/notes" "$W/notes-duo"
try "Empty, clicked and photographed by the test tool" "$empty" Empty com.example.empty touch
try "DuoLoader, clicked and photographed by the test tool" "$app" DuoLoader io.github.derekdefense.duoloader touch; cp "$W/notes" "$W/notes-duo-touch"
for one in empty duo duo-touch; do echo; say "=== the lines themselves: $one"; grep kTCCService "$W/notes-$one" | cut -c1-20,95-1100 | grep -E 'AddressBook|Calendar|Reminders|ScreenCapture|ListenEvent|DeveloperTool|Accessibility' | awk '{k=$0; gsub(/[0-9]+/,"N",k); if (!seen[k]++) print}' | head -24; done

echo; say "=== the names it looks up, and whether the picture file differs in more than its date"
sudo tcpdump -i pktap,all -w "$W/dns.pcapng" 'port 53 or port 5353 or port 853 or port 443' 2>/dev/null &
sleep 3; open "$app"; sleep 6; hand type "https://github.com/utmapp/UTM"; hand key return; sleep 8; pkill -x DuoLoader; sudo pkill -TERM tcpdump; sleep 2
sudo tcpdump -r "$W/dns.pcapng" -n -k NP 2>/dev/null | grep 'DuoLoader' | grep -E '\? |\.443: Flags \[S' | cut -c1-260 | head -20
build DuoLoader.xcodeproj DuoLoader 'generic/platform=macOS'; ours=build/DuoLoader/Build/Products/Release/DuoLoader.app
for one in "$app" "$ours"; do assetutil -I "$one/Contents/Resources/Assets.car" >"$W/assets-$((++n)).json"; done; grep -c '"SHA1Digest"' "$W"/assets-*.json; diff "$W/assets-1.json" "$W/assets-2.json" | head -12 && echo "end of differences"
for one in "$app" "$ours"; do echo "$one"; codesign -d --entitlements - --xml "$one" 2>/dev/null | grep -o 'com.apple[a-z.-]*'; done
echo "built with that setting left out:"; xcodebuild -project DuoLoader.xcodeproj -scheme DuoLoader -configuration Release -destination 'generic/platform=macOS' -derivedDataPath build/Tight CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO ENABLE_HARDENED_RUNTIME=YES build 2>&1 | grep -E 'BUILD|error:'
codesign -dvv build/Tight/Build/Products/Release/DuoLoader.app 2>&1 | grep flags; echo "rights: [$(codesign -d --entitlements - --xml build/Tight/Build/Products/Release/DuoLoader.app 2>/dev/null)]"; open build/Tight/Build/Products/Release/DuoLoader.app; sleep 8; window DuoLoader a-tight; pgrep -x DuoLoader >/dev/null && echo "and it runs"
say done
