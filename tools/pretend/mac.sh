# Sets up a GitHub Mac with pretend devices, a pretend GitHub and a home-made certificate: source tools/pretend/mac.sh after tools/mac.sh
export PRETEND=$HOME/pretend; mkdir -p "$PRETEND/github"; touch "$PRETEND/log"      # or the pretend GitHub, which is root, makes it its own
pretend() { "$root/tools/pretend/pretend.py" "$@"; }

pretend_ready() {
	cd "$PRETEND"
	# A certificate to sign with. codesign, the keychain and the signatures are real.
	openssl req -x509 -newkey rsa:2048 -nodes -days 365 -keyout key.pem -out cert.pem -subj "/CN=Apple Development: Pat Example (ABCDE12345)/OU=TEAM123456" \
		-addext "keyUsage=critical,digitalSignature" -addext "extendedKeyUsage=critical,codeSigning" -addext "basicConstraints=critical,CA:false" 2>/dev/null
	openssl pkcs12 -export -legacy -inkey key.pem -in cert.pem -out both.p12 -passout pass:x 2>/dev/null || openssl pkcs12 -export -inkey key.pem -in cert.pem -out both.p12 -passout pass:x
	openssl x509 -in cert.pem -outform der -out cert.der
	security create-keychain -p x test.keychain; security unlock-keychain -p x test.keychain; security set-keychain-settings test.keychain
	security import both.p12 -k test.keychain -P x -A >/dev/null; security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k x test.keychain >/dev/null
	security list-keychains -d user -s test.keychain login.keychain
	sudo security add-trusted-cert -d -r trustRoot -p codeSign -k /Library/Keychains/System.keychain cert.pem
	# GitHub's names lead to this Mac.
	openssl req -x509 -newkey rsa:2048 -nodes -days 300 -keyout web-key.pem -out web.pem -subj "/CN=Pretend GitHub" -addext "extendedKeyUsage=serverAuth" \
		-addext "subjectAltName=DNS:github.com,DNS:api.github.com,DNS:release-assets.githubusercontent.com" 2>/dev/null
	sudo security add-trusted-cert -d -r trustRoot -p ssl -k /Library/Keychains/System.keychain web.pem
	printf '127.0.0.1 github.com api.github.com release-assets.githubusercontent.com\n' | sudo tee -a /etc/hosts >/dev/null; sudo dscacheutil -flushcache
	sudo python3 "$root/tools/pretend/github.py" "$PRETEND" >"$out/github.log" 2>&1 &
	sleep 2; curl -sS https://api.github.com/repos/none/none -o /dev/null -w 'pretend GitHub answers %{http_code}\n'
	ssh-keygen -q -t ed25519 -N "" -C "pretend releases" -f release-key
	security find-identity -v -p codesigning; cd "$root"
}

# Two small apps, built once by the real Xcode without signing, as a cloud build would be.
apps_ready() {
	build tools/testapp/TestApp.xcodeproj TestApp 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO PRODUCT_BUNDLE_IDENTIFIER=com.example.trailnotes || return 1
	cp -R build/TestApp/Build/Products/Release-iphoneos/TestApp.app "$out/trail.app"
	build tools/testapp/TestApp.xcodeproj TestApp 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO PRODUCT_BUNDLE_IDENTIFIER=com.example.pocketradio ASSETCATALOG_COMPILER_APPICON_NAME=AppIcon2 || return 1
	cp -R build/TestApp/Build/Products/Release-iphoneos/TestApp.app "$out/radio.app"; ls "$out/radio.app"
	mkdir "$out/radio.app/Extras"; echo hi >"$out/radio.app/Extras/text"; ln -s Extras/text "$out/radio.app/link"      # a harmless link, which has to keep working
}
ipa() { # trail or radio, name, version, file
	local work; work=$(mktemp -d); mkdir "$work/Payload"; cp -R "$out/$1.app" "$work/Payload/TestApp.app"
	plutil -replace CFBundleDisplayName -string "$2" "$work/Payload/TestApp.app/Info.plist"
	plutil -replace CFBundleShortVersionString -string "$3" "$work/Payload/TestApp.app/Info.plist"; plutil -replace CFBundleVersion -string "$3" "$work/Payload/TestApp.app/Info.plist"
	mkdir -p "$(dirname "$4")"; (cd "$work" && ditto -c -k --norsrc --keepParent Payload "$4.part" && mv "$4.part" "$4"); rm -rf "$work"
}
release() { # version, notes, [prerelease]
	local tag="$PRETEND/github/pat-example/trail-notes/v$1"; mkdir -p "$tag"
	printf "%b" "$2" >"$tag/notes.md"; [[ -n ${3:-} ]] && touch "$tag/prerelease"
	ipa trail "Trail Notes" "$1" "$tag/TrailNotes-$1.ipa"; say "GitHub now has $1"
}
newer() { # version, notes, [prerelease]: a newer DuoLoader, which is this one with another number, signed as a release is
	local tag="$PRETEND/github/DerekDefense/DuoLoader/v$1" work; work=$(mktemp -d); mkdir -p "$tag"; printf "%b" "$2" >"$tag/notes.md"; [[ -n ${3:-} ]] && touch "$tag/prerelease"
	cp -R "$root/build/DuoLoader/Build/Products/Release/DuoLoader.app" "$work/"; plutil -replace CFBundleShortVersionString -string "$1" "$work/DuoLoader.app/Contents/Info.plist"
	codesign --force --options runtime --sign - "$work/DuoLoader.app" 2>/dev/null; ditto -c -k --keepParent "$work/DuoLoader.app" "$tag/DuoLoader.zip"; rm -rf "$work"
	(cd "$tag" && { echo "# DerekDefense/DuoLoader $1"; echo "# made from here"; shasum -a 256 DuoLoader.zip; } >checksums.txt && ssh-keygen -q -Y sign -f "$PRETEND/release-key" -n duo-release checksums.txt); say "GitHub now has DuoLoader $1"
}
trusting() { # where to: this DuoLoader, except that it takes what is signed with the pretend key
	ditto "$root/build/DuoLoader/Build/Products/Release/DuoLoader.app" "$1"; plutil -replace DuoReleaseKey -string "$(cat "$PRETEND/release-key.pub")" "$1/Contents/Info.plist"
	codesign --force --options runtime --sign - "$1" 2>/dev/null
}
duoloader() { open --env PATH="$root/tools/pretend/bin:/usr/bin:/bin:/usr/sbin:/sbin" --env PRETEND="$PRETEND" "${1:-$root/build/DuoLoader/Build/Products/Release/DuoLoader.app}"; }
