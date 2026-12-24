# Working on DuoLoader

Read [BRIEF.md](BRIEF.md) in full before designing anything. It sets out the developer’s goals, what’s fixed and the session that must succeed.

- **Decide and keep going.** When asked to build, work through to delivery without waiting for routine approvals. Research uncertain behaviour, try alternatives and change course when the evidence warrants it. Record decisions the owner might question in the README. Commit in coherent steps and push the working branch as you go.
- **Use the app to judge it.** Exercise the real window and menu bar. Inspect the screenshots yourself. Repeat after fixing the biggest problem. Use our own test app for signing and installation. Keep simulated results distinct from what you saw on hardware.

## Spend Mac time carefully

Codex Cloud runs Linux. Run quick checks there as often as useful. Use local examples for release feeds, device states and failure cases. Leave repeatable commands for the next session.

GitHub’s standard [`xcode-27` runner](https://github.blog/changelog/2026-10-15-xcode-27-runner-image-generally-available/) provides macOS 27 and Xcode 27. Queueing and setup can cost more time than the check itself.

- Keep GitHub Actions off for ordinary pushes and documentation changes. Aim for one early Mac run through the main workflow and one release candidate run. Add a focused run when it will settle an important question or verify a fix.
- Collect the build, relevant tests, logs and UI screenshots together. Avoid duplicate runs. While a job queues, continue independent work. Inspect failures before retrying.
- Package the tested build once. Have Actions publish that same archive and release notes when the matching commit is marked for a versioned milestone. Never publish a failed or superseded build.

Keep the owner’s Apple account, certificates and devices out of hosted jobs. Document what required a real Mac or device and remains unverified.
