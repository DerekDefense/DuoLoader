# Testing on devices

Automated tests use the real app with simulated devices, a simulated Apple account and a simulated GitHub. Whether Apple's side behaves the same needs real hardware. If you try some of these points, please report the results in an [issue](https://github.com/DerekDefense/DuoLoader/issues), with the number of the step and what DuoLoader said.

## Verified so far

| What | Where |
| --- | --- |
| Adding an app from a link, a file and by dropping it, choosing between several files, installing on two devices | GitHub Mac, macOS 27, simulated devices |
| Name and icon, kept through an update | the same |
| Updating from the menu bar with the window closed while a device was away, a newer build in the meantime, quitting DuoLoader, and the device getting only the newest build, once | the same |
| Renewing without a new version, and what DuoLoader says when Xcode is signed out | the same |
| Stopping before an update that would erase data, and changing nothing after *Keep My Data* | the same |
| Refusing an IPA with links that lead outside its app | the same, and Linux |
| A device that wakes up while DuoLoader waits for it, changing to a newer certificate, a certificate that ends while there is no newer one, telling prereleases apart | Linux, simulated tools |
| Connections that drop during an install, a locked device or Mac, a full set of three apps, prereleases, renewing while a newer build is stuck, another app's file, redirects away from GitHub | Linux, simulated tools |
| Listing and downloading a real repository's releases | the real GitHub |
| Every command DuoLoader gives to `devicectl` and Xcode is understood | Apple's real tools, without a device or account |

Xcode's builds, `codesign`, the signatures and the test apps were real in all Mac tests.

## Open

You need a Mac, an iPhone and an iPad, a cable, and two versions of one of your apps on GitHub, or two IPAs. It takes about 15 minutes.

### Installing

1. Install DuoLoader and open it, as the [README](../README.md#installation) describes.
2. Paste your repository's link. Under *Version*, choose the older of your two builds. Choose both devices and press **Install**.

   | | Expected |
   | --- | --- |
   | macOS asks for your password for "codesign", and you click **Always Allow** | it doesn't ask again |
   | You allow the app once on each device | the app opens on both |

3. Change something in the app that you would notice losing.

### Name and icon

4. Click the app's icon in DuoLoader, choose a name and a picture, and press **Save**.

   | | Expected |
   | --- | --- |
   | The Home Screens | show the new name and icon |
   | The app's data | is still there |

### Updating while a device is away

5. Unplug everything, and turn the iPad's Wi-Fi off.
6. Close DuoLoader's window. Click its icon in the menu bar, then **Update**.
7. Quit DuoLoader, open it again, and turn the iPad's Wi-Fi on.

   | | Expected |
   | --- | --- |
   | The iPhone | gets the newer version without a cable |
   | DuoLoader | says that the iPad gets it when it's back |
   | The iPad | gets it by itself within a few minutes, once |

### Renewing

8. Quit Xcode. Control-click a device in DuoLoader and choose **Renew Signing Now**.
9. Do it again, and lock the Mac at once with Control-Command-Q. Unlock it after two minutes.

   | | Expected |
   | --- | --- |
   | *Recently* | says *Renewed*. With a free account signed today, the date can stay the same |
   | While the Mac is locked | it either renews, or says that it was waiting for the Mac. Both are fine, and either answer is useful |
   | A week later, with DuoLoader left running | both copies still open |

### A sleeping device

10. Put the iPad to sleep and leave it for a few minutes. Choose **Renew Signing Now** for it, and wake it after half a minute.

   | | Expected |
   | --- | --- |
   | While it sleeps | DuoLoader renews it all the same, or says that it doesn't answer or that it renews when it's back |
   | After it woke and was unlocked | DuoLoader goes on within about 20 seconds |

### A newer certificate

11. Only if the device's line says *when your signing certificate ends*: make a new certificate, [as the guide describes](guide.md#when-your-certificate-ends), and click **Renew Signing Now**.

   | | Expected |
   | --- | --- |
   | The date after *Signed until* | is about a year away |
   | The app | opens, with its data |

### Not covered above

- **macOS 26.** DuoLoader is built to run there, and has only been tested on macOS 27.
- **Xcode's own new certificate.** That Xcode makes one when the old one is over is known from Apple's documentation and other people's reports, and hasn't been confirmed here.
- **Renewing early.** That Xcode issues a new signature when its stored profile is moved aside is known from other projects, and hasn't been confirmed here.
- **Apple's messages.** DuoLoader recognises the known ones. For others it says *That didn't work*, with Apple's words under *Details*.
- **Apps with extensions, app groups or push notifications.**
- **Notifications.** macOS accepts them, but none has been seen on the screen.
- **Opening at login.** macOS accepts it, but it hasn't been followed through a real login.
