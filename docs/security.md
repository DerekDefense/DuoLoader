# Security and privacy

## In short

- DuoLoader has no accounts, no analytics and no advertising.
- It connects only to GitHub: for the repositories you add, and for its own new versions.
- It never installs a new version of itself without your yes, and only one that its maker has signed.
- It never asks for your Apple password. Signing and installing are done by Xcode's own tools.
- It has no special rights on your Mac.

DuoLoader is young, and few people have reviewed its code. The points under [What has not been verified](#what-has-not-been-verified) are open.

## Connections

| With whom | Purpose |
| --- | --- |
| `api.github.com` | the list of releases of the repositories you added, and once a day of DuoLoader itself, unless you turn that off |
| `github.com` | the public page of the same releases, if `api.github.com` refuses because its hourly limit is used up |
| `github.com`, `objects.githubusercontent.com`, `release-assets.githubusercontent.com` | downloading an IPA, or a new DuoLoader after you said yes |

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
- New versions of DuoLight have to be [signed by its maker](#who-signs).
- A file that contains another app than expected is not installed.

DuoLoader can't tell whether an app is trustworthy. An app that you install can do what iOS allows it to, so only add repositories you trust. This matters most with *Install it by itself*.

## The app itself

- DuoLoader isn't notarised by Apple, so macOS blocks it until you allow it.
- Releases use macOS's hardened runtime and carry no entitlements. The test stops if that ever changes.
- DuoLoader isn't sandboxed. An app that runs Xcode's tools can't be. It can read what your user account can read, within macOS's own protections.

## Updating itself

From version 1.2.0, DuoLoader can replace itself with a newer version after you click **Update**. The new one takes its place only if:

- it is [signed by DuoLoader's maker](#who-signs), with the version that was offered;
- it arrived complete and unchanged, down to the last bit;
- it is DuoLoader, and nothing in it was changed after it was built;
- it runs on your version of macOS.

If anything is wrong, the version you have stays as it is. A version without the right signature isn't offered. **Check for Updates** then says that it can't be trusted.

Version 1.2.0 doesn't check the maker's signature yet. It relies on the encrypted connection to GitHub and the checksum there.

## Who signs

GitHub builds every release from the public source, and proves that with a signature of its own. The release then stays hidden until its maker has signed it too, on their own Mac, with a key that has never been on GitHub. DuoLoader has the public half of that key built in, and accepts nothing else.

Someone who got into the GitHub account could still publish a file there. DuoLoader wouldn't install it, but a person could, by hand. So check a release that you download yourself.

The same key signs [DuoLight](https://github.com/DerekDefense/DuoLight) and [DuoShine](https://github.com/DerekDefense/DuoShine). DuoLoader installs new versions of DuoLight only with this signature. Other people's apps don't have one that DuoLoader could know.

## Verifying a release

This applies from version 1.3.0. Download `DuoLoader.zip`, `checksums.txt` and `checksums.txt.sig` from the release into one folder. In Terminal, in that folder:

```bash
echo 'DerekDefense ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIHJZagaoJl9LbKsp+0wJd/fQgw4AWiXMCn3V6ZIxzC58' >allowed
ssh-keygen -Y verify -f allowed -I DerekDefense -n duo-release -s checksums.txt.sig <checksums.txt
shasum -a 256 -c checksums.txt
```

The first answer has to be *Good "duo-release" signature for DerekDefense*, the second *DuoLoader.zip: OK*. The first line of `checksums.txt` has to name `DerekDefense/DuoLoader` and the version.

From version 1.1.0, [GitHub's CLI](https://cli.github.com) also confirms that a file was built by GitHub from this source:

```bash
gh attestation verify DuoLoader.zip --repo DerekDefense/DuoLoader
```

## What has not been verified

- Signing with a real Apple account and installing on physical devices.
- What Xcode's own tools send to Apple.

## Fixed issues

| Issue | Fixed in |
| --- | --- |
| The app carried the debugging entitlement that Xcode adds, and didn't use the hardened runtime | 1.0.1 |
| An IPA with links that lead outside its app could have overwritten other files on the Mac | 1.0.2 |
| An update was accepted from whoever could publish in this repository | 1.3.0 |

Please don't use versions before 1.0.2.

## Reporting a problem

Please open an [issue](https://github.com/DerekDefense/DuoLoader/issues). For a security problem, don't describe it in public: open an issue that only asks for a private contact.
