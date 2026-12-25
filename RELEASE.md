**Use this version instead of 1.0 and 1.0.1.**

Version 1.0.2 makes the status of the selected app readable in the sidebar, which 1.0.1 didn't manage. Like 1.0.1, it has a stricter signature than 1.0: without the debugging right that Xcode adds, and with macOS's hardened runtime. An IPA with a link that leads outside its app is now refused, because unpacking or changing it could have overwritten other files on your Mac.

Puts your own apps on your iPhone and iPad from GitHub or a local IPA, keeps them up to date from the menu bar, renews their signing by itself, and gives them your own name and icon.

**Opening it the first time:** macOS says “DuoLoader” Not Opened, because it isn't notarised. Click **Done**, not Move to Trash. Then open System Settings, Privacy & Security, scroll down to Security, and click **Open Anyway**.

Needs macOS 26 or later, and Xcode with your Apple account added. Tested on macOS 27 with pretend devices, and not yet with a real iPhone, iPad or Apple account. [TRY-IT.md](https://github.com/derekdefense/duoloader/blob/main/TRY-IT.md) is a 15-minute tour that does that.
