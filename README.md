<p align="center"><img src="docs/images/icon.png" width="112" alt=""></p>
<h1 align="center">DuoLoader</h1>
<p align="center">Installs your own apps on your iPhone and iPad, keeps them up to date and renews their signing.</p>
<p align="center">
  <a href="https://github.com/DerekDefense/DuoLoader/releases/latest"><img src="https://img.shields.io/github/v/release/DerekDefense/DuoLoader" alt="Latest release"></a>
  <img src="https://img.shields.io/badge/macOS-26%2B-blue" alt="macOS 26 or later">
  <a href="LICENSE"><img src="https://img.shields.io/badge/licence-GPL--3.0-blue" alt="Licence: GPL-3.0"></a>
</p>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/window-dark.jpg">
  <img src="docs/images/window.jpg" alt="DuoLoader's window: an app with an update ready, and what each device has">
</picture>

DuoLoader is a Mac app that installs apps from GitHub or from an IPA file on your own devices, signed with your own Apple account. Set an app up once. After that, an update takes one click, and Xcode stays closed.

<sub>Screenshots show DuoLoader on macOS 27 with simulated devices.</sub>

## Features

- **One-click updates** from the menu bar, with the window closed. A device that isn't nearby gets the newest build when it's back.
- **Renews signing by itself.** Apps signed with a free Apple account stop opening after seven days. DuoLoader renews them in time, without changing the version.
- **From GitHub or a folder.** Stable releases, or prereleases too. For each app, choose to be told, to have the update ready, or to have it installed.
- **Your own name and icon** for an app, on the Home Screen too. They survive updates.
- **Updates itself.** DuoLoader tells you about its own new versions, and installs one when you click *Update*, if it is [signed by its maker](docs/security.md#who-signs).
- **Keeps your data.** If an update can't go on without erasing an app's data, DuoLoader stops and asks.
- **Your colour.** Six to choose from, each with a light and a dark side.
- **Private.** It connects only to GitHub, doesn't sign in, and never asks for your Apple password. See [Security and privacy](docs/security.md).

![An update in the menu bar](docs/images/menu.jpg)

## Project status

DuoLoader is tested automatically on macOS 27, through the real app, with simulated devices and a simulated Apple account. **It has not been verified with a physical iPhone or iPad or a real Apple account yet.** [Testing on devices](docs/testing.md) lists what is open. Reports are welcome.

## Requirements

- A Mac with macOS 26 or later. So far it has only been tested on macOS 27.
- [Xcode](https://apps.apple.com/app/xcode/id497799835), opened once, with your Apple account added under *Settings, Apple Accounts*. A free account is enough.
- An iPhone or iPad.

DuoLoader is for apps that you make or have permission to sign.

## Installation

1. Download `DuoLoader.zip` from the [latest release](https://github.com/DerekDefense/DuoLoader/releases/latest), open it, and drag DuoLoader to Applications.
2. Open DuoLoader. macOS blocks it, because it isn't notarised by Apple. Click **Done**, not *Move to Trash*.
3. Open *System Settings, Privacy & Security*, scroll down to *Security*, and click **Open Anyway** next to DuoLoader. macOS asks once more.

| Click **Done** | Click **Open Anyway** |
| --- | --- |
| ![macOS says that DuoLoader was not opened](docs/images/blocked.jpg) | ![Open Anyway in System Settings](docs/images/anyway.jpg) |

This is needed once. From version 1.2.0, DuoLoader [updates itself](docs/guide.md#updating-duoloader) when you click *Update*.

## Getting started

1. Connect your iPhone and iPad with a cable the first time. Unlock them and tap **Trust**. After that, Wi-Fi is enough.
2. Paste a GitHub link, or choose an IPA. Choose your devices and press **Install**.
3. If macOS asks for your Mac's password so that "codesign" can use your signing key, enter it and click **Always Allow**.
4. With a free account, allow your apps once on each device: *Settings, General, VPN & Device Management*, your name, **Trust**.

<img src="docs/images/ready.jpg" width="520" alt="Choosing which devices an app is installed on">

The [user guide](docs/guide.md) covers everything else. To try it with an app for game streaming, paste the link of [DuoLight](https://github.com/DerekDefense/DuoLight).

## Documentation

- [User guide](docs/guide.md)
- [Security and privacy](docs/security.md)
- [Testing on devices](docs/testing.md)
- [Development](docs/development.md) and [contributing](CONTRIBUTING.md)
- [Changelog](CHANGELOG.md)

## Relationship to Apple

DuoLoader is an independent project. It is not affiliated with or endorsed by Apple. Signing and installing are done by the tools in your copy of Xcode, under your own agreement with Apple. DuoLoader contains no code from other projects.

## Licence

DuoLoader is free software under the [GNU General Public License, version 3](LICENSE). It comes without any warranty.
