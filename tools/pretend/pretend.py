#!/usr/bin/env python3
"""Pretend answers in place of Apple's tools. xcrun, xcodebuild, defaults, ioreg and xcode-select link here, and are found first when
their folder is at the front of PATH. Everything else DuoLoader runs is the real thing.

The folder in $PRETEND holds what they know: world.json, which a check can change at any moment, and log, what they were asked to do.
From a shell: pretend.py set iPad.near=false iPhone.locked=true account=out      pretend.py show"""
import datetime, fcntl, json, os, pathlib, plistlib, subprocess, sys, time, uuid

HERE = pathlib.Path(os.environ.get("PRETEND", "/tmp/pretend"))
TEAM = "TEAM123456"
WORLD = {
    "account": "in",            # in, out, agreement, none
    "free": True, "team": TEAM,
    "teams": 1,
    "macLocked": False,
    "days": 7,                  # how long a new profile lasts
    "used": 0,                  # how many of those days the next new profile has already used up
    "sticky": True,             # Xcode hands back a stored profile while it's still good
    "slow": 0,                  # seconds an install takes
    "stuck": 45,                # seconds until Apple's tool gives up on a device that was asleep when it was asked
    "certificates": ["cert"],   # the files with the certificates this Mac can sign with, the oldest first. Every new profile holds them all
    "registered": [],
    "devices": {
        "iPhone": {"name": "Pat’s iPhone Duo", "id": "11111111-2222-3333-4444-555555555555", "udid": "00008150-001122334455667A", "model": "iPhone Duo", "system": "27.1",
                   "near": True, "asleep": False, "locked": False, "developer": True, "paired": True, "vanish": "", "apps": {}, "others": 0},
        "iPad": {"name": "Pat’s iPad", "id": "11111111-2222-3333-4444-666666666666", "udid": "00008150-001122334455668B", "model": "iPad Pro 13-inch (M5)", "system": "27.1",
                 "near": True, "asleep": False, "locked": False, "developer": True, "paired": True, "vanish": "", "apps": {}, "others": 0}},
}


class World:
    """world.json, held while it's being read and changed, because two devices can be asked at once."""
    def __enter__(self):
        HERE.mkdir(parents=True, exist_ok=True)
        self.lock = open(HERE / "lock", "w"); fcntl.flock(self.lock, fcntl.LOCK_EX)
        file = HERE / "world.json"
        self.now = json.loads(file.read_text()) if file.exists() else json.loads(json.dumps(WORLD))
        return self.now
    def __exit__(self, *_):
        file = HERE / "world.json"; new = HERE / "world.new"
        new.write_text(json.dumps(self.now, indent=1, ensure_ascii=False)); new.replace(file)
        self.lock.close()


def log(text):
    with open(HERE / "log", "a") as file: file.write(text + "\n")


def after(words, flag, otherwise=None):
    return words[words.index(flag) + 1] if flag in words else otherwise


def app_info(path):
    return plistlib.loads((pathlib.Path(path) / "Info.plist").read_bytes())


def rights_of(path):
    out = subprocess.run(["codesign", "-d", "--entitlements", "-", "--xml", str(path)], capture_output=True).stdout
    return plistlib.loads(out) if out.strip() else {}


def profile_of(path):
    data = (pathlib.Path(path) / "embedded.mobileprovision").read_bytes()
    return plistlib.loads(data[data.index(b"<?xml"):data.index(b"</plist>") + 8])


def signer_of(path):
    """Which certificate signed it. Only the stand-in for codesign on Linux writes that down in a place that is easy to read."""
    note = pathlib.Path(path) / "signature.plist"
    return plistlib.loads(note.read_bytes())["by"] if note.exists() else ""


def devicectl(words):
    out = after(words, "--json-output")
    def answer(result):
        if out: pathlib.Path(out).write_text(json.dumps({"info": {"outcome": "success"}, "result": result}))
        return 0
    def refuse(short, reason):
        if out: pathlib.Path(out).write_text(json.dumps({"info": {"outcome": "failed"}, "error": {"code": 3002, "domain": "com.apple.dt.CoreDeviceError", "userInfo": {"NSLocalizedDescription": {"string": short}, "NSUnderlyingError": {"error": {"userInfo": {"NSLocalizedFailureReason": {"string": reason}}}}}}}))
        print(f"ERROR: {short} (com.apple.dt.CoreDeviceError error 3002 (0xBBA))", file=sys.stderr)
        return 1
    gone = lambda: refuse("The device disconnected immediately after connecting.", "The network connection was lost.")

    if words[:2] == ["list", "devices"]:
        with World() as world:
            return answer({"devices": [{"identifier": d["id"], "hardwareProperties": {"platform": "iOS", "reality": "physical", "udid": d["udid"], "marketingName": d["model"], "deviceType": kind},
                "deviceProperties": {"name": d["name"], "osVersionNumber": d["system"], "developerModeStatus": "enabled" if d["developer"] else "disabled"},
                "connectionProperties": {"pairingState": "paired" if d["paired"] else "unpaired", "transportType": "localNetwork", "tunnelState": "disconnected" if d["near"] else "unavailable"}}
                for kind, d in world["devices"].items()]})
    who = after(words, "--device")
    with World() as world:
        kind = next(k for k, d in world["devices"].items() if who in (d["id"], d["udid"], d["name"]))
        device = json.loads(json.dumps(world["devices"][kind])); slow, stuck = world["slow"], world["stuck"]
    if not device["near"]: return gone()
    # Still listed, but it doesn't answer, and waking it doesn't help a question that began before.
    if device["asleep"]: log(f"{kind}: asked while asleep"); time.sleep(stuck); return refuse("The operation couldn’t be completed.", "Timed out waiting for the device to connect.")
    if words[:3] == ["device", "info", "lockState"]: return answer({"passcodeRequired": device["locked"], "unlockedSinceBoot": True})
    if words[:3] == ["device", "info", "apps"]:
        only = after(words, "--bundle-id")
        return answer({"apps": [{k: v for k, v in a.items() if k in ("bundleIdentifier", "name", "version", "bundleVersion", "url")} for i, a in device["apps"].items() if only in (None, i)]})
    if words[:3] == ["device", "uninstall", "app"]:
        with World() as world: world["devices"][kind]["apps"].pop(words[-1] if "--json-output" != words[-2] else words[5], None)
        log(f"{kind}: ERASED {words}")
        return answer({})
    assert words[:3] == ["device", "install", "app"], words
    path = words[5]
    if device["locked"]: return refuse("Unable to install the app.", "The device could not be, unlocked. kAMDMobileImageMounterDeviceLocked: The device is locked.")
    if subprocess.run(["codesign", "--verify", "--deep", "--strict", path], capture_output=True).returncode: return refuse("Failed to install the app on the device.", "ApplicationVerificationFailed: the signature is invalid")
    info, rights, profile = app_info(path), rights_of(path), profile_of(path)
    bundle, mine = info["CFBundleIdentifier"], rights["application-identifier"]
    if device["udid"] not in profile["ProvisionedDevices"]: return refuse("Failed to install the app on the device.", "This provisioning profile cannot be installed on this device.")
    old = device["apps"].get(bundle)
    if old and old["signedAs"] != mine:
        return refuse("Failed to install the app on the device.", f"MismatchedApplicationIdentifierEntitlement: Upgrade's application-identifier entitlement string ({mine}) does not match installed application's application-identifier string ({old['signedAs']}); rejecting upgrade.")
    if not old and len(device["apps"]) + device["others"] >= 3:
        return refuse("Failed to install the app on the device.", "This device has reached the maximum number of installed apps using a free developer profile.")
    if device["vanish"] == "before": time.sleep(1); set_world([f"{kind}.near=false", f"{kind}.vanish="]); return gone()
    time.sleep(slow)
    version, number = info.get("CFBundleShortVersionString", "?"), info["CFBundleVersion"]
    with World() as world:
        apps = world["devices"][kind]["apps"]
        apps[bundle] = {"bundleIdentifier": bundle, "name": info.get("CFBundleDisplayName") or info.get("CFBundleName", "?"), "version": version, "bundleVersion": number,
                        "url": f"file:///private/var/containers/Bundle/Application/{str(uuid.uuid4()).upper()}/App.app/", "signedAs": mine,
                        "icon": info.get("CFBundleIcons", {}).get("CFBundlePrimaryIcon", {}).get("CFBundleIconFiles", []),
                        "until": profile["ExpirationDate"].isoformat(), "by": signer_of(path), "data": old["data"] if old else str(uuid.uuid4())[:8], "installs": (old["installs"] if old else 0) + 1}
        log(f"{kind}: installed {bundle} {version} ({number}) as {apps[bundle]['name']}, data {apps[bundle]['data']}, until {apps[bundle]['until']}")
    if device["vanish"] == "after": set_world([f"{kind}.near=false", f"{kind}.vanish="]); return gone()
    print("App installed:")
    return answer({"installedApplications": [{"bundleID": bundle}]})


def xcodebuild(words):
    setting = lambda name: next((w.split("=", 1)[1] for w in words if w.startswith(name + "=")), None)
    if "-allowProvisioningUpdates" not in words: os.execv("/usr/bin/xcodebuild", ["xcodebuild"] + words)
    bundle, team = setting("PRODUCT_BUNDLE_IDENTIFIER"), setting("DEVELOPMENT_TEAM")
    with World() as world:
        w = json.loads(json.dumps(world))
        target = after(words, "-destination")
        for d in world["devices"].values():
            if f"id={d['udid']}" in target and d["udid"] not in world["registered"]: world["registered"].append(d["udid"]); w["registered"] = world["registered"]
        world["used"] = 0 if w["account"] == "in" and world.get("again", 0) <= 0 else world["used"]; world["again"] = world.get("again", 0) - 1
    log(f"Mac: Xcode was asked for a profile for {bundle} ({target})")
    def fail(text): print(f"/x/Blank.xcodeproj: error: {text} (in target 'Blank' from project 'Blank')\n** BUILD FAILED **"); return 65
    if w["macLocked"] or w["account"] == "out": return fail("No Accounts: Add a new account in Accounts settings.")
    if w["account"] == "agreement": return fail("Unable to process request - PLA Update available: You currently don't have access to this membership resource. To resolve this issue, agree to the latest Program License Agreement in your developer account.")
    if not w["registered"]: return fail("Your team has no devices from which to generate a provisioning profile.")
    given = plistlib.loads(pathlib.Path(setting("CODE_SIGN_ENTITLEMENTS")).read_bytes()) if setting("CODE_SIGN_ENTITLEMENTS") else {}
    if w["free"] and "aps-environment" in given: return fail('Cannot create a iOS App Development provisioning profile for "x". Personal development teams, including "Pat Example", do not support the Push Notifications capability.')
    app = pathlib.Path(after(words, "-derivedDataPath")) / "Build/Products/Release-iphoneos/Blank.app"
    if sys.platform == "darwin":
        code = subprocess.run(["/usr/bin/xcodebuild"] + [x for x in words if x not in ("-allowProvisioningUpdates", "-allowProvisioningDeviceRegistration") and not x.startswith(("DEVELOPMENT_TEAM", "platform=iOS", "generic/platform", "CODE_SIGN_ENT"))
                               and x != "-destination"] + ["-destination", "generic/platform=iOS", "CODE_SIGNING_ALLOWED=NO"]).returncode
        if code: return code
    else:
        app.mkdir(parents=True); (app / "Info.plist").write_bytes(plistlib.dumps({"CFBundleIdentifier": bundle})); (app / "Blank").write_text("blank")
    store = pathlib.Path.home() / "Library/Developer/Xcode/UserData/Provisioning Profiles"; store.mkdir(parents=True, exist_ok=True)
    now = datetime.datetime.now(datetime.timezone.utc).replace(microsecond=0, tzinfo=None)
    if not w["certificates"]:       # the old one is over, so Xcode makes another
        subprocess.run(["openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-days", "365", "-keyout", HERE / "made.key", "-out", HERE / "made.pem", "-subj", f"/CN=Apple Development: Pat Example/OU={team}"], check=True, capture_output=True)
        subprocess.run(["openssl", "x509", "-in", HERE / "made.pem", "-outform", "der", "-out", HERE / "made.der"], check=True)
        with World() as world: world["certificates"] = w["certificates"] = ["made"]
        log("Mac: Xcode made a new certificate")
    kept = None
    for file in store.glob("*.mobileprovision"):
        data = file.read_bytes(); body = plistlib.loads(data[data.index(b"<?xml"):data.index(b"</plist>") + 8])
        if w["sticky"] and body["Entitlements"]["application-identifier"] == f"{team}.{bundle}" and body["ExpirationDate"] > now and set(w["registered"]) <= set(body["ProvisionedDevices"]) \
                and any((HERE / f"{name}.der").read_bytes() in body["DeveloperCertificates"] for name in w["certificates"]): kept = file
    rights = {**{k: json.loads(json.dumps(v).replace("$(AppIdentifierPrefix)", team + ".")) for k, v in given.items()}, "application-identifier": f"{team}.{bundle}", "com.apple.developer.team-identifier": team, "get-task-allow": True}
    if not kept:
        body = {"UUID": str(uuid.uuid4()), "TeamIdentifier": [team], "CreationDate": now - datetime.timedelta(days=w["used"]), "ExpirationDate": now + datetime.timedelta(days=w["days"] - w["used"]), "Entitlements": rights,
                "ProvisionedDevices": w["registered"], "DeveloperCertificates": [(HERE / f"{name}.der").read_bytes() for name in w["certificates"]]}
        (HERE / "body.plist").write_bytes(plistlib.dumps(body)); kept = store / f"{body['UUID']}.mobileprovision"
        subprocess.run(["openssl", "smime", "-sign", "-nodetach", "-binary", "-outform", "der", "-signer", HERE / "cert.pem", "-inkey", HERE / "key.pem", "-in", HERE / "body.plist", "-out", kept], check=True)
        log(f"Mac: new profile for {bundle}, until {body['ExpirationDate'].isoformat()}")
    (app / "embedded.mobileprovision").write_bytes(kept.read_bytes())
    (HERE / "rights.plist").write_bytes(plistlib.dumps(rights))
    who = subprocess.run(["shasum", HERE / f"{w['certificates'][0]}.der"], capture_output=True, text=True).stdout.split()[0].upper()
    return subprocess.run(["codesign", "--force", "--sign", who, "--entitlements", HERE / "rights.plist", "--generate-entitlement-der", app]).returncode


def set_world(changes):
    with World() as world:
        for change in changes:
            path, value = change.split("=", 1); spot = world
            *way, last = (["devices"] + path.split(".") if path.split(".")[0] in world["devices"] else path.split("."))
            for step in way: spot = spot[step]
            try: spot[last] = json.loads(value)
            except ValueError: spot[last] = value


def main():
    name, words = pathlib.Path(sys.argv[0]).name, sys.argv[1:]
    if name == "xcrun":
        if words[:1] != ["devicectl"]: os.execv("/usr/bin/xcrun", ["xcrun"] + words)
        return devicectl(words[1:])
    if name == "xcodebuild": return xcodebuild(words)
    if name == "xcode-select": print("/Applications/Xcode.app/Contents/Developer"); return 0
    if name == "ioreg":
        with World() as world: print(plistlib.dumps({"IOConsoleLocked": world["macLocked"]}).decode())
        return 0
    if name == "defaults":
        if words[:2] != ["export", "com.apple.dt.Xcode"]: os.execv("/usr/bin/defaults", ["defaults"] + words)
        with World() as world:
            teams = [{"teamID": world["team"], "teamName": "Pat Example (Personal Team)" if world["free"] else "Pat Example", "isFreeProvisioningTeam": world["free"]}]
            if world["teams"] > 1: teams.append({"teamID": "OTHER67890", "teamName": "Example Company", "isFreeProvisioningTeam": False})
            sys.stdout.write(plistlib.dumps({"IDEProvisioningTeamByIdentifier": {"A": [] if world["account"] == "none" else teams}}).decode())
        return 0
    if words[:1] == ["set"]: set_world(words[1:]); return 0
    if words[:1] == ["show"]:
        with World() as world:
            for kind, d in world["devices"].items():
                print(f"{kind}: {'near' if d['near'] else 'away'}")
                for a in d["apps"].values(): print(f"  {a['name']} {a['version']} ({a['bundleVersion']}), data {a['data']}, installed {a['installs']} times, until {a['until']}, icon {a['icon']}")
        return 0
    print(__doc__); return 1


sys.exit(main())
