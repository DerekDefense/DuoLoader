# Changelog

## 1.3.1 (not released yet)

- Adding an app and looking for new builds also work when GitHub's hourly limit is used up, which often happens behind a VPN. DuoLoader then reads the public release page, as a browser does. It still needs no sign-in.
- The message that GitHub asked DuoLoader to wait says that a VPN can be the reason.

## 1.3.0 (26 December 2026)

- Security: releases are signed by their maker, with a key that isn't on GitHub. From this version on, DuoLoader installs only a new version of itself that has this signature, so control of the GitHub account isn't enough to change what is installed.
- New versions of DuoLight need the same signature.

## 1.2.0 (26 December 2026)

- DuoLoader updates itself. It looks for a new version once a day, shows it in the window, in the menu bar and as a notification, and installs it when you click *Update*.
- *Check for Updates*, in the DuoLoader menu and in *Settings*, looks at once.
- *Settings* also has a switch for prereleases of DuoLoader, and one to turn the daily look off.

## 1.1.0 (26 December 2026)

- Six colours to choose from, under *Settings*: Sunset, Blue, Violet, Mint, Graphite and Dusk. Each has a light and a dark side.
- The app's own icon is now Sunset. With another colour, the Dock shows its icon while DuoLoader is open.
- DuoLoader is now free software under the GNU General Public License, version 3.
- Releases are attested by GitHub, so that everyone can check where the file was built.

## 1.0.2 (25 December 2026)

- Security: an IPA with links that lead outside its app is refused before it is unpacked. Unpacking or changing it could have overwritten other files on the Mac.
- Fixed: the status of the selected app couldn't be read in the sidebar.

Please use this version instead of 1.0 and 1.0.1.

## 1.0.1 (25 December 2026)

- Security: releases no longer carry the debugging entitlement that Xcode adds, and use macOS's hardened runtime.
- Apple's limits on app identifiers and devices are retried every six hours instead of every hour.

## 1.0 (25 December 2026)

First release.
