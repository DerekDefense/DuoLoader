#!/bin/bash
# Uses DuoSign on a GitHub Mac from the first start to a published release. Nothing real is signed or published: the key is made for
# this, and Sign/pretend/gh stands in for GitHub. Only GitHub's own tool is fetched for real, and its page is asked for a code once.
set -uo pipefail
source "$(dirname "$0")/../tools/mac.sh"; cd "$root"
swift test --package-path Sign/DuoSignCore >"$out/tests.log" 2>&1 & tests=$!
build Sign/DuoSign.xcodeproj DuoSign 'generic/platform=macOS' || exit 1
app=build/DuoSign/Build/Products/Release/DuoSign.app
rights=$(codesign -d --entitlements - --xml "$app" 2>/dev/null)
[[ -z $rights ]] && codesign -dv "$app" 2>&1 | grep -qE 'flags=.*runtime' || { echo "WRONG this build has entitlements or isn't hardened: $rights"; exit 1; }
say "OK    no entitlements, and hardened"
ditto -c -k --keepParent "$app" "$out/DuoSign.zip"; file "$out/DuoSign.zip"

problems=0 folder=~/Library/Application\ Support/DuoSign word="a password for this test"
expect() { for _ in $(seq "${3:-1}"); do eval "$2" && break; sleep 1; done; if eval "$2"; then say "OK    $1"; else say "WRONG $1"; problems=$((problems + 1)); fi; }     # what, a test, [how many seconds]
sees() { if hand wait DuoSign "$1" "${2:-30}" >/dev/null 2>&1; then say "OK    it says: $1"; else say "WRONG it doesn't say: $1"; [[ -n ${secret:-} ]] || { hand tree DuoSign | head -70; screen "wrong-$problems"; }; problems=$((problems + 1)); fi; }
press() { hand press DuoSign "$1" || problems=$((problems + 1)); sleep "${2:-1}"; }
dark() { osascript -e "tell application \"System Events\" to tell appearance preferences to set dark mode to $1"; sleep 2; }
both() { window DuoSign "$1-light"; dark true; window DuoSign "$1-dark"; dark false; }
published() { python3 -c 'import json, sys; sys.exit(json.load(open(sys.argv[1]))["draft"])' "$folder/pretend/$1/release.json"; }
signed() { (cd "$folder/pretend/$1/files" && echo "DerekDefense $(cat "$folder/key.pub")" >"$out/allowed" && ssh-keygen -Y verify -f "$out/allowed" -I DerekDefense -n duo-release -s checksums.txt.sig <checksums.txt); }

wait $tests; code=$?; grep -E "error:|✘|Test run" "$out/tests.log" | cut -c1-300; expect "the tests pass on a Mac" '((code == 0))'
hand_ready; desk >/dev/null 2>&1

say "=== 1. The key"
open "$app"; sees "Make your key"; sleep 2; both 01-first; hand tree DuoSign | head -60
press "Make Key…" 2; hand press DuoSign Password; hand type "$word"; hand press DuoSign "The same password again"; hand type "$word"; sleep 1; screen 02-make; hand key return
sees "Your key is on this Mac"; expect "only its owner can read the key" '[[ $(stat -f %Lp "$folder/key") == 600 && $(stat -f %Lp "$folder") == 700 ]]'
expect "the key is locked" '! ssh-keygen -y -P "" -f "$folder/key" >/dev/null 2>&1'; window DuoSign 03-made
press "Save a Copy…" 2; screen 04-copy; press Copy; expect "the secret half is on the clipboard" '[[ $(pbpaste) == "$(cat "$folder/key")" ]]'; screen 05-copied
press "It’s Saved" 2; expect "the clipboard is empty again" '[[ -z $(pbpaste) ]]'; sees "A copy is saved"
press "Copy Public Half"; expect "the public half is on the clipboard" '[[ $(pbpaste) == "$(cat "$folder/key.pub")" ]]'; sleep 2; window DuoSign 06-half

say "=== 2. GitHub"
secret=1 # no picture of a code that is real
press "Connect…"; sees "Enter this code on GitHub’s page" 240; sleep 1; press Cancel 2; secret=
sees "Connect…" 10; ((problems)) && { echo "gh runs: $(pgrep -fl "$folder/gh")"; sample DuoSign 1 2>/dev/null | grep -E "Thread|gh|signIn|wait" | cut -c1-160 | head -40; press Cancel 2; hand wait DuoSign "Connect…" 5; exit 1; }
expect "the tool is GitHub's, and works" '"$folder/gh" --version && codesign -dv "$folder/gh" 2>&1 | grep Team'
expect "nobody is signed in" '! "$folder/gh" auth status >/dev/null 2>&1'
cp Sign/pretend/gh "$folder/gh"; mkdir -p "$folder/pretend"
for release in "DuoLoader 1.2.0 published" "DuoLoader 1.3.0" "DuoShine 1.1.0 published" "DuoShine 1.2.0" "DuoLight 1.1.0 published"; do Sign/pretend/draft "$folder" $release; done
press "Connect…"; sees "1A2B-3C4D"; sleep 1; window DuoSign 07-code; touch "$folder/pretend/entered"; sees "GitHub is connected"; sleep 2; both 08-ready
((problems)) && { echo "stopping: the rest needs this"; exit 1; }

say "=== 3. Releases"
press Continue; sees "2 releases wait for you"; sleep 1; both 09-releases; hand tree DuoSign | head -80
press "Check 1.2.0…" 2; screen 10-asks; hand type abcdef1; hand key return; sees "The code doesn’t match"; sleep 1; screen 11-refused
expect "nothing was published" '! published DuoShine/1.2.0'; press Close 2
press "Check 1.2.0…" 2; hand type 0123456; hand key return; sees "GitHub’s proof for 4 files" 60; sleep 1; screen 12-checked
hand type "not the password"; hand key return; sees "That isn’t the key’s password"; sleep 1; window DuoSign 13-wrong-password; expect "still nothing was published" '! published DuoShine/1.2.0'
hand type "$word"; hand key return; sees "DuoShine 1.2.0 is published" 60; sleep 1; screen 14-published; dark true; window DuoSign 14-published-dark; dark false
expect "it's published, and signed with the key" 'published DuoShine/1.2.0 && signed DuoShine/1.2.0'; hand press DuoSign Done; sees "One release waits for you"; sleep 1; window DuoSign 15-one-left
press "Check 1.3.0…" 2; hand type 0123456; hand key return; sees "GitHub’s proof for 2 files" 60; hand type "$word"; hand key return; sees "DuoLoader 1.3.0 is published" 60; hand press DuoSign Done
expect "DuoLoader too" 'published DuoLoader/1.3.0 && signed DuoLoader/1.3.0'; sees "Nothing to sign"

say "=== 4. Opened again"
hand key cmd+q; expect "it has quit" '! pgrep -x DuoSign >/dev/null' 10; open "$app"; sees "Nothing to sign"; sees "1.3.0 is published, signed by you"; sleep 1; both 16-again
press "Sign Out" 2; sees "GitHub isn’t connected"; window DuoSign 17-signed-out
cat "$folder/pretend/asked" | sort | uniq -c | cut -c1-200
expect "the password is nowhere on the disk" '[[ -z $(find "$folder" "$TMPDIR" ~/Library/Preferences/io.github.derekdefense.duosign.plist -type f -size -9000k -exec grep -lF -- "$word" {} + 2>/dev/null) ]]'
say "$problems problems"; exit $((problems > 0))
