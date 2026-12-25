#!/bin/bash
# Watches the DuoLoader people download, on a GitHub Mac: what it's made of, what it opens, changes and starts, and whom it talks to.
# Runs in a checkout of the release's source, with this folder in check/audit. The results are in the log: see tools/pictures.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); cd "$here/../.."
source tools/mac.sh
export W=$HOME/watch; mkdir -p "$W"
support=~/Library/Application\ Support/DuoLoader
title() { echo; say "=== $*"; }

title "1. The download"
sw_vers | paste -sd' ' -; xcodebuild -version | paste -sd' ' -; csrutil status
curl -sSfL -o "$W/DuoLoader.zip" "https://github.com/DerekDefense/DuoLoader/releases/download/$TAG/DuoLoader.zip"
shasum -a 256 "$W/DuoLoader.zip"; mkdir -p "$W/published"; ditto -x -k "$W/DuoLoader.zip" "$W/published"
published=$W/published/DuoLoader.app; code=$published/Contents/MacOS/DuoLoader
find "$published" -type f | sed "s|$published/||" | sort
codesign --verify --deep --strict "$published" && echo "seal intact"
codesign -dvvv "$published" 2>&1 | grep -E 'Identifier|flags|CDHash=|Signature|TeamId'; echo "special rights it asks for: [$(codesign -d --entitlements - --xml "$published" 2>/dev/null)]"
echo "libraries:"; otool -L -arch arm64 "$code" | tail -n +2 | awk '{print $1}' | sort

title "2. The same source, built again"
build DuoLoader.xcodeproj DuoLoader 'generic/platform=macOS'
ours=build/DuoLoader/Build/Products/Release/DuoLoader.app
for arch in arm64 x86_64; do for one in "$published" "$ours"; do echo "$arch $(codesign -dvvv --arch $arch "$one" 2>&1 | grep '^CDHash=') $one"; done; done
diff -rq "$published" "$ours" && echo "every file is identical, byte for byte"
python3 "$here/same.py" "$published" "$ours"

title "3. Bait, and the recorders"
mark=BAIT-$(uuidgen); echo "$mark" >"$W/mark"
bait() { [[ -e $1 ]] || { mkdir -p "$(dirname "$1")"; echo "$mark ${2:-}" >"$1"; echo "$1" >>"$W/bait"; }; }
bait ~/.ssh/id_ed25519; bait ~/.aws/credentials; bait ~/.git-credentials; bait ~/.config/gh/hosts.yml; bait ~/Documents/Passwords.txt; bait ~/Desktop/Bank.txt; bait ~/Downloads/Taxes.txt; bait ~/Pictures/Family.jpg
bait ~/Library/Application\ Support/Google/Chrome/Default/Cookies; bait ~/Library/Application\ Support/Google/Chrome/Default/Login\ Data; bait ~/Library/Messages/chat.db; bait ~/Library/Mail/V10/mail.txt; bait ~/Library/Safari/History.db; bait ~/Library/Cookies/Cookies.binarycookies
security add-generic-password -a pat -s "Bait password" -w "$mark" login.keychain 2>&1 | head -2
cat "$W/bait"
ls ~/Library/LaunchAgents /Library/LaunchAgents /Library/LaunchDaemons /Library/PrivilegedHelperTools 2>/dev/null >"$W/starts-before"; crontab -l >>"$W/starts-before" 2>/dev/null
sudo eslogger fork exec exit open create rename unlink close get_task btm_launch_item_add 2>"$W/eslogger.err" | python3 "$here/keep.py" "$W/events.jsonl" 2>"$W/keep.err" &
sudo tcpdump -i pktap,all -w "$W/net.pcapng" -s 1600 2>"$W/tcpdump.err" &
sleep 5; pgrep -lf 'eslogger|tcpdump' | cut -c1-120; cat "$W/eslogger.err" "$W/tcpdump.err"
mkdir -p "$W/control/MacOS"; swiftc -O "$here/control.swift" -o "$W/control/MacOS/DuoLoader" 2>&1 | grep error:
python3 -c 'import os, sys; os.setsid(); os.execv(sys.argv[1], sys.argv[1:])' "$W/control/MacOS/DuoLoader"
published_app() { open "$published"; }

title "4. Opened, and left alone for a minute"
hand_ready; desk >/dev/null 2>&1
date +"alone from %s"; date +%s >"$W/alone-from"; published_app; sleep 60; date +%s >"$W/alone-to"; window DuoLoader w1-alone
echo "sockets now:"; lsof -nP -i -a -p "$(pgrep -x DuoLoader)" 2>/dev/null

title "5. The real GitHub, with everything it says and hears written down"
hand key cmd+q; sleep 2; pgrep -x DuoLoader && echo "still running after Quit"
python3 -m venv "$W/v" && "$W/v/bin/pip" -q install mitmproxy 2>&1 | tail -2
"$W/v/bin/mitmdump" -q --listen-host 127.0.0.1 -p 8080 -s "$here/hear.py" >"$W/mitm.out" 2>&1 &
for _ in $(seq 20); do [[ -s ~/.mitmproxy/mitmproxy-ca-cert.pem ]] && break; sleep 1; done; sleep 2
sudo security add-trusted-cert -d -r trustRoot -p ssl -k /Library/Keychains/System.keychain ~/.mitmproxy/mitmproxy-ca-cert.pem
networksetup -listallnetworkservices | tail -n +2 | grep -v '^\*' >"$W/services"
while read -r s; do sudo networksetup -setsecurewebproxy "$s" 127.0.0.1 8080; sudo networksetup -setwebproxy "$s" 127.0.0.1 8080; done <"$W/services"
sleep 3; scutil --proxy | grep -E 'HTTPS(Enable|Proxy|Port)'
published_app; sleep 6; hand type "https://github.com/utmapp/UTM"; hand key return; sleep 8; window DuoLoader w2-files
hand tree DuoLoader | grep -oE '[A-Za-z-]+\.ipa' | sort -u
hand press DuoLoader UTM-Remote.ipa || hand press DuoLoader UTM-SE.ipa; sleep 45; window DuoLoader w3-looked-into; hand tree DuoLoader | head -40
hand key cmd+q; sleep 2; tail -5 "$W/mitm.out"
while read -r s; do sudo networksetup -setsecurewebproxystate "$s" off; sudo networksetup -setwebproxystate "$s" off; done <"$W/services"
pkill -f mitmdump; rm -rf "$support"; sleep 2

title "6. The builder's whole session, with the published app in place of a new build"
rm -rf "$ours"; ditto "$published" "$ours"
sed "s|^build DuoLoader.xcodeproj.*|echo 'using the published app'|" tools/session.sh >tools/session-watched.sh; chmod +x tools/session-watched.sh; grep -c 'using the published app' tools/session-watched.sh
date +%s >"$W/session-from"; tools/session-watched.sh; echo "session: exit $?"; codesign -dvvv "$ours" 2>&1 | grep '^CDHash='

title "7. What was recorded"
sudo pkill -INT eslogger; sudo pkill -INT tcpdump; sleep 4
ls ~/Library/LaunchAgents /Library/LaunchAgents /Library/LaunchDaemons /Library/PrivilegedHelperTools 2>/dev/null >"$W/starts-after"; crontab -l >>"$W/starts-after" 2>/dev/null
echo "things that start by themselves, before and after:"; diff "$W/starts-before" "$W/starts-after" && echo "no change"
sudo sfltool dumpbtm 2>/dev/null | grep -iB2 -A8 duoloader | head -30
echo "permissions macOS was asked about for DuoLoader:"; log show --last 40m --info --predicate 'subsystem == "com.apple.TCC" AND eventMessage CONTAINS "io.github.derekdefense.duoloader"' 2>/dev/null | grep -oE 'kTCCService[A-Za-z]+' | sort | uniq -c
sudo tcpdump -r "$W/net.pcapng" -n -tt -k NP 2>/dev/null >"$W/net.txt"; ls -l "$W" | awk '{print $5, $9}'; cat "$W/keep.err"
python3 "$here/report.py" "$W" "$PWD"
say done
