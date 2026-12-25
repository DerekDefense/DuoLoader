# Things already learned

Checked on 24 and 25 December 2026. Facts to save you time, not instructions. "Reported" means someone says so and nobody here has seen it. Fuller research notes, with links to Apple's rules, are in this repository's history: `git show 61c5a13:KNOWLEDGE.md`.

## Signing and renewing with Apple's tools alone

- **How an IPA gets signed without its source.** Build an empty app with the same bundle ID and team, using `xcodebuild -allowProvisioningUpdates -allowProvisioningDeviceRegistration`. Xcode fetches a profile for it. Put that profile in a copy of the real app, take the empty app's entitlements, and sign with `codesign`. `lab/my-mac` does all of this in about 40 lines (`blank`, `make`). It works on a GitHub Mac with a home-made certificate. **With a real account it waits for the owner's test.**
- **How to renew early.** Xcode keeps a profile that is still good, so asking again buys no time. Two small open-source apps, airRefresh and the-refresher, report that moving the stored profile aside first makes Xcode fetch a new one. Profiles are in `~/Library/Developer/Xcode/UserData/Provisioning Profiles`, and in `~/Library/MobileDevice/Provisioning Profiles` for older versions. Move, never delete, and put it back if the build fails.
- **While the Mac is locked,** airRefresh reports that Xcode loses the Apple account, so it never tries. People report similar trouble over SSH. The owner's test checks this too.
- An IPA built in the cloud usually arrives unsigned, with no profile and no entitlements inside.
- A free account can't use a bundle ID that another team has registered. The owner's own apps are fine.
- App extensions each need their own bundle ID and profile. Nothing here has tried one.
- Apple's limits for a free account: profiles last seven days, ten app IDs at a time, three devices, three apps on each device.
- The first app from a free account opens only after the person trusts themself on the device, in Settings, General, VPN & Device Management. Developer Mode must be on.

## A new name and icon

Seen on a simulated iPhone with iOS 27: both appeared on the Home Screen at once, stayed through an update that applied them again, went back to the originals when it didn't, and the app kept its data through all four installs. `lab/ipa.sh` has the working code (`rename`, `new_icon`, `sign`).

- The app's own icon is compiled into `Assets.car` with its other pictures, so leave that file alone. Add loose PNGs beside it, list them under `CFBundleIcons` and `CFBundleIcons~ipad`, and remove `CFBundleIconName`, which would win.
- A name in a translated `InfoPlist.strings` wins over the one in `Info.plist`.
- Xcode leaves a loose `AppIcon60x60@2x.png` in the app: an easy picture to show in the library when there is one. It's only 120 pixels.
- Tried only with an ordinary PNG icon. Icons made with Icon Composer, dark and tinted versions and the iPad are untried.

## GitHub without signing in

- 60 requests an hour for each internet address. An unchanged answer (`304`) is documented as free only for people who are signed in, so assume each check counts.
- "Latest release" leaves out prereleases. Ask for the list instead.
- Downloads redirect to `release-assets.githubusercontent.com` or `objects.githubusercontent.com`.
- Real releases to think about: Aidoku has one IPA whose name never changes. PPSSPP's sits among packages for other systems. UTM publishes several IPAs that are different products. RetroArch's has none. Don't sign or install any of them. They aren't the owner's.

## A Mac app that isn't notarised

- Without a paid account's Developer ID, macOS blocks a downloaded app the first time. The person opens System Settings, Privacy & Security, and clicks Open Anyway, which stays there for about an hour after the attempt. Control-clicking no longer gets round it.
- An app that runs Xcode's tools can't be sandboxed.

## Other apps that do part of this

Sidelight, loadside, SideStep, AltStore and Sideloadly sign in to Apple themselves with the person's Apple ID. DuoLoader doesn't, so its limits are different from theirs. By its own description Sidelight already follows GitHub Releases, renames apps and serves several devices. Learn from what people say about them. Write your own code, words and artwork.
