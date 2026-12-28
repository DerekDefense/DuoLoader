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

# The same app once more, with a stand-in for the fingerprint reader, which these Macs don't have. Only the first one is given to anyone.
expect "no stand-in is in the app" '! grep -q PretendFinger "$app/Contents/MacOS/DuoSign"'
xcodebuild -project Sign/DuoSign.xcodeproj -scheme DuoSign -configuration Release -destination 'generic/platform=macOS' -derivedDataPath build/DuoSignFinger 'SWIFT_ACTIVE_COMPILATION_CONDITIONS=$(inherited) PRETEND_FINGER' build >"$out/finger.log" 2>&1 & finger=$!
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
cp Sign/pretend/gh "$folder/gh" # Apple doesn't vouch for this one, so DuoSign has to throw it away and fetch the real one again
press "Connect…"; sees "Enter this code on GitHub’s page" 240; sleep 1; press Cancel 2
expect "a changed tool is replaced" 'codesign -dv "$folder/gh" 2>&1 | grep -q VEKTX9H2N7'; secret=
# From here on, a stand-in for codesign vouches for the stand-in for GitHub's tool. DuoSign itself is the same, it finds both through PATH.
hand key cmd+q; expect "it has quit" '! pgrep -x DuoSign >/dev/null' 10; begin() { open --env PATH="$root/Sign/pretend:$PATH" "$app"; }
cp Sign/pretend/gh "$folder/gh"; mkdir -p "$folder/pretend"
for release in "DuoLoader 1.2.0 published" "DuoLoader 1.3.0" "DuoShine 1.1.0 published" "DuoShine 1.2.0" "DuoLight 1.1.0 published"; do Sign/pretend/draft "$folder" $release; done
begin; sees "Connect…"; sleep 1; press "Connect…"; sees "1A2B-3C4D"; sleep 1; window DuoSign 07-code; touch "$folder/pretend/entered"; sees "GitHub is connected"; sleep 2; both 08-ready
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

say "=== 4. Another project"
for release in "NewApp 2.0.0 unlisted" "OldApp 1.0.0 published"; do Sign/pretend/draft "$folder" $release; done
printf '      - uses: actions/attest-build-provenance@v3\n      - run: gh release create "$tag" --draft files/*\n' >"$folder/pretend/NewApp/workflow.yml"
press "Add Project…" 2; hand type https://github.com/DerekDefense/Nothing; hand key return; sees "There is no DerekDefense/Nothing on GitHub"; window DuoSign 17-not-there; press Cancel 2
press "Add Project…" 2; hand type OldApp; hand key return; sees "New releases don’t wait for you yet"; sleep 1; window DuoSign 18-not-ready
press "Copy Instructions"; expect "the instructions have the public half" 'pbpaste | grep -qF "$(cat "$folder/key.pub")" && pbpaste | grep -q attest-build-provenance'; press Cancel 2
press "Add Project…" 2; hand type https://github.com/DerekDefense/NewApp; hand key return; sees "New releases wait for you as drafts"; sleep 1; screen 19-ready; press Add
sees "2.0.0 waits for you"; sleep 1; both 20-added
press "Check 2.0.0…" 2; hand type 0123456; hand key return; sees "GitHub’s proof for 2 files" 60; hand type "$word"; hand key return; sees "NewApp 2.0.0 is published" 60; sleep 1; screen 21-new-published; hand press DuoSign Done
expect "it's published, and signed with the key" 'published NewApp/2.0.0 && signed NewApp/2.0.0'; sees "Nothing to sign"

say "=== 5. Opened again"
hand key cmd+q; expect "it has quit" '! pgrep -x DuoSign >/dev/null' 10; begin; sees "Nothing to sign"; sees "1.3.0 is published, signed by you"; sees "2.0.0 is published, signed by you"; sleep 1; both 16-again
press "Remove NewApp" 2; expect "it is taken away" '! grep -q NewApp "$folder/projects.json"'; expect "GitHub still has it" 'published NewApp/2.0.0'
press "Save a Copy…" 2; press Copy; hand key cmd+q; sleep 2; expect "it doesn't quit and leave the key on the clipboard" 'pgrep -x DuoSign >/dev/null || [[ -z $(pbpaste) ]]'
if pgrep -x DuoSign >/dev/null; then press Cancel 2; expect "cancelling clears the clipboard" '[[ -z $(pbpaste) ]]'; else begin; sees "Nothing to sign"; fi

say "=== 6. A finger instead of the password"
wait $finger; code=$?; grep -E "error:" "$out/finger.log" | sort -u | head; expect "it's built" '((code == 0))'; real=$app; app=build/DuoSignFinger/Build/Products/Release/DuoSign.app
expect "the stand-in is in this one" 'grep -q PretendFinger "$app/Contents/MacOS/DuoSign"'
hand key cmd+q; expect "it has quit" '! pgrep -x DuoSign >/dev/null' 10
for release in "DuoShine 1.3.0" "DuoLight 1.2.0"; do Sign/pretend/draft "$folder" $release; done
begin; sees "2 releases wait for you"; press "Check 1.3.0…" 2; hand type 0123456; hand key return; sees "Use Touch ID next time" 60; sleep 1; screen 23-next-time
hand type "$word"; hand key return; sees "DuoShine 1.3.0 is published" 60; hand press DuoSign Done; sees "Touch ID signs, instead of the password"; sleep 1; both 24-touch-id
press "Check 1.2.0…" 2; hand type 0123456; hand key return; sees "GitHub’s proof for 2 files" 60; sleep 1; both 25-touch
expect "it doesn't talk about the password" '! hand tree DuoSign | grep -q -e "Your key’s password" -e "Try Touch ID Again"'; press "Sign and Publish" 2
expect "nothing is published without the finger" '! published DuoLight/1.2.0'; sees "Try Touch ID Again"; sleep 1; both 26-cancelled
printf right >"$folder/pretend/finger"; press "Try Touch ID Again" 2; sees "DuoLight 1.2.0 is published" 60
expect "it's signed with the key" 'published DuoLight/1.2.0 && signed DuoLight/1.2.0'; expect "it said what the finger is for" 'grep -qx "sign and publish DuoLight 1.2.0" "$folder/pretend/asked for a finger"'; hand press DuoSign Done; sees "Nothing to sign"; sleep 1
press "Turn Off" 2; expect "the password is forgotten" '[[ ! -e "$folder/password.locked" ]]'
hand key cmd+q; expect "it has quit" '! pgrep -x DuoSign >/dev/null' 10; app=$real; begin; sees "Nothing to sign"; sleep 1

say "=== 7. Signing out"
touch "$folder/pretend/stays"; press "Sign Out" 2; sees "You’re still signed in"; window DuoSign 21-still-signed-in
press "Sign Out" 2; sees "GitHub isn’t connected"; window DuoSign 22-signed-out
cat "$folder/pretend/asked" | sort | uniq -c | cut -c1-200
expect "the password is nowhere on the disk" '[[ -z $(find "$folder" "$TMPDIR" ~/Library/Preferences/io.github.derekdefense.duosign.plist -type f -size -9000k -exec grep -lF -- "$word" {} + 2>/dev/null) ]]'
say "$problems problems"; exit $((problems > 0))
