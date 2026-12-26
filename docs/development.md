# Development

What DuoLoader is and how to use it: [README](../README.md) and [user guide](guide.md).

## Structure

| Path | Contents |
| --- | --- |
| `Core/` | a Swift package with everything but the interface. It also builds and is tested on Linux, and uses no other packages |
| `Core/…/Library.swift` | the centre: each app on a device has at most one wish, saved on disk, and `pump()` carries out whatever can be reached |
| `Core/…/Signer.swift`, `Devices.swift` | signing, and talking to `devicectl` |
| `Core/…/SignedList.swift` | whether a release is signed by its maker |
| `Core/…/GitHub.swift`, `Choosing.swift`, `Links.swift` | releases and downloads, choosing the right file, refusing unsafe archives |
| `Core/…/Updater.swift` | new versions of DuoLoader itself: looking, downloading, checking and changing places |
| `Core/…/Trouble.swift`, `Story.swift` | understanding the messages of Apple's tools, and every sentence about the state of things |
| `App/` | the interface in SwiftUI. `Keeper.swift` keeps it running with the window closed, `Shade.swift` has the colours |
| `tools/icon/` | the icon in each colour, for Apple's Icon Composer. `make_icons.py` writes them, and `draw.sh` draws the pictures for the Dock on a Mac |
| `tools/pretend/` | stand-ins for devices, the Apple account and GitHub |
| `tools/testapp/` | the small app that is installed in the tests |

## How signing works

DuoLoader signs an IPA without its source. It builds an empty app with the same bundle identifier and team using `xcodebuild -allowProvisioningUpdates`, so that Xcode fetches a provisioning profile. It puts that profile into a copy of the IPA, takes the entitlements of the empty app, and signs with `codesign`. `devicectl` installs the result.

The profile is kept, so an ordinary update needs neither Apple's servers nor an unlocked Mac.

A new icon is added as separate PNG files that are listed in `Info.plist`. `Assets.car` isn't changed, so the original icon can return.

## Building

Open `DuoLoader.xcodeproj` in Xcode 27 and run. There is nothing else to install.

## Testing

| Command | What it does |
| --- | --- |
| `tools/try_sign.sh` | goes through everything `tools/sign` does, with a key of its own and a stand-in for GitHub |
| `tools/setup.sh`, once, then `tools/check` | tests `Core` on Linux in under a minute, with simulated tools: lost connections, quitting halfway, a signed-out account, an update that would erase data |
| `swift test --package-path Core` | the same on a Mac |
| `tools/session.sh` | builds the app and uses it on a Mac with pointer and keyboard. It changes system settings and is meant for GitHub's Macs |
| `tools/pictures FOLDER` | downloads the logs and pictures of the latest runs |
| `tools/docs FOLDER` | makes the pictures in `docs/images` from them |

The app doesn't know that it is being tested. Apple's tools are found through `PATH`, and GitHub's names lead to a local server through `/etc/hosts`. So the app that was tested is the app that is released.

| Workflow | When | What it does |
| --- | --- | --- |
| *Session* | on changes to the app or its tools | runs `tools/session.sh`, about 8 minutes |
| *Ask* | on changes to `tools/ask.sh` | checks how Apple's real tools answer DuoLoader's commands without a device or account |
| *Release* | by hand | see below |

GitHub gives up a job if no Mac is free within 15 minutes. Then start it again. Macs are scarce, so a tested change goes to `main` with `[skip ci]` in its last commit. The release then takes the app from the run that tested it.

## Publishing a release

1. Raise `MARKETING_VERSION` in `DuoLoader.xcodeproj`, for *Debug* and *Release*, and `CURRENT_PROJECT_VERSION`.
2. Describe the version in [CHANGELOG.md](../CHANGELOG.md).
3. Run *Actions, Release* on `main`, with the number and a short summary.

The workflow looks for a session that tested exactly this source, or runs one. It has GitHub attest the app that went through it, lists it in `checksums.txt`, and puts both into a draft that only the repository's owner sees. Its summary ends with the command for the next step:

4. On the Mac that has the key: `~/DuoSign/sign DuoLoader 1.3.0 1a2b3c4`. The last word is the commit that was meant to be released. `tools/sign` checks GitHub's proof that every file was built from that commit, signs `checksums.txt` and publishes the draft.

Only sign a release that you expect, with a commit that you know from elsewhere than its release page. Once published, a release isn't changed any more.

### The key

`sign setup` makes it, in `~/DuoSign`, protected by a password. `sign backup` copies it for a password manager, and `sign restore` puts it back on another Mac. Its public half is `DuoReleaseKey` in `App-Info.plist`, and is written in [Security](security.md#verifying-a-release).

To change to another key, put both public halves into `DuoReleaseKey`, one to a line, and sign that release with the old one. If the key is lost, everyone has to install the next version by hand.

## Design decisions

- **One sentence and at most one main button for each app,** not a table of apps and devices. The sentence is whatever matters most now.
- **DuoLoader remembers what each device should have, not a list of jobs.** A device that missed three builds gets the newest one, once.
- **A newer build is downloaded but not installed** by default, because installing closes the app if it is open.
- **Whether an install went through is judged by the device.** iOS gives an app a new place on every install, so the same version in a new place means success, even if the connection dropped.
- **A problem with a newer build doesn't stop renewals** of the one that is installed.
- **Problems that end elsewhere,** such as Developer Mode or a full device, are noticed when the device reports it, or within an hour. Apple's limits are retried every six hours. Only decisions about data wait for a click.
- **Permission to erase data** lasts for one attempt and is never saved.
- **Renewing moves Xcode's stored profile aside** and puts it back if nothing newer comes. If Xcode renews without that one day, nothing breaks.
- **DuoLoader isn't sandboxed,** because a sandboxed app can't run Xcode's tools.

## Known limits

- An app can't change its own icon in the Finder on macOS. The chosen colour shows in the Dock while DuoLoader is open.
- A custom icon is one picture for the light, dark and tinted Home Screen.
- The original icon is shown from a small picture inside the IPA. A sharper one is in `Assets.car`.
- Watch apps inside an IPA are left out.
- Private repositories, building from source, and apps for Apple Watch, Apple TV and Vision Pro aren't supported.
