# Brief: DuoLoader

Build a Mac app that puts the owner's own apps on their iPhone and iPad and keeps them up to date. This brief says what they need and why. The design is yours.

> **Set an app up once. After that, updating it takes one click at most, never opens Xcode and never asks something you've already answered.**

## Who it is for

A developer with a Mac, an iPhone Duo and an M5 iPad Pro. Xcode is installed and their Apple account is signed in to it. Some of their apps are built in the cloud, so new builds turn up on GitHub without the Mac being involved.

What annoys them today: "It's having to go through xcodes ui every time, it's a lot of manual repitition." What they want: "a simple easy experience to keeping my dev app up to date with as little hassle as possible."

Picture a build finishing. The iPhone is on the desk. The iPad is in another room, asleep. One click, and they're back at work. When they pick up the iPad later, it has the build too. Both copies still open next week.

It is made around how this one person works, but another developer should be able to download it and use it without asking for help.

## What they need to be able to do

In order of importance.

1. **Deploy an app.** Open DuoLoader, choose a public GitHub repository or a local IPA, choose devices, and it's on them. Wirelessly where possible, by cable where not. When a release holds several files, help them pick once and remember what they meant.
2. **Stay up to date.** DuoLoader notices newer builds, from GitHub or from a folder it watches. They see it in the menu bar and update from there with one click, with the window closed. A device that's away catches up when it returns, and gets only the newest build. For each app they choose to be told, to have it ready for one click, or to have it done for them. They choose stable releases or prereleases too, and how often to check. Waiting work can be seen and cancelled.
3. **Never find an app has expired.** Signing is renewed in time by itself, without changing the version. They can choose reminders instead.
4. **Tell apps apart.** Give an app their own name and icon, on the Home Screen as well as in DuoLoader. Bring in a picture, position it, and see it as it will look. It survives updates and renewals, and the original can be put back.

## Promises to the owner

- **Their data survives.** Updates and renewals keep it. If the only way forward would erase it, DuoLoader stops, says what would be lost, and asks for that app on that device. "Update all" and waiting work never erase anything.
- **It tells the truth.** Downloaded, waiting, installed and failed are different things. If a connection drops, it checks what is really on the device before saying so.
- **It does only what they chose:** that app, that kind of build, those devices. If a newer file might be a different product, it asks.
- **The original IPA is never changed.**
- **Their account stays with Apple's tools.** DuoLoader never asks for an Apple password and never handles one. Keys, device details and builds don't leave the Mac, and logs hold nothing private.
- **GitHub is the only place it connects to,** and only to look for and fetch builds from repositories they chose. Follow redirects only to GitHub's own hosts. Whatever Apple's tools need is theirs.
- When it needs a person, it says exactly what to do, on which device, in words that don't assume they know how signing works.

## What the owner has decided

- **It should look like an app Apple made and shipped with macOS 27.** "Apple's own apps, clean and simple with Liquid Glass." Simple first, with detail there when asked for. No walls of status lights.
- A full window **and** a menu bar item. A menu bar popover alone was considered and ruled out.
- Free and paid Apple accounts, equally. The free one is the harder case: seven days, three apps on a device, ten app IDs.
- Only Apple's own tools do the signing and installing. One-time setup in Xcode is fine.
- One name and icon for an app, on every device. Not one per device.
- If data can't be kept, an honest warning is enough. No backups.
- People use it for their own apps. Say so once, then leave them alone.
- No GitHub sign-in, no private repositories, no building from source.

Not now: Watch, TV and Vision apps, TestFlight, DuoLoader updating itself, versions for other computers. Don't make them impossible.

## Yours to decide

Everything else: the screens, the words, how it moves, how it works inside. If something here stands in the way of a clearly better answer, take the better answer, keep the promises and explain it in the README.

Two questions deserve your best thinking. Consider a few different answers to each before you choose.

- **How little should they have to do the second time?** Do the same update twice. Count every click and every question the second time, then remove what you can.
- **How do they know what is on each device without reading a dashboard?** The iPad may be a version behind while the iPhone's signing is about to run out. What matters now, and what is the one useful thing to do about it?

A few things that work beautifully together are better than a long list.

## How to work

One run, without waiting for approval. **Credits may run out at any moment, and another agent, possibly Codex, will carry on from what is pushed.** Push every time something works, and keep `PROGRESS.md` true: what works, what was tried and dropped, what comes next, and how each claim was checked.

Go in the order of the needs above, so that whatever exists is always worth having. Get one app all the way through the first need, plainly, before making anything lovely. Then make it lovely before starting the second.

**You have no iPhone, iPad or Apple account.** Put pretend answers in place of Apple's tools, and keep everything between the click and those tools real. Include the awkward ones: a device that vanishes halfway, a locked one, an account that has been signed out, a full set of three apps. Never describe a pretend result as a real one.

Judge it as the owner would. Put a screenshot of DuoLoader next to one of Apple's own apps and ask: would I believe these came from the same people? Do I know what a click will do, and to which devices? Did a routine success interrupt me? Would I trust it while I'm out?

Tools, test apps and automated checks are only a means. One tiny test app is enough. Write checks where a fault could lose someone's data, put the wrong build on a device or connect somewhere it shouldn't, and stop there.

**When to stop.** When the session below goes well, use the app as a newcomer would, fix what bothered you most, and do that once more. Then finish. Leave new ideas in `PROGRESS.md`.

## The session that must succeed

**What you prove,** through the visible app on a GitHub Mac, with real builds and pretend devices:

1. Start fresh. Paste a repository, pick a build, choose both devices, deploy. Then do the same with a local IPA.
2. Give it a name and an icon.
3. Close the window. A newer build appears while the iPad is away. Update from the menu bar. The iPhone has it, the iPad is waiting, and the app says so.
4. A newer one still appears. The iPad returns and gets only that one, once, even if DuoLoader was quit in between.
5. A renewal happens without a new version. One that needs a person says what to do.
6. An update that would erase data stops and asks. Say no. Nothing changed.

**What only the owner can prove,** with their own devices: the same, for real. Hand it over as `TRY-IT.md`: numbered steps with pictures, about 15 minutes, starting from the downloaded app.

## Things already learned

Checked on 25 December 2026. Facts to save you time, not instructions.

- **Signing an IPA without its source.** Build an empty app with the same bundle ID and team using `xcodebuild -allowProvisioningUpdates`, and Xcode fetches a profile. Put it in a copy of the real app, use the empty app's entitlements, and sign with `codesign`. Rehearsed on a GitHub Mac with a home-made certificate, never with a real account.
- **Renewing early.** Other people's apps report that Xcode keeps a profile until it's moved out of `~/Library/Developer/Xcode/UserData/Provisioning Profiles`, and that renewing fails while the Mac is locked. Neither is confirmed here. Make them the first things the owner's session tests, and don't build so that everything depends on the answer.
- **A new icon.** Leave `Assets.car` alone. Add loose PNGs, list them in `CFBundleIcons` and `CFBundleIcons~ipad`, and remove `CFBundleIconName`. On a simulated iPhone the new name and icon survived an update, the originals came back, and the app kept its data. Layered icons and real devices are untried.
- Working code for all three is in this repository's history: `git show a631d11:lab/ipa.sh` and `a631d11:lab/my-mac`. Codex's research, with links to Apple's rules, is `61c5a13:KNOWLEDGE.md`.
- **GitHub without signing in** allows 60 requests an hour, and "latest release" leaves out prereleases. IPAs built in the cloud usually arrive unsigned.
- **An app that isn't notarised** is blocked the first time. The person allows it in System Settings, Privacy & Security.
- **GitHub's Macs** are free here because the repository is public. Some jobs start in seconds. Others are dropped after 15 minutes without ever getting a Mac, and need starting again.

## Finished means

- All four needs are met, the promises hold, and `TRY-IT.md` is ready.
- A GitHub Release holds the Mac app in a zip, built from the commit you tested, with short notes.
- `README.md` takes the owner from the download to their first update, with real screenshots, including anything macOS says the first time it's opened. It explains the main design choices and is candid about what is weak or untested.
- "Works" means you saw it work. Say where: on Linux, on a GitHub Mac with pretend devices, or not yet.

If something can't be reached, finish the rest and say plainly what is missing.
