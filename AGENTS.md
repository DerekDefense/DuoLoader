# DuoLoader

[BRIEF.md](BRIEF.md) says who this is for, what they need, what is decided and when it is finished. Read all of it before designing anything. If `PROGRESS.md` exists, the build has begun: carry on from there.

- **Make up your own mind.** Earlier conversations with the owner touched on designs, and those were left out of the brief so that they wouldn't limit yours. Don't look for them in past sessions, on other branches or in the owner's other repositories.
- **Decide and keep going.** The owner is not available during the build. Make the decisions yourself and note the ones they might question in the README.
- **Look at what you make.** Use the app on a GitHub Mac as a person would, with the pointer and the keyboard, and study the pictures.
- **Stay resumable.** Push often. A new agent should be able to carry on from what is pushed, without asking.

```bash
tools/setup.sh                 # Swift for Linux, once. Then everything that doesn't draw can be tested here in seconds
tools/swift test --package-path FOLDER
tools/pictures FOLDER          # after a push: what the GitHub Mac saw, as logs and pictures
```

On the Mac, `source tools/mac.sh` gives you `build`, `hand` (click, type, drag, find things by name: see the top of `tools/hand.swift`), `window` and `screen`. `trial/on_mac.sh` uses all of them.

As of 01:00 UTC on 25 December 2026, clicking and taking pictures are allowed there and `hand` compiles, but it has never been used on a real app. The trial that would show it was still waiting for a Mac. Expect to fix things in it. Delete `trial/` and its workflow once you have your own.

Never wait for a Mac. Push, carry on with something else, and look at the result when it's there.
