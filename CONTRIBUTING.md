# Contributing

Bug reports, test results from real devices and pull requests are welcome.

## Reporting a problem

[Open an issue](https://github.com/DerekDefense/DuoLoader/issues/new/choose) and include:

- the versions of DuoLoader, macOS and Xcode,
- the device and its iOS version, and whether your Apple account is free or paid,
- what DuoLoader said. If there are **Details**, include them. Names, addresses and numbers are removed there, but read them before sharing.

If the app you install has a problem of its own, please report it to that app's project.

Security problems: see [Security and privacy](docs/security.md#reporting-a-problem).

## Pull requests

- [Development](docs/development.md) explains the structure, how to build and how to test.
- For larger changes, open an issue first.
- Add a test where a mistake could lose data, put the wrong build on a device or connect to the wrong place. `swift test --package-path Core` has to pass.
- Every sentence about the state of an app belongs in `Story.swift`, so that the window, the menu bar and notifications agree.
- Don't commit signing teams, keys, certificates or device numbers.
- Don't copy code whose licence isn't compatible with GPL-3.0, and name the source of everything that isn't your own.

Contributions are accepted under the project's [licence](LICENSE).
