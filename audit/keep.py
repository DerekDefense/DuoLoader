"""Reads eslogger's events and keeps what DuoLoader and the programs it started did: keep.py FILE"""
import json, pathlib, re, sys
ours, numbers, seen, lost, last = set(), re.compile(rb'"pid": ?(\d+)'), 0, 0, None
order = re.compile(rb'"global_seq_num": ?(\d+)')
with open(sys.argv[1], "w") as out:
    for line in sys.stdin.buffer:
        seen += 1
        if seen % 5000 == 0: pathlib.Path(sys.argv[1] + ".count").write_text(f"{seen} {lost}")
        if n := order.search(line):
            n = int(n[1]); lost += max(0, n - last - 1) if last is not None else 0; last = n
        if b'/DuoLoader"' not in line and not any(int(p) in ours for p in numbers.findall(line)): continue
        try: e = json.loads(line)
        except ValueError: continue
        who, (kind, what) = e["process"], next(iter(e["event"].items()))
        pid, path = who["audit_token"]["pid"], who["executable"]["path"]
        mine = pid in ours or path.endswith("MacOS/DuoLoader")
        if kind == "exec" and what["target"]["executable"]["path"].endswith("MacOS/DuoLoader"): mine = True
        if not mine: continue
        ours.add(pid)
        note = {"t": e["time"], "pid": pid, "who": path, "kind": kind}
        def place(d): return d["existing_file"]["path"] if d.get("existing_file") else d["new_path"]["dir"]["path"] + "/" + d["new_path"]["filename"] if d.get("new_path") else str(d)[:200]
        if kind == "fork": ours.add(what["child"]["audit_token"]["pid"]); continue
        elif kind == "exec": note |= {"path": what["target"]["executable"]["path"], "args": what.get("args")}
        elif kind == "open": note |= {"path": what["file"]["path"], "flag": what["fflag"]}
        elif kind == "create": note["path"] = place(what["destination"]) if "destination" in what else str(what)[:200]
        elif kind == "rename": note |= {"path": place(what["destination"]), "from": what["source"]["path"]}
        elif kind == "unlink": note["path"] = what["target"]["path"]
        elif kind == "close":
            if not what.get("modified"): continue
            note["path"] = what["target"]["path"]
        elif kind == "exit": ours.discard(pid); continue
        else: note["path"] = json.dumps(what)[:300]
        out.write(json.dumps(note) + "\n"); out.flush()
pathlib.Path(sys.argv[1] + ".count").write_text(f"{seen} {lost}")
