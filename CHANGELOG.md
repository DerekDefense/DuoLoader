# Changelog

## 1.0.2 (25 December 2026)

- Security: an IPA with links that lead outside its app is refused before it is unpacked. Unpacking or changing it could have overwritten other files on the Mac.
- Fixed: the status of the selected app couldn't be read in the sidebar.

Please use this version instead of 1.0 and 1.0.1.

## 1.0.1 (25 December 2026)

- Security: releases no longer carry the debugging entitlement that Xcode adds, and use macOS's hardened runtime.
- Apple's limits on app identifiers and devices are retried every six hours instead of every hour.

## 1.0 (25 December 2026)

First release.
