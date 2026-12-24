# Shared by everything that runs on a GitHub Mac: source tools/mac.sh
# What is found goes into the job's log, pictures included, because a log can be read from anywhere (tools/pictures).
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
out=${OUT:-$root/build/out}; mkdir -p "$out"
say() { echo "[${SECONDS}s] $*"; }

hand() { "$out/hand" "$@"; }
hand_ready() { [[ -x $out/hand ]] || swiftc -O -swift-version 5 "$root/tools/hand.swift" -o "$out/hand" 2>&1 | grep -A4 error:; hand can; }

send() { # file, name
	sips -s format jpeg -s formatOptions 75 -Z "${3:-1900}" "$1" --out "$out/$2.jpg" >/dev/null && base64 -i "$out/$2.jpg" | fold -w 400 | sed "s/^/PICTURE $2 /"
	say "picture $2"
}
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
