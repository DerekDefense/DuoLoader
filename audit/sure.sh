#!/bin/bash
# Checks what the recorder in watch.sh can miss, in ways that can't: file times for the bait, a recorder inside the kernel that only follows DuoLoader,
# each permission question with the moment it came up, and whether an IPA with links in it could change files elsewhere.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); cd "$here/../.."
source tools/mac.sh; W=$HOME/watch; mkdir -p "$W"
title() { echo; say "=== $*"; }
source "$here/fetch.sh"; fetch "$W/DuoLoader.zip"; mkdir -p "$W/published"; ditto -x -k "$W/DuoLoader.zip" "$W/published"

title "1. An IPA with links that lead out of it"
mkdir -p "$W/link/Payload/A.app"; cd "$W/link"; for f in one two; do printf 'mine\n' >"$W/$f"; done
ln -s "$W/one" Payload/A.app/one; ln -s "$W/two" Payload/A.app/two.png; ditto -c -k --norsrc --keepParent Payload a.ipa; mkdir out; ditto -x -k a.ipa out; ls -l out/Payload/A.app | tail -n +2 | awk '{print $9,$10,$11}'
printf 'import Foundation\ntry! Data("changed\\n".utf8).write(to: URL(fileURLWithPath: CommandLine.arguments[1]))\n' >w.swift; swiftc w.swift -o w && ./w out/Payload/A.app/one
sips -z 120 120 "$OLDPWD/tools/testapp/picture.png" --out out/Payload/A.app/two.png >/dev/null
echo "written through a link by Swift: $(head -c 20 "$W/one" | tr '\n' ' ')"; echo "written through a link by sips: $(file -b "$W/two")"; cd "$OLDPWD"

echo "archives whose two tables of contents disagree, unpacked by Apple's ditto:"
python3 - "$W/link" <<'P'
import pathlib, sys, zipfile
to = pathlib.Path(sys.argv[1]); good = b"Payload/A.app/aaaaaaaa.txt"
def make(name, first): # the name before the file's content is another than the one in the list at the end, and the list is what DuoLoader reads
    with zipfile.ZipFile(to / name, "w") as z: z.writestr("Payload/A.app/Info.plist", "x"); z.writestr(good.decode(), "escaped")
    data = (to / name).read_bytes(); assert len(first) == len(good); at = data.index(good); (to / name).write_bytes(data[:at] + first + data[at + len(good):])
make("up.zip", b"../../../../escaped-up.txt"); make("other.zip", b"Payload/A.app/bbbbbbbb.txt")
P
for z in up other; do mkdir -p "$W/link/deep/er/still/more/$z"; ditto -x -k "$W/link/$z.zip" "$W/link/deep/er/still/more/$z" 2>&1 | head -2; done
echo "found: $(cd "$W/link" && find "$HOME" -name 'escaped-up.txt' -maxdepth 8 2>/dev/null | sed "s|$HOME|~|") $(cd "$W/link/deep" && find . -type f | tr '\n' ' ')"

title "2. Everything is built before anything is recorded"
source tools/pretend/mac.sh; apps_ready >/dev/null; hand_ready
rm -rf build/DuoLoader; mkdir -p build/DuoLoader/Build/Products/Release; ditto "$W/published/DuoLoader.app" build/DuoLoader/Build/Products/Release/DuoLoader.app
# The session again, with the published app and with what was just built.
python3 - tools/session.sh tools/session-sure.sh <<'P'
import re, sys
s = open(sys.argv[1]).read()
s = re.sub(r"(?m)^build DuoLoader.xcodeproj.*$", "echo 'using the published app'", s)
s = s.replace('build tools/testapp', ': tools/testapp').replace("pretend_ready; apps_ready || exit 1", "pretend_ready")
s = s.split('say "=== What macOS says the first time')[0] + "exit $((problems > 0))\n"
open(sys.argv[2], "w").write(s)
P
chmod +x tools/session-sure.sh

title "3. Recorders"
sudo mdutil -a -i off >/dev/null 2>&1; mark=BAIT-$(uuidgen)
bait=(~/.ssh/id_ed25519 ~/.aws/credentials ~/.git-credentials ~/.config/gh/hosts.yml ~/Documents/Passwords.txt ~/Documents/Untouched.txt ~/Desktop/Bank.txt ~/Downloads/Taxes.txt ~/Pictures/Family.jpg ~/Music/Song.mp3 ~/Movies/Holiday.mov
	~/Library/Application\ Support/Google/Chrome/Default/Cookies ~/Library/Application\ Support/Google/Chrome/Default/Login\ Data ~/Library/Mail/V10/mail.txt ~/Library/Safari/Bookmarks.bait ~/Library/Cookies/Cookies.binarycookies ~/Library/Messages/bait.db ~/Library/Group\ Containers/bait/notes.txt)
lay() { for f in "${bait[@]}"; do mkdir -p "$(dirname "$f")"; rm -f "$f"; echo "$mark" >"$f"; touch -a -t 202001010000 "$f"; done; }
times() { for f in "${bait[@]}"; do echo "$(stat -f '%Sa' -t '%H:%M:%S' "$f") $f"; done; }
cat >"$W/files.d" <<'D'
#pragma D option quiet
#pragma D option bufsize=64m
#pragma D option switchrate=20hz
#pragma D option strsize=400
dtrace:::BEGIN { printf("ready\tready\tready\n"); }
syscall::open:entry, syscall::open_nocancel:entry, syscall::open_extended:entry, syscall::open_dprotected_np:entry { self->p = arg0; self->f = arg1; }
syscall::openat:entry, syscall::openat_nocancel:entry { self->p = arg1; self->f = arg2; }
syscall::guarded_open_np:entry, syscall::guarded_open_dprotected_np:entry { self->p = arg0; self->f = arg3; }
syscall::open*:return, syscall::guarded_open*:return /self->p && (execname == "DuoLoader" || execname == "Planted")/ { printf("%s\t%s\t%s\n", execname, self->f & 3 ? "write" : "read", copyinstr(self->p)); }
syscall::open*:return, syscall::guarded_open*:return /self->p && (strstr(copyinstr(self->p), "Passwords.txt") != NULL || strstr(copyinstr(self->p), "Bank.txt") != NULL || strstr(copyinstr(self->p), "Taxes.txt") != NULL || strstr(copyinstr(self->p), "id_ed25519") != NULL || strstr(copyinstr(self->p), "Login Data") != NULL || strstr(copyinstr(self->p), "Untouched.txt") != NULL)/
	{ printf("BAIT\t%Y %s %d parent %d %s\t%s\n", walltimestamp, execname, pid, ppid, self->f & 3 ? "write" : "read", copyinstr(self->p)); }
syscall::open*:return, syscall::guarded_open*:return { self->p = 0; self->f = 0; }
syscall::unlink:entry, syscall::rmdir:entry /execname == "DuoLoader"/ { printf("%s\tdelete\t%s\n", execname, copyinstr(arg0)); }
syscall::rename:entry /execname == "DuoLoader"/ { printf("%s\trename\t%s -> %s\n", execname, copyinstr(arg0), copyinstr(arg1)); }
syscall::renameatx_np:entry, syscall::renameat:entry /execname == "DuoLoader"/ { printf("%s\trename\t%s -> %s\n", execname, copyinstr(arg1), copyinstr(arg3)); }
D
mkdir -p "$W/control/MacOS"; swiftc -O "$here/control.swift" -o "$W/control/MacOS/Planted"
sudo dtrace -Z -s "$W/files.d" -o "$W/files.txt" 2>"$W/dtrace.err" &
for _ in $(seq 40); do grep -q ready "$W/files.txt" 2>/dev/null && break; sleep 1; done; echo "in-kernel recorder ready: $(grep -c ready "$W/files.txt")"; head -3 "$W/dtrace.err"
lay; times >"$W/now"; cp "$W/now" "$W/first"
(cp "$W/now" "$W/old"; while sleep 1; do times >"$W/new"; diff "$W/old" "$W/new" | grep '^>' | sed "s/^>/$(date +%H:%M:%S) opened at/" >>"$W/opened"; cp "$W/new" "$W/old"; done) 2>/dev/null & poll=$!
phase() { sleep 2; echo "$(date +%H:%M:%S) ---- $*" | tee -a "$W/opened"; }

title "4. First without DuoLoader: the planted program, then nothing for three minutes"
phase "the planted program"; "$W/control/MacOS/Planted"; sleep 180
phase "bait laid afresh"; lay

title "5. The builder's session with the published app, and no planted program"
touch "$W/since"; sleep 1; phase "DuoLoader's session"
date '+%Y-%m-%d %H:%M:%S' >"$W/from"; tools/session-sure.sh 2>&1 | grep --line-buffered -v '^PICTURE' | while IFS= read -r l; do echo "$(date +%H:%M:%S) $l"; done >"$W/session.txt"
grep -E '===|OK  |WRONG|problems' "$W/session.txt" | cut -c1-160; date '+%Y-%m-%d %H:%M:%S' >"$W/to"
phase "DuoLoader's session is over"; pkill -x DuoLoader
echo "new or changed in personal places, or in places that start programs:"
find ~/.ssh ~/.aws ~/.config ~/Documents ~/Desktop ~/Downloads ~/Pictures ~/Music ~/Movies ~/Library/LaunchAgents /Library/LaunchAgents /Library/LaunchDaemons /Library/PrivilegedHelperTools /etc/ /usr/local/bin -newer "$W/since" -not -type d 2>/dev/null >"$W/changed"; grep -v 'photoslibrary/database' "$W/changed" | head -30; echo "and $(grep -c 'photoslibrary/database' "$W/changed") files of the Photos app's own index"
phase "bait laid afresh, then the planted program again"; lay; "$W/control/MacOS/Planted"; sleep 4; kill $poll

title "6. Which bait was opened, when, and by whom"
echo "by the files' own times:"; cat "$W/opened"
echo "by the recorder in the kernel, whole Mac, leaving out this script's own laying of bait:"; grep '^BAIT' "$W/files.txt" | grep -vE ' (bash|touch|rm|stat|cp) ' | cut -f2- | sort | uniq -c | head -40
echo
sudo pkill -TERM -x dtrace; sleep 4; echo "events dropped by the recorder: $(grep -c -i drop "$W/dtrace.err")"; sort "$W/dtrace.err" | uniq -c | head -5
python3 - "$W/files.txt" "$PWD" <<'P'
import collections, pathlib, re, sys
home, seen = str(pathlib.Path.home()), collections.Counter()
for l in open(sys.argv[1], errors="replace"):
    w = l.rstrip("\n").split("\t")
    if len(w) != 3 or w[0] != "DuoLoader": continue
    p = w[2].replace(sys.argv[2], "CHECKOUT").replace(home, "~"); p = re.sub(r"/(private/)?var/folders/[^/]+/[^/]+/", "TMP/", p)
    if p.startswith("~/Library/Application Support/DuoLoader"): p = "~/Library/Application Support/DuoLoader/..."
    elif p.startswith(("/System", "/usr", "/Library", "/private/var/db", "/AppleInternal", "CHECKOUT/build", "TMP")): p = "/".join(p.split("/")[:3]) + "/..."
    p = re.sub(r"[0-9a-fA-F]{8}-[0-9a-fA-F-]{27}", "UUID", p); seen[(w[1], p)] += 1
for (kind, p), n in sorted(seen.items()): print(f"{n:6} {kind:7} {p}"[:260])
P
title "7. Permission questions, and the moment they came up"
log show --start "$(cat "$W/from")" --end "$(cat "$W/to")" --info --predicate 'subsystem == "com.apple.TCC" AND eventMessage CONTAINS "io.github.derekdefense.duoloader" AND eventMessage CONTAINS "kTCCService"' 2>/dev/null >"$W/tcc"
python3 - "$W/tcc" "$W/session.txt" <<'P'
import collections, re, sys
steps = [(l[:8], l[9:]) for l in open(sys.argv[2], errors="replace") if re.match(r"\d\d:\d\d:\d\d ", l) and re.search(r"===|OK |picture", l)]
seen, first = collections.Counter(), {}
for l in open(sys.argv[1], errors="replace"):
    if not (m := re.match(r"\S+ (\d\d:\d\d:\d\d)", l)): continue
    service = re.search(r"kTCCService\w+", l)[0]; text = re.sub(r"\d+", "N", l[l.find("TCC:"):])
    asker = re.search(r"Sub:\{([^}]*)\}", l); resp = re.search(r"(?:accessing|requesting|ACCESSING|REQUESTING)[^=]*=\{[^}]*?identifier=([\w.-]+)", l); path = re.search(r"binary_path=([^,}]+)", l)
    key = (service, asker[1] if asker else "", resp[1] if resp else "", path[1].split("/")[-1] if path else "", "preflight" if re.search(r"preflight=(yes|1|true)", l) else "")
    seen[key] += 1
    if key not in first:
        near = [s for t, s in steps if t <= m[1]]; first[key] = (m[1], near[-1].strip()[:90] if near else "", text[:700])
for k, n in sorted(seen.items()): print(n, *k, "| first at", first[k][0], "after:", first[k][1])
print("--- one whole line of each kind")
for k in sorted(first):
    if k[0] in ("kTCCServiceAddressBook", "kTCCServiceCalendar", "kTCCServiceReminders", "kTCCServiceDeveloperTool"): print(*k, "::", first[k][2])
P
title "8. The same questions, for an app that only runs xcodebuild"
app=$W/RunsXcode.app; mkdir -p "$app/Contents/MacOS"; swiftc -O -parse-as-library "$here/runs-xcode.swift" -o "$app/Contents/MacOS/RunsXcode" 2>&1 | grep error:
plutil -create xml1 "$app/Contents/Info.plist"; for pair in CFBundleIdentifier=com.example.runsxcode CFBundleName=RunsXcode CFBundleExecutable=RunsXcode CFBundlePackageType=APPL CFBundleShortVersionString=1.0 LSMinimumSystemVersion=26.0; do plutil -insert "${pair%%=*}" -string "${pair#*=}" "$app/Contents/Info.plist"; done; codesign --force --sign - "$app"
since=$(date '+%Y-%m-%d %H:%M:%S'); open --env "WORDS=xcodebuild|-project|$PWD/tools/testapp/TestApp.xcodeproj|-scheme|TestApp|-configuration|Release|-destination|generic/platform=iOS|-derivedDataPath|$W/again|CODE_SIGNING_ALLOWED=NO|build" "$app"; sleep 60; pkill -x RunsXcode; sleep 3; ls "$W/again/Build/Products" 2>&1 | head -2
log show --start "$since" --info --predicate 'subsystem == "com.apple.TCC" AND eventMessage CONTAINS "com.example.runsxcode"' 2>/dev/null | grep -oE 'kTCCService[A-Za-z]+' | sort | uniq -c

title "9. The picture file"
xcodebuild -project DuoLoader.xcodeproj -scheme DuoLoader -configuration Release -destination 'generic/platform=macOS' -derivedDataPath build/Again build 2>&1 | grep -E 'BUILD|error:'
assetutil -I "$W/published/DuoLoader.app/Contents/Resources/Assets.car" >"$W/a1"; assetutil -I build/Again/Build/Products/Release/DuoLoader.app/Contents/Resources/Assets.car >"$W/a2"; echo "pictures with fingerprints: $(grep -c SHA1Digest "$W/a1") and $(grep -c SHA1Digest "$W/a2"). Differences:"; diff "$W/a1" "$W/a2" | head -12
say done
