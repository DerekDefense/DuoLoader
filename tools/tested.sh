#!/bin/bash
# Prints the number of the newest Session run that tested exactly this source and still has its app, or nothing. So a release
# doesn't need a Mac again. Only runs of this repository count: a fork's pull request can upload files of the same name.
set -uo pipefail
cd "$(dirname "$0")/.."
: "${GITHUB_REPOSITORY:=DerekDefense/DuoLoader}"
gh api "repos/$GITHUB_REPOSITORY/actions/artifacts?name=DuoLoader&per_page=20" \
	-q '.artifacts[] | select(.expired | not) | .workflow_run | select(.head_repository_id == .repository_id) | "\(.id) \(.head_sha)"' |
while read -r run commit; do
	[[ $(gh api "repos/$GITHUB_REPOSITORY/actions/runs/$run" -q '"\(.path) \(.event) \(.conclusion)"') =~ ^\.github/workflows/session\.yml\ (push|workflow_dispatch)\ success$ ]] || continue
	{ git cat-file -e "$commit" 2>/dev/null || git fetch -q origin "$commit"; } && git diff --quiet "$commit" HEAD -- App Core DuoLoader.xcodeproj App-Info.plist && { echo "$run"; break; }
done
exit 0 # nothing found is an answer too
