#!/bin/bash
# Can an IPA take a new name and icon, keep them through an update, and keep the app's data? Asked on a simulator, on a GitHub Mac.
set -uo pipefail
source "$(dirname "$0")/../tools/mac.sh"; source "$root/lab/ipa.sh"
cd "$root"; hand_ready
id=$(xcrun simctl list devices available -j | python3 -c '
import json, sys
all = [d for r in json.load(sys.stdin)["devices"].values() for d in r]
print(", ".join(sorted({d["name"] for d in all})), file=sys.stderr)
print(next(d["udid"] for d in reversed(all) if d["name"].startswith(sys.argv[1])))' "${1:-iPhone 17}")
xcrun simctl boot "$id"

echo "--- an unsigned IPA, as a cloud build would publish it"
build lab/TestApp.xcodeproj TestApp 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO MARKETING_VERSION=1.0 || exit 1
rm -rf "$out/plain"; mkdir -p "$out/plain/Payload"; cp -R build/TestApp/Build/Products/Release-iphoneos/TestApp.app "$out/plain/Payload/"
pack "$out/plain" "$out/TestApp.ipa"; ls -l "$out/TestApp.ipa"; before=$(shasum -a 256 <"$out/TestApp.ipa")
app=$(unpack "$out/TestApp.ipa" "$out/work"); ls "$app"
rename "$app" "My Tester"; new_icon "$app" lab/custom-icon.png; sign "$app" - ; echo "sign: exit $?"
codesign --verify --deep --strict --verbose=2 "$app"; plutil -p "$app/Info.plist" | grep -A8 -E 'CFBundleIcon|DisplayName'
pack "$out/work" "$out/changed.ipa"; [[ $before == $(shasum -a 256 <"$out/TestApp.ipa") ]] && say "the original IPA is untouched"

echo "--- the same changes on a simulator"
xcrun simctl bootstatus "$id" >/dev/null; say "simulator is on"
open -a Simulator --args -CurrentDeviceUDID "$id"
bundle=example.duoloader.testapp
photo() { xcrun simctl io "$id" screenshot "$out/$1.png" >/dev/null 2>&1; send "$out/$1.png" "$1" 1400; }
put() { # version, name for the picture, [changed]
	build lab/TestApp.xcodeproj TestApp 'generic/platform=iOS Simulator' MARKETING_VERSION="$1" || exit 1
	rm -rf "$out/sim"; mkdir "$out/sim"; cp -R build/TestApp/Build/Products/Release-iphonesimulator/TestApp.app "$out/sim/"
	if [[ ${3:-} == changed ]]; then rename "$out/sim/TestApp.app" "My Tester"; new_icon "$out/sim/TestApp.app" lab/custom-icon.png; sign "$out/sim/TestApp.app" -; fi
	xcrun simctl install "$id" "$out/sim/TestApp.app"; echo "install: exit $?"
	xcrun simctl launch "$id" $bundle; sleep 5; photo "$2-open"
	xcrun simctl terminate "$id" $bundle; sleep 3; photo "$2-home"
}
put 1.0 v1; put 2.0 v2-changed changed; put 3.0 v3-changed changed; put 4.0 v4-restored
xcrun simctl listapps "$id" | plutil -convert json -o - - | python3 -c 'import json, sys; print({k: v for k, v in json.load(sys.stdin)[sys.argv[1]].items() if "Path" not in k and "URL" not in k})' $bundle

echo "--- the home screen's next page, by dragging in the Simulator window"
screen simulator-window
read -r x y w h < <(hand tree Simulator | grep -m1 -E '^Window' | sed -E 's/.* (-?[0-9]+),(-?[0-9]+) ([0-9]+)x([0-9]+)$/\1 \2 \3 \4/')
hand drag $((x + w * 8 / 10)) $((y + h / 2)) $((x + w * 2 / 10)) $((y + h / 2)); sleep 3; photo next-page
say done
