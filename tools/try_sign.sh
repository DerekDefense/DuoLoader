#!/bin/bash
# Goes through everything tools/sign does, with a stand-in for GitHub's command-line tool and a key of its own. On Linux and on a Mac.
#   try_sign.sh [BASH]     with another bash, such as macOS's 3.2
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
shell=${1:-/bin/bash} root=$PWD work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
wrong=0; check() { if eval "$2"; then echo "OK    $1"; else echo "WRONG $1"; echo "$said" | sed 's/^/      /'; wrong=$((wrong + 1)); fi; }
export HOME=$work/home PATH=$work/bin:$PATH SSH_ASKPASS=$work/bin/password SSH_ASKPASS_REQUIRE=force DISPLAY=:0; mkdir -p "$HOME" "$work"/{bin,release}
put() { cat >"$work/bin/$1"; chmod +x "$work/bin/$1"; }
put password <<<$'#!/bin/bash\ncat "$HOME/password"'
put pbcopy <<<$'#!/bin/bash\ncat >"$HOME/clipboard"'
put pbpaste <<<$'#!/bin/bash\ncat "$HOME/clipboard"'
# A release is a folder. `proof` names the source that every file with a proof was built from.
put gh <<E2
#!/bin/bash
cd "$work/release" || exit 1; echo "\$*" >>../asked
case "\$1 \$2" in
"auth status") ;;
"release view") [[ -f ../state ]] && cat ../state ;;
"release download") while [[ \$1 != --dir ]]; do shift; done; cp ./* "\$OLDPWD/" ;;
"attestation verify") shasum -a 256 <"\$OLDPWD/\$3" | grep -qxF "\$(cat "../proof-\$3" 2>/dev/null)" && [[ \$* == *"--source-digest \$(cat ../source) "* && \$* == *"--source-ref refs/heads/main"* && \$* == *"/.github/workflows/release.yml "* ]] ;;
"release upload") cp "\$OLDPWD/\$4" . ;;
"release edit") sed -i.old 's/^true/false/' ../state; echo "\$*" >../published ;;
*) exit 1 ;;
esac
E2
source=0123456789abcdef0123456789abcdef01234567
draft() { # name, version, prerelease: what GitHub's workflow leaves behind
	rm -rf "$work"/{release,published,proof-*}; mkdir "$work/release"; echo "true $3" >"$work/state"; echo $source >"$work/source"
	(cd "$work/release" && echo "the app $2" >app.zip && echo "the installer" >install.sh &&
		{ echo "# $1 $2"; echo "# made from $source"; shasum -a 256 app.zip install.sh; } >checksums.txt && for f in *; do shasum -a 256 <"$f" >"../proof-$f"; done)
}
sign() { said=$("$shell" "$HOME/DuoSign/sign" "$@" 2>&1 </dev/null); }
unsigned() { [[ ! -e $work/published && ! -e $work/release/checksums.txt.sig ]]; }

echo "a password" >"$HOME/password"; said=$("$shell" tools/sign setup 2>&1); key=$HOME/DuoSign/key
check "it makes a key, with a password, that only its owner can read" '! ssh-keygen -y -P "" -f "$key" >/dev/null 2>&1 && [[ $(ls -l "$key") == -rw-------* && $(ls -ld "$HOME/DuoSign") == drwx------* ]]'
check "it shows the public half and copies it" '[[ $said == *"$(cat "$key.pub")"* && $(cat "$HOME/clipboard") == "$(cat "$key.pub")" && $(cat "$key.pub") == "ssh-ed25519 "*" DerekDefense releases" ]]'
half=$(cat "$key.pub"); sign setup; check "asked again, it keeps the key" '[[ $said == *"There is a key already"* && $(cat "$key.pub") == "$half" ]]'
said=$(printf '\n' | "$shell" "$HOME/DuoSign/sign" backup 2>&1); check "the clipboard is empty after the copy was saved" '[[ ! -s $HOME/clipboard ]]'
cp "$key" "$work/saved"; rm -rf "$HOME/DuoSign"; cp "$work/saved" "$HOME/clipboard"; said=$(printf '\n' | "$shell" tools/sign restore 2>&1); check "a saved copy can be put back" '[[ $(cat "$key.pub") == "$half" ]]'

echo "DerekDefense $half" >"$work/allowed"
good() { ssh-keygen -Y verify -f "$work/allowed" -I DerekDefense -n duo-release -s "$work/release/checksums.txt.sig" <"$work/release/checksums.txt" >/dev/null 2>&1; }
draft DuoShine 1.2.0 false; sign DuoShine 1.2.0 0123456
check "it signs a draft and publishes it as the newest" 'good && [[ $(cat "$work/published") == "release edit v1.2.0 --repo DerekDefense/DuoShine --draft=false --latest" ]]'
sign DuoShine 1.2.0 0123456; check "one that is published already is left alone" '[[ $said == *"published already"* ]]'
draft DuoLoader 1.3.0 true; sign DuoLoader 1.3.0 0123456; check "a prerelease isn't made the newest" 'good && [[ $(cat "$work/published") == *"--draft=false" ]]'
draft DuoShine 1.2.0 false; sign DuoShine 1.2.0 abcdef0; check "another source than the one expected isn't signed" 'unsigned && [[ $said == *STOP*0123456*abcdef0* ]]'
draft DuoLight 1.2.0 false; sign DuoShine 1.2.0 0123456; check "nor another app" unsigned
draft DuoShine 1.2.0 false; echo changed >>"$work/release/app.zip"; sign DuoShine 1.2.0 0123456; check "nor a file that isn't the one in the list" unsigned
draft DuoShine 1.2.0 false; echo more >"$work/release/more.txt"; sign DuoShine 1.2.0 0123456; check "nor a file that isn't in the list" unsigned
draft DuoShine 1.2.0 false; rm "$work/proof-app.zip"; sign DuoShine 1.2.0 0123456; check "nor one without GitHub's proof" 'unsigned && [[ $said == *"no proof"*app.zip* ]]'
draft DuoShine 1.2.0 false; echo "wrong" >"$HOME/password"; sign DuoShine 1.2.0 0123456; check "nor with a wrong password" unsigned
rm "$work/state"; sign DuoShine 1.9.0 0123456; check "nor one that isn't there" 'unsigned && [[ $said == *"GitHub has no DuoShine 1.9.0"* ]]'
echo "$wrong wrong"; exit $((wrong > 0))
