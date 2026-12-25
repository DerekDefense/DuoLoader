# Progress

For whoever carries on. The owner's side is in [README.md](README.md) and [TRY-IT.md](TRY-IT.md).

## How it's put together

- `Core/` is a Swift package without any drawing. `Library.swift` is the heart: each app on a device has at most one `Want`, saved on disk, and `pump()` puts whatever is wanted on whatever can be reached. `Signer.swift` signs, `Devices.swift` talks to `devicectl`, `Choosing.swift` picks the right file of a release, `Trouble.swift` reads what Apple's tools said, and `Story.swift` holds every sentence about the state of things.
- `App/` is the SwiftUI app. `Keeper.swift` keeps it going with the window closed.
- `tools/pretend/` stands in for devices, the Apple account and GitHub. The app isn't told: Apple's tools are found through `PATH`, and GitHub's names lead to a local server through `/etc/hosts`. So the app that is tested is the app that is released.

## How to check

- `tools/setup.sh` once, then `tools/check`: under a minute on Linux. It runs the whole engine against pretend tools, including lost connections, quitting halfway, a signed-out account and an update that would erase data.
- Push, then `tools/pictures FOLDER`: `tools/session.sh` goes through the brief's session in the visible app on a GitHub Mac, about 8 minutes once a Mac is free, and leaves pictures.
- `tools/ask.sh` asks Apple's real tools on that Mac how they answer DuoLoader's commands without a device or account.
- A commit with `[release]` in its message publishes the app that went through the session, if it went well. Raise `MARKETING_VERSION` first, and write `RELEASE.md`.

## Where things stand

**1.0.2 is ready and not published.** Commit `36a4489` went through session run 51777694269 with 0 problems, and the app it tested is that run's artifact, `DuoLoader`. Compared with 1.0:

- The release build has no entitlements and uses the hardened runtime. `tools/session.sh` stops if that ever changes.
- An IPA with a link that leads outside its app is refused before it's unpacked (`Links.swift`), and the unpacked copy is checked again. Tried on Linux in seven ways and once on a Mac.
- The status of the selected app can be read in the sidebar. `backgroundProminence` didn't do it: it isn't raised for these rows.
- Apple's limits on app IDs and devices are retried every six hours, and cancelling during signing has a check.

1.0 (`a4de41c`) and 1.0.1 (`8771abc`) are published and lack the link fix. The notes of 1.0.1 also claim the sidebar fix, which it doesn't have. Agent sessions aren't allowed to create, edit or delete releases, so publishing 1.0.2 is the owner's decision: run a commit with `[release]` in its message with their approval, or attach the artifact's zip to a release by hand.

All four needs of the brief are built. On 25 December 2026 the whole session passed on a GitHub Mac with macOS 27.0.1 and Xcode 27.1, through the visible app with pretend devices, and so did every check on Linux. README.md says what was seen where, and what never has been.

What comes next is the owner's: TRY-IT.md, with real devices. The first two things to learn from it are whether moving Xcode's stored profile aside gives a fresh one, and whether renewing works while the Mac is locked. DuoLoader is built to cope with either answer. After that, compare the real messages of Apple's tools with the ones in `Trouble.swift`.

Notifications are handed to macOS and accepted, but no banner has been seen: nobody can click Allow on a GitHub Mac's screen before it's gone.

## Decided along the way

- Apple's profile is kept from one time to the next, so an ordinary update doesn't involve Apple's servers, and also works while the Mac is locked.
- Renewing moves Xcode's stored profile aside, as others report is needed, and puts it back if nothing better comes. If Xcode renews without that one day, nothing breaks.
- A dropped connection is judged by the device: same version, and a new place on the device, means that the install went through. iOS gives an app a new place on every install.
- An update that can't go on makes room (`Copy.held`) while the build that's there is renewed, and then comes back. Renewals have a “not before” time of their own, so the two can't chase each other when Xcode keeps handing back the old signature.
- What a person can put right elsewhere, such as Developer Mode, a newer iOS or a free place, is noticed when the device reports it, or within an hour. Only decisions about data wait for a click.
- Permission to erase lasts for one attempt and is never saved.
- Dropped: a table of devices and apps, a queue of jobs, and a setting for renewal per app.

## Ideas, not started

- Installing closes the app if it's open on the device. Automatic work could wait until the device is locked.
- Icons for the dark and tinted Home Screen. A custom icon is the same picture in all of them.
- The app's own icon is shown from a 120 pixel picture inside the IPA. A sharper one is in `Assets.car`.
- Watch apps inside an IPA are left out when signing.
