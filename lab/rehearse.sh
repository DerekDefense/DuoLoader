#!/bin/bash
# Runs my-mac from start to finish on a GitHub Mac, so the owner doesn't meet its silly mistakes.
# Real: building, changing, signing with a home-made certificate, the background job. Pretend: the Apple account, Apple's servers, the devices.
set -uo pipefail
source "$(dirname "$0")/../tools/mac.sh"; cd "$root"
fake=$out/fake; rm -rf "$fake"; mkdir -p "$fake/bin"; export FAKE=$fake
openssl req -x509 -newkey rsa:2048 -nodes -days 30 -keyout "$fake/key.pem" -out "$fake/cert.pem" -subj "/CN=Apple Development: Pat Example (ABCDE12345)/OU=TEAM123456" \
	-addext "keyUsage=critical,digitalSignature" -addext "extendedKeyUsage=critical,codeSigning" -addext "basicConstraints=critical,CA:false" 2>/dev/null
openssl pkcs12 -export -legacy -inkey "$fake/key.pem" -in "$fake/cert.pem" -out "$fake/both.p12" -passout pass:x 2>/dev/null || openssl pkcs12 -export -inkey "$fake/key.pem" -in "$fake/cert.pem" -out "$fake/both.p12" -passout pass:x
openssl x509 -in "$fake/cert.pem" -outform der -out "$fake/cert.der"
security create-keychain -p x "$fake/test.keychain"; security unlock-keychain -p x "$fake/test.keychain"; security set-keychain-settings "$fake/test.keychain"
security import "$fake/both.p12" -k "$fake/test.keychain" -P x -A; security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k x "$fake/test.keychain" >/dev/null
security list-keychains -d user -s "$fake/test.keychain" login.keychain
sudo security add-trusted-cert -d -r trustRoot -p codeSign -k /Library/Keychains/System.keychain "$fake/cert.pem"; security find-identity -v -p codesigning

cat >"$fake/bin/defaults" <<'F'
#!/bin/bash
[[ $* == "export com.apple.dt.Xcode -" ]] || exec /usr/bin/defaults "$@"
echo '<?xml version="1.0"?><plist version="1.0"><dict><key>IDEProvisioningTeamByIdentifier</key><dict><key>A</key><array><dict><key>teamID</key><string>TEAM123456</string><key>teamName</key><string>Pat Example (Personal Team)</string><key>isFreeProvisioningTeam</key><true/></dict></array></dict></dict></plist>'
F
cat >"$fake/bin/xcrun" <<'F'
#!/bin/bash
[[ $1 == devicectl ]] || exec /usr/bin/xcrun "$@"
if [[ $2 == list ]]; then
	cat >"${@: -1}" <<'J'
{"result":{"devices":[
{"identifier":"11111111-2222-3333-4444-555555555555","hardwareProperties":{"platform":"iOS","reality":"physical","udid":"00008150-001122334455667A","marketingName":"iPhone Duo"},"deviceProperties":{"name":"Pat’s Duo","osVersionNumber":"27.1","developerModeStatus":"enabled"},"connectionProperties":{"transportType":"localNetwork","tunnelState":"connected"}},
{"identifier":"11111111-2222-3333-4444-666666666666","hardwareProperties":{"platform":"iOS","reality":"physical","udid":"00008150-001122334455668B","marketingName":"iPad Pro 13-inch (M5)"},"deviceProperties":{"name":"Pat’s iPad","osVersionNumber":"27.1","developerModeStatus":"enabled"},"connectionProperties":{"transportType":"wired","tunnelState":"disconnected"}}]}}
J
elif [[ $3 == install ]]; then
	app=${@: -1}; /usr/bin/codesign --verify --deep --strict "$app" || exit 1
	echo "$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$app/Info.plist") $(/usr/libexec/PlistBuddy -c 'Print CFBundleDisplayName' "$app/Info.plist") $(/usr/bin/codesign -d --entitlements - --xml "$app" 2>/dev/null | plutil -convert json -o - -)" >>"$FAKE/installed"
	[[ -e $FAKE/refused ]] || { touch "$FAKE/refused"; echo "ERROR: The device Pat’s Duo (00008150-001122334455667A) is locked. pat@example.com" >&2; exit 1; }
fi
F
cat >"$fake/bin/xcodebuild" <<'F'
#!/bin/bash
[[ $* == *-allowProvisioningUpdates* ]] || exec /usr/bin/xcodebuild "$@"
for word in "$@"; do case $word in PRODUCT_BUNDLE_IDENTIFIER=*) bundle=${word#*=};; esac; done
where=$(sed -E 's/.*-derivedDataPath ([^ ]+).*/\1/' <<<"$*")
/usr/bin/xcodebuild -project "$(sed -E 's/.*-project ([^ ]+).*/\1/' <<<"$*")" -scheme Blank -configuration Release -destination generic/platform=iOS -derivedDataPath "$where" CODE_SIGNING_ALLOWED=NO PRODUCT_BUNDLE_IDENTIFIER="$bundle" build || exit
app=$where/Build/Products/Release-iphoneos/Blank.app; store="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"; mkdir -p "$store"
/usr/bin/python3 - "$bundle" "$FAKE" "$store" <<'P'
import datetime, pathlib, plistlib, subprocess, sys, uuid
bundle, fake, store = sys.argv[1:]
now = datetime.datetime.utcnow().replace(microsecond=0)
if any(f.stat().st_size and bundle.encode() in f.read_bytes() for f in pathlib.Path(store).glob("*")):   # like Xcode, keep one that is still good
    sys.exit()
rights = {"application-identifier": "TEAM123456." + bundle, "com.apple.developer.team-identifier": "TEAM123456", "get-task-allow": True}
body = {"UUID": str(uuid.uuid4()), "CreationDate": now, "ExpirationDate": now + datetime.timedelta(days=7), "Entitlements": rights, "ProvisionedDevices": ["00008150-001122334455667A", "00008150-001122334455668B"], "DeveloperCertificates": [pathlib.Path(fake, "cert.der").read_bytes()]}
pathlib.Path(fake, "rights.plist").write_bytes(plistlib.dumps(rights)); pathlib.Path(fake, "body.plist").write_bytes(plistlib.dumps(body))
subprocess.run(["openssl", "smime", "-sign", "-nodetach", "-binary", "-outform", "der", "-signer", fake + "/cert.pem", "-inkey", fake + "/key.pem", "-in", fake + "/body.plist", "-out", f"{store}/{body['UUID']}.mobileprovision"], check=True)
P
cp "$store"/*.mobileprovision "$app/embedded.mobileprovision"; codesign --force --sign "Apple Development: Pat Example (ABCDE12345)" --entitlements "$FAKE/rights.plist" --generate-entitlement-der "$app"
F
chmod +x "$fake/bin/"*
export PATH="$fake/bin:$PATH"
# launchd starts jobs without this PATH, so hand it over. Locking the Mac can't be rehearsed: it gives up waiting and says so.
sed -i '' -e 's/time.time() - start < 600/time.time() - start < 5/' -e 's/"RunAtLoad": True,/"RunAtLoad": True, "EnvironmentVariables": dict(os.environ),/' lab/my-mac
#   start, both devices, retry the refused install, opened, trust, passwords, icon, version, unplugged, still there, passwords, remove
printf '%s\n' "" "1 2" t "" y 1 y y "" y 2 y | /usr/bin/python3 lab/my-mac; echo "exit $?"
echo "--- installed"; cat "$fake/installed"
echo "--- the report"; cat ~/Desktop/DuoLoader-test.txt; cat ~/Library/Caches/DuoLoader-test/agent.log ~/Library/Caches/DuoLoader-test/trouble.txt 2>/dev/null | tail -30
grep -nE 'Pat|TEAM123|0000815|11111111|example\.com' ~/Desktop/DuoLoader-test.txt && echo "PRIVATE DETAILS LEFT IN THE REPORT" || echo "nothing private in the report"
ls ~/Library/LaunchAgents | grep duoloader && echo "BACKGROUND JOB LEFT BEHIND"; true
