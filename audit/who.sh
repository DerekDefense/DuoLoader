#!/bin/bash
# Which code asks macOS about Contacts, Calendar and Reminders while DuoLoader is used, and when macOS writes down that a file was opened.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); cd "$here/../.."
source tools/mac.sh; W=$HOME/watch; mkdir -p "$W"
title() { echo; say "=== $*"; }
source "$here/fetch.sh"; fetch "$W/DuoLoader.zip"; mkdir -p "$W/published"; ditto -x -k "$W/DuoLoader.zip" "$W/published"

title "1. When is a file's last-opened time written?"
at() { stat -f '%Sa' -t '%H:%M:%S' "$1"; }
for how in asked-late synced; do echo x >"$W/$how"; touch -a -t 202001010000 "$W/$how"; done; sleep 2
echo "both read at $(date +%H:%M:%S)"; cat "$W/asked-late" "$W/synced" >/dev/null; sleep 20; at "$W/synced" | sed 's/^/one looked at after 20 seconds says /'; sleep 20; at "$W/asked-late" | sed 's/^/one looked at after 40 seconds says /'

title "2. The session, with the questions traced to the code that asks them"
source tools/pretend/mac.sh; apps_ready >/dev/null; hand_ready
rm -rf build/DuoLoader; mkdir -p build/DuoLoader/Build/Products/Release; ditto "$W/published/DuoLoader.app" build/DuoLoader/Build/Products/Release/DuoLoader.app
python3 "$here/again.py" tools/session.sh tools/session-again.sh; chmod +x tools/session-again.sh
sudo log config --mode "level:debug,persist:debug" --subsystem com.apple.TCC
(known=" "; while sleep 0.3; do for p in $(pgrep -x DuoLoader); do [[ $known == *" $p "* ]] && continue; known+="$p "
	sudo dtrace -Z -q -p "$p" -n 'pid$target:TCC:TCCAccess*:entry { printf("\n@@ %Y %s\n", walltimestamp, probefunc); ustack(45); }' -o "$W/stacks.$p" 2>>"$W/dtrace.err" & done; done) & follow=$!
date '+%Y-%m-%d %H:%M:%S' >"$W/from"; tools/session-again.sh 2>&1 | grep --line-buffered -v '^PICTURE' | while IFS= read -r l; do echo "$(date +%H:%M:%S) $l"; done >"$W/session.txt"
grep -E '===|WRONG|problems|picture 0[4-9]' "$W/session.txt" | cut -c1-120
kill $follow; pkill -x DuoLoader; sleep 3; sudo pkill -TERM -x dtrace; sleep 2; sudo chmod a+r "$W"/stacks.*; ls -l "$W"/stacks.* | awk '{print $5,$9}'; sort "$W/dtrace.err" | uniq -c | head -5

title "3. The questions, as macOS logged them"
log show --start "$(cat "$W/from")" --info --debug --style compact --predicate 'subsystem == "com.apple.TCC"' 2>/dev/null >"$W/tcc"; wc -l <"$W/tcc"
grep -nE 'kTCCService(Calendar|Reminders|AddressBook)' "$W/tcc" | grep -iE 'duoloader|function=' | cut -c1-420 | head -24
echo "--- everything around the first one"; n=$(grep -nE 'kTCCService(Calendar|Reminders|AddressBook)' "$W/tcc" | grep -i duoloader | head -1 | cut -d: -f1); sed -n "$((n > 14 ? n - 14 : 1)),$((n + 12))p" "$W/tcc" | cut -c1-520

title "4. The code that asked, from inside DuoLoader"
python3 - "$W" <<'P'
import collections, pathlib, re, sys
seen, first = collections.Counter(), {}
for f in sorted(pathlib.Path(sys.argv[1]).glob("stacks.*")):
    for part in f.read_text(errors="replace").split("\n@@ ")[1:]:
        head, *stack = [l.strip() for l in part.splitlines() if l.strip()]
        names = [re.sub(r"\+0x[0-9a-f]+$", "", l) for l in stack]; way = []
        for n in names:
            place = n.split("`")[0]
            if not way or way[-1] != place: way.append(place)
        key = head.split()[-1], " < ".join(way); seen[key] += 1; first.setdefault(key, (head, names))
for (what, way), n in seen.most_common(): print(f"{n:5} {what}\n      {way}")
for (what, way), (head, names) in first.items():
    print("\n---", head); print("\n".join("   " + n[:170] for n in names[:34]))
P
say done
