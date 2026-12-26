# Shared by everything that runs on a GitHub Mac: source tools/mac.sh
# What is found goes into the job's log, pictures included, because a log can be read from anywhere (tools/pictures).
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
out=${OUT:-$root/build/out}; mkdir -p "$out"
say() { echo "[${SECONDS}s] $*"; }

hand() { "$out/hand" "$@"; }
hand_ready() { [[ -x $out/hand ]] || swiftc -O -swift-version 5 "$root/tools/hand.swift" -o "$out/hand" 2>&1 | grep -A4 error:; hand can; }

desk() { # makes a GitHub Mac look like a person's: glass on, a real wallpaper, the largest sharp screen it can have
	echo "transparency reduced: $(defaults read com.apple.universalaccess reduceTransparency 2>&1 | tail -1)"
	defaults write com.apple.universalaccess reduceTransparency -bool false || sudo defaults write com.apple.universalaccess reduceTransparency -bool false
	hand screens
	for size in "1512 982 2" "1440 900 2" "1280 800 2" "1920 1080" "1680 1050" "1440 900" "1280 800"; do hand screen $size && break; done
	ls /System/Library/Desktop\ Pictures | head -40
	local picture=$(ls -d /System/Library/Desktop\ Pictures/*.{heic,madesktop,jpg} /System/Library/Desktop\ Pictures/.thumbnails/*.heic 2>/dev/null | head -1)
	echo "wallpaper: $picture"; osascript -e "tell application \"System Events\" to tell every desktop to set picture to \"$picture\""
	killall Dock SystemUIServer ControlCenter 2>/dev/null; sleep 4; hand can
}

send() { # file, name
	sips -s format jpeg -s formatOptions 75 -Z "${3:-1900}" "$1" --out "$out/$2.jpg" >/dev/null && base64 -i "$out/$2.jpg" | fold -w 400 | sed "s/^/PICTURE $2 /"
	say "picture $2"
}
file() { echo "$(shasum -a 256 "$1")"; base64 -i "$1" | fold -w 400 | sed "s/^/FILE $(basename "$1") /"; } # any other file
screen() { screencapture -x "$out/$1.png" && send "$out/$1.png" "$1"; }                        # the whole screen
window() { screencapture -x -o -l "$(hand window "$1")" "$out/$2.png" && send "$out/$2.png" "$2"; } # one app's front window

build() { # project, scheme, destination, more settings...
	local project=$1 scheme=$2 destination=$3; shift 3
	xcodebuild -project "$project" -scheme "$scheme" -configuration Release -destination "$destination" -derivedDataPath "$root/build/$scheme" "$@" build >"$out/$scheme.log" 2>&1
	local code=$?
	grep -E '(error|warning): |BUILD' "$out/$scheme.log" | grep -v appintents | sort -u | cut -c1-300 | head -60
	say "build $scheme for $destination: exit $code"
	return $code
}
