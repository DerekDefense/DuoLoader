#!/bin/bash
# Says the same things to Apple's real tools as DuoLoader does. Without a device or an account they refuse, and how they refuse is what we want to know.
cd "$(dirname "$0")/.."; work=$(mktemp -d); app=$work/None.app; mkdir "$app"
ask() { echo; echo "=== $*"; "$@" 2>&1 | cut -c1-400 | tail -25; }
json() { echo "--- json"; head -c 1800 "$work/j" 2>/dev/null; rm -f "$work/j"; }
none=11111111-2222-3333-4444-555555555555
ask xcrun devicectl device info apps --device $none --bundle-id com.example.x --json-output "$work/j"; json
ask xcrun devicectl device info lockState --device $none --json-output "$work/j"; json
ask xcrun devicectl device install app --device $none "$app" --json-output "$work/j"; json
ask xcrun devicectl device uninstall app --device $none com.example.x --json-output "$work/j"; json
xcrun devicectl help device info apps | grep -iE -A3 -- '--(bundle|search|filter)'
xcrun devicectl help device info lockState | tail -20
sign() { ask xcodebuild -project tools/testapp/TestApp.xcodeproj -scheme TestApp -configuration Release -derivedDataPath "$work/built" -allowProvisioningUpdates -allowProvisioningDeviceRegistration \
	DEVELOPMENT_TEAM=ABCDE12345 CODE_SIGN_STYLE=Automatic PRODUCT_BUNDLE_IDENTIFIER=com.example.x "$@" build; }
sign -destination generic/platform=iOS
sign -destination platform=iOS,id=00008150-001122334455667A -destination-timeout 5
ask defaults export com.apple.dt.Xcode - ; ask security find-identity -v -p codesigning
echo; echo "=== messages inside CoreDevice"
find /Library/Developer/PrivateFrameworks/CoreDevice.framework /Applications/Xcode*.app/Contents/Developer/Library/PrivateFrameworks -maxdepth 6 -type f -perm +111 2>/dev/null | head -30 | while read -r f; do strings -a "$f"; done | grep -iE 'locked|unlock|paired|busy|preparing|developer mode|storage|free (developer|provision)' | sort -u | cut -c1-220 | head -90
echo; echo "=== a real download from GitHub, with DuoLoader's own code"
DUOLOADER_REAL_GITHUB=1 swift test --package-path Core --filter realGitHub 2>&1 | grep -E 'error|✘|✔|real:' | head
exit 0
# Last asked on 25 December 2026, with Xcode 27.1.
