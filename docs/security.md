# Security and privacy

## In short

- DuoLoader has no accounts, no analytics, no advertising and no update check for itself.
- It connects only to GitHub, and only for the repositories you add.
- It never asks for your Apple password. Signing and installing are done by Xcode's own tools.
- It has no special rights on your Mac.

DuoLoader is young, and few people have reviewed its code. The points under [What has not been verified](#what-has-not-been-verified) are open.

## Connections

| With whom | Purpose |
| --- | --- |
| `api.github.com` | the list of releases of the repositories you added |
| `github.com`, `objects.githubusercontent.com`, `release-assets.githubusercontent.com` | downloading an IPA |

Only encrypted connections to these four addresses are possible. A redirect to any other address is refused. DuoLoader sends no cookies and doesn't sign in. GitHub sees your network address and which repositories are asked for, as with a browser.

Xcode's tools connect to Apple to sign apps. DuoLoader starts them, but has no part in that connection.

## What is stored

Everything is in `~/Library/Application Support/DuoLoader`, which only your user account can read: the list of apps and devices, the IPAs, your icons, and Apple's provisioning profiles. Nothing leaves the Mac.

Outside that folder, DuoLoader changes one thing: to renew an app early, it moves Xcode's stored provisioning profile for that app aside, and puts it back if Xcode has no newer one.

Your signing key stays in the Mac's keychain, and `codesign` uses it after you allow that. DuoLoader never reads it. Names, e-mail addresses, team and device numbers are removed from the messages shown under *Details*.

## Files from others

- The original IPA is never changed. DuoLoader works on a copy.
- An IPA with links that lead outside its app is refused before it is unpacked.
- If GitHub gives a checksum for a file, the download has to match it.
- A file that contains another app than expected is not installed.

DuoLoader can't tell whether an app is trustworthy. An app that you install can do what iOS allows it to, so only add repositories you trust. This matters most with *Install it by itself*.

## The app itself

- DuoLoader isn't notarised by Apple, so macOS blocks it until you allow it.
- Releases use macOS's hardened runtime and carry no entitlements. The test stops if that ever changes.
- DuoLoader isn't sandboxed. An app that runs Xcode's tools can't be. It can read what your user account can read, within macOS's own protections.

## Verifying a release

Releases are built by GitHub from the public source. From the version after 1.0.2, [GitHub's CLI](https://cli.github.com) confirms that a file was built there:

```bash
gh attestation verify DuoLoader.zip --repo DerekDefense/DuoLoader
```

Version 1.0.2 was built in [run 51783343265](https://github.com/DerekDefense/DuoLoader/actions/runs/51783343265), whose log shows the same checksum:

```bash
shasum -a 256 DuoLoader.zip
# fdc1c08f1f4ab2483b42512e58be9c507c5a7e2d130e503440925825d990a0af
```

## What has not been verified

- Signing with a real Apple account and installing on physical devices.
- What Xcode's own tools send to Apple.

## Fixed issues

| Issue | Fixed in |
| --- | --- |
| The app carried the debugging entitlement that Xcode adds, and didn't use the hardened runtime | 1.0.1 |
| An IPA with links that lead outside its app could have overwritten other files on the Mac | 1.0.2 |

Please don't use versions before 1.0.2.

## Reporting a problem

Please open an [issue](https://github.com/DerekDefense/DuoLoader/issues). For a security problem, don't describe it in public: open an issue that only asks for a private contact.
