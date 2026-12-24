#!/bin/bash
# Puts Swift 6.4.4 for Linux in a cloud container (x86-64, about 4 GB). Run it once; it skips what is already there.
# With it, everything that doesn't draw on screen can be compiled and tested here in seconds: tools/swift test --package-path FOLDER
set -euo pipefail
D=${DUOLOADER_TOOLS:-$HOME/.duoloader}; mkdir -p "$D"; cd "$D"
if [[ ! -x swift/usr/bin/swiftc ]]; then # swift.org is blocked in Claude's container, Docker's registry isn't
	reg=https://registry-1.docker.io/v2/library/swift
	json() { python3 -Ic "import json, sys; d = json.load(sys.stdin); $1"; }
	auth="Authorization: Bearer $(curl -sSf 'https://auth.docker.io/token?service=registry.docker.io&scope=repository:library/swift:pull' | json 'print(d["token"])')"
	digest=$(curl -sSf -H "$auth" -H 'Accept: application/vnd.oci.image.index.v1+json' "$reg/manifests/6.4.4-noble" |
		json 'print([m["digest"] for m in d["manifests"] if m["platform"]["architecture"] == "amd64" and m["platform"]["os"] == "linux"][0])')
	layers=$(curl -sSf -H "$auth" -H 'Accept: application/vnd.oci.image.manifest.v1+json' "$reg/manifests/$digest" | json 'print(*(l["digest"] for l in d["layers"]))')
	mkdir -p blobs swift
	for l in $layers; do curl -sSfL -H "$auth" -o "blobs/${l#sha256:}" "$reg/blobs/$l" & done; wait
	for l in $layers; do
		echo "${l#sha256:}  blobs/${l#sha256:}" | sha256sum -c --quiet
		tar -xzf "blobs/${l#sha256:}" -C swift --exclude='dev/*'
	done
	rm -r blobs
fi
echo "ready"
