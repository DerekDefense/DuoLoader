# DuoLoader

Build a native macOS 27 app for keeping development builds up to date on iPhones and iPads.

## Who it is for

An iOS and iPadOS developer who works on a Mac and Linux PCs. Their Mac already has Xcode working, their account signed in and their certificates set up. In their words, “I just want a simple easy experience to keeping my dev app up to date with as little hassle as possible.”

Imagine finishing a build, putting it on the iPhone beside you and getting back to work. The iPad is in another room, asleep. When you pick it up later, has it got the build too? Will both copies still open next week?

**Choose the build and the devices once. Let DuoLoader take care of the repetition and make it obvious when something needs you.**

## What the developer can do

1. **Give it an app.** Drop in a local IPA, optionally watch a folder for newer builds, or paste a public GitHub repository link. Use prebuilt IPAs from GitHub Releases. Let me choose stable releases or include prereleases, and choose how often to check. If several files could be right, help me choose and remember which one I meant. A source-only release has nothing to install.

2. **Recognise it at a glance.** Use the app’s own name and artwork from the IPA where available. Show what matters when choosing a build, such as the version, build number, source and device compatibility. Make details like bundle identifier, size, minimum OS and provisioning expiry easy to find when known. Decide what earns space in the main window.

3. **Put it on my devices.** Choose one iPhone, an iPad or several devices. Use paired devices wirelessly when possible and USB when needed. Handle the same device changing connections without treating it as two devices. If I need to pair, unlock or trust a device, tell me exactly what to do. Routine use stays in DuoLoader, with no console, commands or trips through Xcode.

4. **Know what needs attention.** Give me a proper Mac window and a persistent menu bar item that stays useful when the window is closed. I can spot an available update, see what’s installed where and update in one click from the menu bar. I can update selected devices or all of them. Finish on reachable devices now, remember the others and continue when they reconnect. Let me see and cancel pending work.

5. **Choose how much happens for me.** For each app, let me choose between a notification, a build prepared for one-click installation and a fully automatic update. Offer the same choices for watched folders and GitHub. Keep signing renewal independent. By default, renew before expiry when a device is reachable. Let me choose reminders and one-click renewal instead. I can keep a particular build working without taking a newer one.

6. **Make a development build easy to recognise.** Let me change its displayed name and icon in DuoLoader and on the device Home Screen. Import an image, zoom, move and crop it, control how it fits and preview the result at icon size without stretching it. Keep my choices across devices, updates and renewals. Let me restore the originals. Prove which kinds of app bundle can take these changes safely and explain any limits before installing.

## Promises to the developer

- The original IPA stays untouched. An ordinary update or renewal preserves app identity and data. If a clean install is necessary, stop, explain what would be lost and require explicit confirmation for the affected app and device. Never silently uninstall, including when queued work resumes.
- Show what actually happened on each device. Downloaded, waiting, installed and failed mean different things. If a connection drops halfway through, check the result before trying again. Never guess about a successful install.
- Respect the chosen source, build variant, release channel and target devices. If a new file’s identity is ambiguous, pause and explain. A new filename alone is poor evidence of an update.
- Keep credentials and signing keys on the developer’s Mac. Never collect Apple account passwords. DuoLoader never uploads IPAs, device details or signing material to an internet service. Keep sensitive details out of logs.
- **GitHub is DuoLoader’s only direct internet destination.** Limit requests to checking releases and fetching their assets from user-selected public repositories, including GitHub’s own asset delivery hosts. Check redirects too. A local import needs no GitHub request. No analytics, crash reporting services, remote artwork or unrelated traffic. Local communication with paired devices is allowed. Leave necessary Apple account and provisioning traffic to official Apple tools.

## Fixed

- DuoLoader runs on the Mac. Use native macOS 27 controls and Liquid Glass. The iPhone and iPad receive the developer’s apps and need no DuoLoader companion. Respect the installed Xcode toolchain’s device support and each IPA’s requirements. Explain incompatibilities without inventing a separate OS cutoff.
- Support free Personal Teams and paid Apple Developer Program teams. One-time Xcode setup is acceptable. Work within Apple’s agreements and supported tooling. Explain once that developers must use their own apps and have the rights to sign and install them. Don’t try to adjudicate ownership or limit users to a catalogue of approved repositories.
- Public GitHub Releases and local files are the sources. No GitHub sign-in, private repository support or compiling the user’s repositories.

## Yours to decide

Choose the layout, interactions, implementation and tools. Think through a few answers to two questions before settling.

- **How little should I have to do the second time?** Try the whole journey again with another build. Find every decision you already knew the answer to.
- **How do I know what’s on each device without opening a dashboard full of status lights?** The iPad may be one version behind while the iPhone’s signing is about to expire. Make the useful next action clear.

## How to work

Research the uncertain parts and test them early. In particular, find out what Xcode can do unattended for each account type when a profile expires. Re-signing with the same expiring profile buys no extra time. Check that a customised build still updates in place. If Apple requires intervention, make the remaining step clear and record exactly what you verified.

Get one small app through the whole journey early. Give it two distinguishable builds and something it can save. Import, inspect, select a device, install, save a value, update and check the value. Simulate unavailable devices, including their failures. Report installation and data preservation as unverified until demonstrated on hardware.

### Use it as a developer would

Start fresh with no instructions. Use the window, close it and work from the menu bar. Look at the actual Mac screenshots. Where did you stop to think? Could you tell whether a click would affect one device or all of them? Did a routine success interrupt your work? Would you trust it to finish while you were away?

Try a half-written file, an ambiguous release, an expired profile and a device that disappears. Fix the most frustrating thing first, then repeat with another goal. Automate the failures that could quietly cost someone their data, put the wrong build on a device or send information somewhere unexpected.

### The session that must succeed

Run this through the final app. Use our own test app and test data. Keep the same steps available for the owner to repeat on real devices.

1. Import a local IPA. Give it a recognisable name and icon, then put it on an iPhone and iPad. Open it and save a different value on each.
2. Watch a folder, add a newer build and close the Mac window. With the iPad unreachable, update both from the menu bar. Confirm the iPhone has changed and the iPad is waiting.
3. Quit and reopen DuoLoader. Reconnect the iPad wirelessly. Check that it catches up once. Verify both saved values and the customised appearance.
4. Try GitHub Releases with a stable IPA, a prerelease and an unrelated asset. Use controlled examples to test the choices without installing someone else’s software. Check the chosen channel and file under each update preference.
5. Renew the installed build without taking a newer release. Check the new expiry. Try a build that requires a clean installation, decline it and verify the existing app and its data survive.

## Finished means

- The developer can do the jobs above through the visible interface. The latest session found no serious surprises. Verify the network restrictions, including failed requests and redirects. Document where DuoLoader connects and why.
- The README gets the owner from the downloaded Mac app to a first update. Include real screenshots, important decisions, any first-launch warnings and a short account of what’s weak, incomplete or untested. Distinguish Linux checks, Mac runs, simulated devices and physical hardware.
- Deliver a zipped Mac app built from the tested commit, with a versioned GitHub Release and useful release notes at meaningful milestones. Keep personal signing credentials out of CI. Describe signing and notarisation accurately.

If something can’t be demonstrated from the cloud, finish everything else and give the owner the shortest useful check on their Mac. Be candid about the result.
