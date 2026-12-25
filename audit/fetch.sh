# Gets the app to check, for the scripts beside this one: fetch FILE. From a session's own result when RUN is set, so that it can be checked before it's published, and otherwise from the release called TAG.
fetch() {
	if [[ -n ${RUN:-} ]]; then
		local id; id=$(gh api "repos/$GITHUB_REPOSITORY/actions/runs/$RUN/artifacts" --jq '.artifacts[]|select(.name=="DuoLoader").id')
		gh api "repos/$GITHUB_REPOSITORY/actions/runs/$RUN" --jq '"from the session in run \(.id) of \(.head_sha), which ended in \(.conclusion)"'
		gh api "repos/$GITHUB_REPOSITORY/actions/artifacts/$id/zip" >"$1.outer"; unzip -p "$1.outer" DuoLoader.zip >"$1"; rm "$1.outer"
	else curl -sSfL -o "$1" "https://github.com/$GITHUB_REPOSITORY/releases/download/$TAG/DuoLoader.zip"; fi
	shasum -a 256 "$1"
}
