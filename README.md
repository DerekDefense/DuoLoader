# DuoLoader

Puts your own apps on your iPhone and iPad, and keeps them up to date and opening.

Set an app up once. After that, an update takes one click, and Xcode stays closed.

![DuoLoader's window](docs/window.jpg)

## From the download to your first update

You need a Mac with macOS 26 or later and [Xcode](https://apps.apple.com/app/xcode/id497799835), opened once, with your Apple account added in Xcode's Settings, under Apple Accounts. A free account is fine.

1. **Download** `DuoLoader.zip` from [Releases](https://github.com/derekdefense/duoloader/releases), open it, and drag DuoLoader to Applications.
2. **Open it.** macOS says “DuoLoader” Not Opened, because it isn't notarised by Apple. Click **Done**, not Move to Trash, which is the blue button. Open System Settings, then Privacy & Security, scroll down to Security, and click **Open Anyway** next to DuoLoader. macOS asks once more: click Open Anyway again. You do this once for each version.

   ![What macOS says](docs/blocked.jpg) ![Open Anyway in System Settings](docs/anyway.jpg)
3. **Connect your iPhone and iPad** with a cable the first time. Unlock them and tap Trust. After that, Wi-Fi is enough.
4. **Paste a GitHub link**, or choose an IPA, and press Install.

   ![Choosing where an app goes](docs/ready.jpg)

5. macOS may ask for **your Mac's password** so that “codesign” can use your signing key. It's macOS asking, not DuoLoader. Click **Always Allow**, or it asks every time.
6. With a free account, **trust yourself once** on each device: Settings, General, VPN & Device Management, your name, Trust. DuoLoader reminds you.

When a newer build appears, the icon in the menu bar fills in. Click it, and click Update. The window can stay closed.

![An update in the menu bar](docs/menu.jpg)

A device that isn't nearby gets the newest build when it's back. Nothing more to click.

[TRY-IT.md](TRY-IT.md) is a 15-minute tour with your own devices.

## What it does

- **Updates.** For each app: be told, have it ready for one click, or have it done. Stable releases, or prereleases too. From GitHub, or from a folder.
- **Renews signing by itself.** A free account's apps stop opening after seven days. DuoLoader starts renewing halfway, without changing the version, so a device can be away for days. A newer build that can't go on doesn't get in the way of that. You can choose to be reminded instead.
- **Your own name and icon** for an app, on the Home Screen too. It survives updates, and you can go back to the original.
- **Keeps your data.** If an update can't go on without erasing it, DuoLoader stops and asks, for that app on that device.

DuoLoader is for apps you make, or have permission to sign.

## Design choices you might question

- **One sentence and at most one main button for each app.** There's no table of apps and devices. The sentence is whatever matters most now: something that needs you, then an update, then what's under way, then what's waiting. When all is well it says “Up to date”. Each device has its own line on the app's page.
- **It remembers what each device should have, not a list of jobs.** A device that missed three builds gets the newest one, once, even if DuoLoader was quit meanwhile.
- **The newest build is fetched but not installed** unless you choose otherwise, because installing closes the app if you're using it.
- **If you delete an app from a device, or put another build on with Xcode, DuoLoader leaves it alone** and offers to put it back.
- **A build with an older version number is never offered**, even if it's published later. Under the menu at the top right you can choose any version yourself.
- **It checks inside every file.** If a newer file turns out to be another app, it isn't installed.
- **It isn't sandboxed.** An app that runs Xcode's tools can't be.

## Privacy

DuoLoader connects only to GitHub, only for the repositories you chose, and doesn't sign in. It refuses redirects to anyone else. Signing and installing are done by Xcode's own tools, which talk to Apple. DuoLoader never asks for your Apple password. Everything it keeps is in `~/Library/Application Support/DuoLoader`.

## What has and hasn't been seen to work

**Seen on a GitHub Mac with macOS 27, using the real app with pretend devices, a pretend account and a pretend GitHub.** Xcode's builds, `codesign`, the signatures and the apps were real.

- Adding an app from a link, a file and by dropping it, choosing between several files, and installing on both devices.
- A name and icon, kept through an update.
- Updating from the menu bar with the window closed while the iPad was away. Then a newer build, quitting DuoLoader, and the iPad getting only the newest, once.
- Renewing without a new version, and saying what to do when Xcode is signed out.
- Stopping before an update that would erase data, and changing nothing after “Keep My Data”.
- Listing a real repository's releases on the real GitHub, following a real download to GitHub's file host, and refusing another host.

**Checked on Linux, with pretend tools.** Connections that drop before and after an install, a locked device, a full set of three apps, a locked Mac, prereleases, renewing while a newer build is stuck, noticing what was put right on the device, refusing another app's file, and staying on GitHub's own hosts.

**Apple's real `devicectl` and Xcode accept every command DuoLoader gives them,** as far as they go without a device or account.

**Not yet seen at all:** a real iPhone, iPad or Apple account. These are the likeliest to need work:

- **Renewing early.** That Xcode hands out a fresh signature when its stored one is moved aside is what others report. If it doesn't, DuoLoader says so before time runs out, and the app opens again after the next renewal, with its data.
- **Some of Apple's messages.** DuoLoader recognises the ones it knows. For others it says “That didn't work” and shows Apple's words under Details.
- **Apps with extensions, app groups or push notifications.** Each extension is signed too, and capabilities are carried over if the IPA is signed. Cloud builds are often unsigned and don't say what they need, so a widget may lose touch with its app. If Xcode installed the app before, and an unsigned build mentions an app group, DuoLoader asks before replacing it, because data in that group could be lost.
- **Your own icon** is one picture for the light, dark and tinted Home Screen.
- **Notifications.** macOS accepted them, but none was seen on the screen. DuoLoader's Settings say whether they're allowed.
- **Opening at login.** macOS accepted it, but nobody has logged in again to see that only the menu bar icon appears.
- **macOS 26.** It's built to run there, and has only been seen on 27.

## Building it

Open `DuoLoader.xcodeproj` in Xcode 27 and run. `Core/` holds everything but the drawing, and is tested on Linux too: `tools/setup.sh` once, then `tools/check`. `tools/session.sh` uses the app on a Mac with pretend devices. [PROGRESS.md](PROGRESS.md) says where things stand.
