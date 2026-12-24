# DuoLoader knowledge dump

Notes from the original product discussion, 24 December 2026. [BRIEF.md](BRIEF.md) defines the product and [AGENTS.md](AGENTS.md) guides the work. This document preserves the reasons behind decisions, research leads and ideas we left open. Examples and suggestions carry no extra requirements.

**Jump to** [Choices](#choices-that-are-easy-to-misread) · [Signing](#what-needs-apple-and-when) · [Network](#where-network-traffic-belongs) · [Example releases](#public-projects-we-looked-at) · [Rights and testing](#why-we-chose-our-own-test-app) · [IPA contents](#what-the-ipa-might-tell-us) · [Working method](#what-we-borrowed-from-the-earlier-project) · [Open questions](#questions-left-for-evidence)

## The experience we were trying to capture

The developer already knows how to set up Xcode and certificates. The frustrating part is repeating the work every time a build changes or a device misses an update. The most revealing test is the **second** installation, after the developer has closed the main window and gone back to work.

For example, a developer exports a build into a watched folder. The Mac prepares it. One click updates the iPhone on the desk. The iPad is asleep. When it returns, it catches up without another trip to the Mac. If the developer chose reminders only, the same folder change simply prompts them. What happens if a second build arrives while the iPad is asleep is still open.

## Choices that are easy to misread

| Topic | Where the conversation landed |
| --- | --- |
| Development machines | Linux is part of the developer’s workflow and the Codex Cloud environment. The only desktop app requested is the Mac app. The owner runs macOS 27. |
| Xcode | Installing Xcode and signing in once is acceptable. Command-line tools were an initial idea for how installation might work. The developer wants routine use to stay entirely in the GUI. No particular command, framework or language was selected. |
| GitHub | The owner corrected an early answer about building from source. A repository URL means prebuilt assets attached to public GitHub Releases. Building DuoLoader itself in Actions is a separate matter. |
| Menu bar | A popover alone was ruled out. The full window and the menu bar are two ways to act on the same information. Seeing an update and taking action should be possible without bringing the window forward. |
| Version updates | Preparing a download for one-click installation was suggested as a default. The owner selected all three modes and left the initial choice open. Check frequency is configurable. No interval was specified. |
| Signing renewal | Automatic by default, configurable per app. An app can stay on a chosen version and still need a fresh profile. A pending version update gives no permission to change that choice. |
| Customisation | One name and icon per app across devices. Independent iPhone and iPad overrides were considered and left out. |
| Data loss | The owner chose an explicitly confirmed clean install if necessary. Automatic backup and restoration were discussed and left out. “Update All” never gives permission to erase data. |
| Connectivity | Wireless is preferred with USB available, including for initial pairing. A separate offline mode was discussed. The decision was to restrict network behaviour for everyone. |

## What needs Apple, and when

Three different things came up under the word “signing”.

1. **Signing a build locally.** A certificate identifies the team, its private key signs the code and a provisioning profile authorises a particular combination of app identity, entitlements and devices for a limited time. An existing matching identity and profile can let the Mac sign locally. A working Xcode setup for one app does not establish that every other bundle or extension has what it needs. [Apple’s guide to provisioning profiles](https://developer.apple.com/documentation/technotes/tn3125-inside-code-signing-provisioning-profiles)
2. **Getting fresh authorisation.** Xcode can manage certificates, App IDs, device registration and profiles. This can require Apple services. The unanswered question is whether official tools can refresh the right profile unattended for an existing IPA, with no source project, on each account type. The useful evidence is a later expiry and a working in-place update of the same build. [Development profiles](https://developer.apple.com/help/account/provisioning-profiles/create-a-development-provisioning-profile/)
3. **Launching on the device.** Apple documents a first-launch certificate check for development and ad hoc builds from program memberships created after 6 June 2021. The iPhone or iPad may need to reach `ppq.apple.com`. Apple also describes short-lived offline profiles. A successful USB transfer alone says little about whether the app will open. [Apple’s first-launch requirements](https://developer.apple.com/help/account/provisioning-profiles/provisioning-profile-updates/)

Apple’s [Personal Team documentation](https://developer.apple.com/help/account/basics/about-your-developer-account/) lists seven-day profiles, up to ten App IDs, three registered devices and three apps per device at the time of writing. These limits make the two-device test particularly useful. Paid profiles can last much longer. “About a year” came up as a rough expectation, never as a basis for a countdown. Check the actual profile and certificate and revisit Apple’s current rules.

The owner deliberately left target OS versions to [Xcode’s device support](https://developer.apple.com/xcode/system-requirements) and the build itself. For example, Xcode may recognise an iPad while an IPA requires a newer OS than that iPad is running. Those failures call for different explanations.

## Where network traffic belongs

The owner asked why anything beyond GitHub should need internet access. The distinction worth preserving is **who makes each connection**.

| Caller | Reason a connection might occur |
| --- | --- |
| DuoLoader | Read releases from a repository the developer selected and obtain the chosen IPA. A watched local folder has no reason to cause a GitHub lookup. |
| Apple tooling on the Mac | Manage the developer account, devices and provisioning as needed. Using these tools should leave Apple credentials with Apple’s tooling. |
| iPhone or iPad | Communicate locally with the Mac and, when required, perform Apple’s own verification. |
| Codex and GitHub Actions | Research, build and test DuoLoader during development. Links in this document are reading material and confer no permission for the shipping app to contact those sites. |

Two details from GitHub matter here. The [latest release](https://docs.github.com/en/rest/releases/releases#get-the-latest-release) excludes prereleases, so a check limited to that result can miss a selected channel. A [release asset download](https://docs.github.com/en/rest/releases/assets#get-a-release-asset) can redirect. Following a legitimate GitHub asset redirect differs from following an arbitrary link in release notes. Remote images in those notes could also generate unexpected requests.

## Public projects we looked at

These are **examples of published metadata**. No third-party IPA was downloaded, audited, signed or installed during planning. No project below was approved as a signing or installation test. The owner specifically questioned the assumption that public availability was enough.

| Release checked | What made it useful |
| --- | --- |
| [Aidoku 0.9.1](https://github.com/Aidoku/Aidoku/releases/tag/v0.9.1) | A single `Aidoku.ipa`. The filename can stay the same across versions. |
| [PPSSPP 2.0.2](https://github.com/hrydgard/ppsspp/releases/tag/v2.0.2) | `PPSSPP-iOS-v2.0.2.ipa` sits beside packages for several platforms. The filename changes with the release. |
| [UTM 5.0.9-2](https://github.com/utmapp/UTM/releases/tag/v5.0.9-2) and [5.0.7 prerelease](https://github.com/utmapp/UTM/releases/tag/v5.0.7) | Multiple IPAs include SE, Remote and visionOS variants. Picking the first IPA could quietly switch products. |
| [RetroArch 1.22.2](https://github.com/libretro/RetroArch/releases/tag/v1.22.2) | The GitHub release had a source archive. Its [iOS guide](https://docs.libretro.com/guides/install-ios/) points to stable and nightly IPAs hosted by Libretro. Its [App Store listing](https://apps.apple.com/us/app/retroarch/id6499539433) is another distribution route. Neither provides a GitHub release IPA. |

GitHub reported SHA-256 digests for the IPA assets in the first three examples. Comparing a download against a published digest can help detect a mismatch. A matching digest establishes neither the safety of the software nor permission to sign it.

## Why we chose our own test app

Software licensing, Apple’s certificate terms and trust in a particular binary are separate questions. The initial suggestion to treat official projects as trusted installation samples was withdrawn.

- [Apple Developer Program License Agreement, section 5.1](https://developer.apple.com/support/terms/apple-developer-program-license-agreement/) restricts signing third-party apps. The narrow service-provider exception concerns testing on the app developer’s behalf. Testing DuoLoader against someone else’s IPA is a different situation.
- The [Xcode and Apple SDKs Agreement, definitions and section 2.2.B](https://www.apple.com/legal/sla/docs/xcode.pdf) ties personal provisioning to the developer’s own applications. Personal use alone does not establish ownership.
- RetroArch’s [GPLv3 licence](https://github.com/libretro/RetroArch/blob/master/COPYING) permits private modification of covered code. [Individual cores](https://docs.libretro.com/development/licenses/) can have other terms. A developer maintaining their own application using licensed code raises different questions from re-signing a downloaded IPA. We found no Apple rule saying how many changes make a fork qualify. Renaming a build or compiling it locally settles little by itself.

These notes summarise the agreements we reviewed. Individual cases may need legal advice. The product decision was a clear first-use explanation of the developer’s responsibility. Repeated ownership prompts and a curated repository list would get in the way. Ordinary checks for valid signatures, compatibility and safe updates still matter.

One suggestion was a separate repository called `DuoLoader-TestApp` with stable and prerelease builds. No repository was commissioned. The useful idea is a small app whose build is obvious on launch and whose saved value can be checked after an update. Controlled release examples can reproduce all four cases above without downloading any third-party software. The test app is a development aid. Users need no companion app.

## What the IPA might tell us

The developer wanted a polished, first-party Mac feel, with [native Liquid Glass controls](https://developer.apple.com/documentation/technologyoverviews/adopting-liquid-glass) and the apps’ own artwork providing visual identity. These are possible details to draw from when they help someone choose or troubleshoot a build.

| Source | Possible details and limits |
| --- | --- |
| [Bundle information](https://developer.apple.com/documentation/bundleresources/information-property-list) | Localised name, bundle identifier, version and build, minimum OS, targeted device families and declared hardware needs. Privacy usage descriptions explain why an app might ask for access. They cannot tell us which permissions a user granted. |
| Package contents | Compressed download size, unpacked size, extensions and widgets. Neither size predicts the exact storage used on a device. |
| Signing and provisioning | Team, certificate, expiry and entitlements when present. Capabilities allowed by a profile can differ from the entitlements the app actually claims. |
| Release and device records | Release date and notes come from GitHub. Update history, installed version per device and pending changes depend on what DuoLoader has actually observed. |

### What a custom icon involves

Showing a custom picture in the Mac library is easy to demonstrate. The meaningful test is what appears on the Home Screen after an update and a renewal.

- [Apple’s display name key](https://developer.apple.com/documentation/bundleresources/information-property-list/cfbundledisplayname), `CFBundleDisplayName`, controls the visible label. Localised values may override it. Changing the label should leave the bundle identifier alone.
- [Icon declarations](https://developer.apple.com/documentation/bundleresources/information-property-list/cfbundleicons/cfbundleprimaryicon) can refer to files or assets. Compiled catalogues and [Icon Composer](https://developer.apple.com/documentation/xcode/creating-your-app-icon-using-icon-composer) make extraction and replacement worth testing on different builds. Editing signed resources [invalidates the signature](https://developer.apple.com/library/archive/technotes/tn2319/_index.html). A preview on the Mac cannot establish that the device will accept the result.
- Possible editor refinements included dropping or pasting an image, trackpad zoom, rotation, fit or fill, a background colour and a preview beside the chosen name. [Apple’s icon guidance](https://developer.apple.com/design/human-interface-guidelines/app-icons/) describes a square 1024 × 1024 layout and system-applied corner masking. A square crop can preserve the source proportions. All editing can stay local.

## What we borrowed from the earlier project

The earlier project began with a human brief, very short agent instructions and working tools for setup, interaction, screenshots and logs. Its engine, branch isolation experiment and packaging rules were specific to that project.

The lesson was to give the agent enough freedom to find a better answer than the one imagined during planning. The owner knows what hurts and what would make the app worth using. Technical guesses can be tested and discarded. A question such as “Where did I have to repeat myself?” gives a designer more useful guidance than a prescribed set of screens. An acceptance session gives everyone a way to judge the result.

For DuoLoader, the practical equivalent is a repeatable Mac session. Codex needs to be able to retrieve the screenshots and logs from the runner, inspect them and use them to improve the next build. A green test that calls a function directly tells us little about whether someone could find and use the menu bar action.

[Standard GitHub-hosted runners are free for public repositories](https://docs.github.com/en/billing/concepts/product-billing/github-actions), but waiting for a runner and repeating setup still cost time. The two suggested Mac runs are a planning target. The owner asked to limit delays, without specifying a hard quota. A hosted Mac can exercise the interface. It cannot establish that the owner’s iPad reconnected or that their provisioning profile renewed.

## Questions left for evidence

- Can each team type renew a specific build without opening a project or asking for credentials? Where exactly does the developer have to step in?
- What does the developer expect when a newer build arrives before a queued device reconnects? How should a change of channel or cancellation affect that queue?
- What can the Mac still show when icon extraction fails, and what should the user see if a requested change works only in DuoLoader?
- Which signing and first-launch steps will the downloadable Mac app require? Signing the Mac release and signing an iOS development build are separate concerns.

The answers belong in the implementation findings and owner documentation as they become known.
