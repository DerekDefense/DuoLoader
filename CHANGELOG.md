# Changelog

## 1.4.0 (28 December 2026)

- A button with two arrows in a circle looks for updates at once. Above the list, and in the menu bar's window, it looks for all apps and for DuoLoader itself. On an app's page, it looks for that app only, and shows when it was last checked. It is also there when you Control-click an app in the list.
- If GitHub couldn't be reached, the app's page says so.

## 1.3.2 (27 December 2026)

- Signs with the certificate that lasts longest, if Xcode has several. Before, it could go on using an old one, and renewing then didn't move the date.
- Each device's line says what ends on the date shown: Apple's permission for the app, or your signing certificate. DuoLoader can renew the first by itself. In the last month of a certificate, it says how to make a new one in Xcode, and changes to it by itself.
- Renewing isn't tried over and over any more when only a new certificate can move the date.
- An iPhone or iPad that wakes up is noticed within seconds of being needed. Before, an installation that began while the device slept could wait for minutes.
- Prereleases are shown with their full name, such as 1.3.0-beta.1, so that two of them can be told apart.

## 1.3.1 (26 December 2026)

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
