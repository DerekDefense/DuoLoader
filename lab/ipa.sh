# Changing and signing an IPA with Apple's own tools: source lab/ipa.sh
# The IPA given is never written to. Everything happens on an unpacked copy.
set -o pipefail
plist() { /usr/libexec/PlistBuddy -c "$2" "$1" 2>/dev/null; }

unpack() { # IPA, folder -> prints the .app inside
	rm -rf "$2"; mkdir -p "$2"; ditto -x -k "$1" "$2"; ls -d "$2"/Payload/*.app
}
pack() { # folder holding Payload, IPA
	rm -f "$2"; ditto -c -k --norsrc --keepParent "$1/Payload" "$2"
}
rename() { # app, name
	plist "$1/Info.plist" "Set :CFBundleDisplayName $2" || plist "$1/Info.plist" "Add :CFBundleDisplayName string $2"
	# A translated name would win over this one.
	find "$1" -maxdepth 2 -name InfoPlist.strings -exec plutil -remove CFBundleDisplayName {} \; >/dev/null 2>&1
	return 0
}
new_icon() { # app, square PNG
	# The app's own icon stays inside Assets.car, which also holds its other pictures. Info.plist is pointed at loose files instead.
	local app=$1 png=$2 key
	for size in "60x60@2x 120" "60x60@3x 180" "76x76@2x~ipad 152" "83.5x83.5@2x~ipad 167"; do
		sips -z ${size#* } ${size#* } "$png" --out "$app/CustomIcon${size% *}.png" >/dev/null
	done
	for key in CFBundleIcons CFBundleIcons~ipad CFBundleIconName; do plist "$app/Info.plist" "Delete :$key"; done
	for key in CFBundleIcons CFBundleIcons~ipad; do
		plist "$app/Info.plist" "Add :$key:CFBundlePrimaryIcon:CFBundleIconFiles array"
		plist "$app/Info.plist" "Add :$key:CFBundlePrimaryIcon:CFBundleIconFiles:0 string CustomIcon60x60"
	done
	plist "$app/Info.plist" "Add :CFBundleIcons~ipad:CFBundlePrimaryIcon:CFBundleIconFiles:1 string CustomIcon76x76"
	plist "$app/Info.plist" "Add :CFBundleIcons~ipad:CFBundlePrimaryIcon:CFBundleIconFiles:2 string CustomIcon83.5x83.5"
}
sign() { # app, identity, [entitlements]
	local app=$1 who=$2 rights=${3:-} inner
	# Inside first, then the app itself.
	find "$app" -depth \( -name '*.framework' -o -name '*.dylib' -o -name '*.appex' \) -print0 | while IFS= read -r -d '' inner; do
		codesign --force --sign "$who" --generate-entitlement-der "$inner" || return 1
	done
	codesign --force --sign "$who" ${rights:+--entitlements "$rights"} --generate-entitlement-der "$app"
}
