"""Says in a page what the recorders saw: report.py FOLDER CHECKOUT"""
import collections, json, pathlib, re, sys
W, home, checkout = pathlib.Path(sys.argv[1]), str(pathlib.Path.home()), sys.argv[2]
def lines(name): return (W / name).read_text(errors="replace").splitlines() if (W / name).exists() else []
def number(name): return float((lines(name) or ["0"])[0])

def short(p):
    p = p.replace(checkout, "CHECKOUT").replace(home, "~")
    p = re.sub(r"/(private/)?var/folders/[^/]+/[^/]+/", "TMP/", p)
    p = re.sub(r"[0-9A-F]{8}-[0-9A-F-]{27}", "UUID", p)
    return p
def group(p):
    p = short(p)
    for start, depth in (("/System/", 3), ("/Library/", 4), ("/usr/", 4), ("/Applications/", 3), ("/dev/", 3), ("/private/", 5), ("~/watch/published", 4), ("CHECKOUT", 4), ("TMP/", 2), ("~/pretend", 3)):
        if p.startswith(start): return "/".join(p.split("/")[:depth]) + ("/…" if p.count("/") >= depth else "")
    return p

everything = [json.loads(l) for l in lines("events.jsonl")]
control = {e["pid"] for e in everything if "/watch/control/" in e["who"]}
events = [e for e in everything if e["pid"] not in control]
app = [e for e in events if e["who"].endswith("MacOS/DuoLoader")]
print(f"\n--- {len(events)} events kept: {len(app)} by DuoLoader itself, the rest by programs it started")
print("\n--- programs started by DuoLoader or by those programs")
for (who, path), n in sorted(collections.Counter((e["who"].split("/")[-1], short(e["path"])) for e in events if e["kind"] == "exec").items()): print(f"{n:5}  {who} -> {path}")
print("\n--- their words, once each")
said = collections.Counter(re.sub(r"\b[0-9A-F]{40}\b", "HASH", short(" ".join(e["args"] or [])))[:230] for e in events if e["kind"] == "exec" and e["who"].endswith("MacOS/DuoLoader") or e["kind"] == "exec" and e["path"].endswith("/env"))
for words, n in sorted(said.items()): print(f"{n:5}  {words}")

def table(title, some):
    print("\n---", title)
    for path, n in sorted(collections.Counter(some).items()): print(f"{n:5}  {path}")
table("opened to read, by DuoLoader itself", [group(e["path"]) for e in app if e["kind"] == "open" and not e["flag"] & 2])
table("made, changed, renamed or deleted, by DuoLoader itself", [f'{e["kind"] if e["kind"] != "close" else "written"} {group(e["path"])}' for e in app if e["kind"] in ("create", "close", "rename", "unlink")])
mine = [e for e in events if not e["who"].endswith("MacOS/DuoLoader")]
personal = lambda p: short(p).startswith("~") and not short(p).startswith(("~/pretend", "~/watch"))
table("opened in the home folder by the programs it started", [f'{e["who"].split("/")[-1]}: {group(e["path"])}' for e in mine if e["kind"] == "open" and personal(e["path"])])
table("made, changed, renamed or deleted by the programs it started", [f'{e["who"].split("/")[-1]}: {e["kind"] if e["kind"] != "close" else "written"} {group(e["path"])}' for e in mine if e["kind"] in ("create", "close", "rename", "unlink")])
table("reached into other programs, or added something that starts by itself", [f'{e["who"].split("/")[-1]}: {e["kind"]} {short(e["path"])[:260]}' for e in events if e["kind"] in ("get_task", "btm_launch_item_add")])

bait = set(lines("bait"))
print("\n--- the planted misbehaving program, to show that this would be noticed. Bait it touched:", {short(e["path"]) for e in everything if e["pid"] in control and e.get("path") in bait} or "NOT NOTICED")
touched = [(e["who"], e["kind"], short(e["path"])) for e in events if e.get("path") in bait]
print(f"\n--- bait: {len(bait)} files, touched: {len(touched)}", *sorted(set(touched)), sep="\n")
print("copies of the bait inside DuoLoader's own folder:", [str(p) for p in pathlib.Path(home, "Library/Application Support/DuoLoader").rglob("*") if p.is_file() and lines("mark") and lines("mark")[0].encode() in p.read_bytes()])

# The network. Every packet carries the program it belongs to.
net = lines("net.txt"); print(f"\n--- network: {len(net)} packets on the whole Mac. The first ones look like this:", *[l[:230] for l in net[:3]], sep="\n")
names, asked = {}, {}
for l in net:
    if m := re.search(r": (\d+)\+?\S* .*?\b(?:A|AAAA|HTTPS|Type65)\? (\S+?)\.? ", l + " "): asked[m[1]] = m[2]
    if ".53 > " in l and (m := re.search(r": (\d+)\S* \d+/", l)):
        for ip in re.findall(r"\bA{1,4} ([0-9a-f.:]+)", l): names.setdefault(ip.rstrip("."), asked.get(m[1], "?"))
children = {e["who"].split("/")[-1] for e in events}
def programs(l): return [(n, int(p)) for n, p in re.findall(r"proc ([^:,()]+):(\d+)", l)]
talk, planted, ports, alone = collections.Counter(), collections.Counter(), collections.defaultdict(set), []
pids = {e["pid"] for e in events}
for l in net:
    who = [n for n, p in programs(l) if n.startswith("DuoLoader") or p in pids | control]
    if not who: continue
    m = re.search(r"\bIP6? (\S+?)\.(\d+) > (\S+?)\.(\d+):", l)
    if not m: talk[(who[0], l[-120:])] += 1; continue
    (src, sp, dst, dp) = m.groups(); far = (dst, dp) if int(sp) > int(dp) else (src, sp)
    if {p for _, p in programs(l)} & control: planted[f"{names.get(far[0], '')} {far[0]} port {far[1]}"] += 1; continue
    talk[(who[0], f"{names.get(far[0], '')} {far[0]} port {far[1]}")] += 1
    if far[1] == "8080": ports["mitm"].add(int(sp if far[0] == dst else dp))
    if number("alone-from") <= float(re.match(r"[\d.]+", l)[0]) <= number("alone-to"): alone.append(l[:200])
print("\n--- names looked up for DuoLoader:", dict(collections.Counter(m[1] for l in net if any(n.startswith("DuoLoader") and p not in control for n, p in programs(l)) and (m := re.search(r"\\? (\S+?)\.? \(", l)))))
print("\n--- whom the planted program talked to:", dict(planted) or "NOT NOTICED")
print("\n--- whom DuoLoader and the programs it started talked to, from every packet")
for (who, whom), n in sorted(talk.items()): print(f"{n:6}  {who}: {whom}")
print(f"\n--- packets while it was open and left alone: {len(alone)}", *alone[:10], sep="\n")
print("\n--- every request DuoLoader made to the real internet, as it was sent")
others = collections.Counter()
for e in map(json.loads, lines("heard.jsonl")):
    if e["port"] not in ports["mitm"]: others[re.sub(r"^(\w+://[^/]+).*", r"\1", e["url"])] += 1; continue
    print(f'{e["method"]} {e["url"][:170]}\n     headers {e["headers"]}\n     body {e["body"]} bytes, bait in it: {e["bait"]}\n     answer {e["code"]}, {e["got"]} bytes, {e["type"]} {e["to"]}')
print("requests by other programs on that Mac at the same time:", dict(others))
print("programs of the whole Mac that used the network:", dict(collections.Counter(n for l in net for n, _ in programs(l)).most_common(25)))
