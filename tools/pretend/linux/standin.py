#!/usr/bin/env python3
"""On Linux only: small stand-ins for the parts of macOS that DuoLoader calls and Linux lacks. codesign here writes down what it was told instead of signing."""
import os, pathlib, plistlib, shutil, subprocess, sys
name, words = pathlib.Path(sys.argv[0]).name, sys.argv[1:]
def after(flag): return words[words.index(flag) + 1] if flag in words else None
if name == "ditto": sys.exit(subprocess.run(["unzip", "-q", words[2], "-d", words[3]]).returncode)
if name == "sips": shutil.copy(words[3], after("--out"))
if name == "security":
    sha = subprocess.run(["shasum", pathlib.Path(os.environ["PRETEND"]) / "cert.der"], capture_output=True, text=True).stdout.split()[0].upper()
    print(f'  1) {sha} "Apple Development: Pat Example (ABCDE12345)"')
if name == "codesign":
    target = pathlib.Path(words[-1]); note = target / "signature.plist" if target.is_dir() else pathlib.Path(str(target) + ".signature")
    if "--sign" in words:
        rights = after("--entitlements")
        inner = [p for p in target.rglob("*") if p.suffix in (".framework", ".appex")] if target.is_dir() else []
        if any(not (p / "signature.plist").exists() for p in inner): sys.exit("inside not signed")
        note.write_bytes(plistlib.dumps({"by": after("--sign"), "rights": plistlib.loads(pathlib.Path(rights).read_bytes()) if rights else {}, "info": (target / "Info.plist").read_bytes() if (target / "Info.plist").exists() else b""}))
    elif "--verify" in words: sys.exit(0 if note.exists() and plistlib.loads(note.read_bytes())["info"] == (target / "Info.plist").read_bytes() else "not signed")
    else:
        if not note.exists(): sys.exit("code object is not signed at all")
        sys.stdout.write(plistlib.dumps(plistlib.loads(note.read_bytes())["rights"]).decode())
