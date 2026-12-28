# User guide

Installation and the first steps are in the [README](../README.md#installation).

- [Adding an app](#adding-an-app)
- [Updating](#updating)
- [Signing and renewing](#signing-and-renewing)
- [Name and icon](#name-and-icon)
- [Versions and devices](#versions-and-devices)
- [Updating DuoLoader](#updating-duoloader)
- [Settings](#settings)
- [Troubleshooting](#troubleshooting)
- [Removing](#removing)

## Adding an app

Press **+**, or drop an IPA on the window.

<img src="images/first.jpg" width="520" alt="The first window, with a field for a GitHub link">

- **From GitHub:** paste a link to any page of a public repository, or `name/repository`. The newest release with an IPA is chosen. *Version* offers the others.
- **From a file or folder:** choose an IPA, or the folder your builds are saved in. DuoLoader can watch the folder for newer builds of the same app.

If a release holds several files, choose yours once. DuoLoader finds the matching file in later releases, and asks if it can't tell. A file that turns out to be another app is never installed.

IPAs can be signed or unsigned. Apps from the App Store can't be installed this way.

## Updating

One sentence shows what matters most for an app: something that needs you, then an update, then what is under way, then what is waiting. When all is well, it says *Up to date*.

DuoLoader checks GitHub every hour by itself, and a folder every few seconds. To check at once, press the button with two arrows in a circle:

- **For all apps, and DuoLoader itself:** above the list, or in the menu bar's window. ⌘R does the same.
- **For one app:** on its page, beside *Checked … ago*, or Control-click the app in the list.

The icon in the menu bar fills in when there is an update. Click it, then **Update**. The window can stay closed, but DuoLoader has to be running.

For each app, choose what happens *When there's a newer build*:

| | |
| --- | --- |
| **Tell me** | shows the update, and downloads it when you press *Update* |
| **Have it ready to install** | downloads it, and installs it when you press *Update*. This is the default |
| **Install it by itself** | installs it as soon as the device can be reached. An open app is closed by that |

**Include prereleases** follows those too. A prerelease is shown with its full name, such as *1.3.0-beta.1*. A build with a lower version number is never offered as an update.

A device that is away or locked gets the update when it's back, and only the newest one, even if DuoLoader was quit in between. **Cancel** takes back an update that is still waiting. If the device is beside you, wake it: DuoLoader goes on within seconds.

## Signing and renewing

Apple limits how long an app opens after it was signed: seven days with a free account, up to a year with a paid one. DuoLoader renews the signature halfway through the seven days, or 30 days before a year is over. The app keeps its version and its data. Each device's line shows *Signed until*, and what ends then:

| | |
| --- | --- |
| **Apple's permission for the app** | DuoLoader gets a new one by itself, in time |
| **your signing certificate** | it lives for a year, and every app signed with it ends with it. Only a new certificate moves the date |

- DuoLoader has to be running, and the device nearby, some time before the date shown.
- If signing is about to run out, DuoLoader says so. If it does run out, the app opens again after the next renewal, with its data.
- To renew at once, Control-click a device and choose **Renew Signing Now**.
- To be reminded instead, change *Before signing runs out* in Settings.

A free account can have three of its own apps on a device, and sign ten different apps in seven days.

### When your certificate ends

A month before, DuoLoader says so. Make a new certificate whenever it suits you:

1. In Xcode, choose *Settings, Apple Accounts*, then your team, then **Manage Certificates**.
2. Click **+** and choose **Apple Development**. Don't delete the old one: your apps need it until they are renewed.
3. In DuoLoader, click **Renew**, or Control-click a device and choose **Renew Signing Now**. The other devices follow by themselves.

If you do nothing, Xcode makes a new certificate only after the old one is over. DuoLoader renews then, but until the device has been nearby, the app doesn't open. Its data stays.

## Name and icon

Click the app's icon in DuoLoader. Type a name, choose a picture, and drag it into place.

![The name and icon](images/look.jpg)

**Save** puts them on all devices the app is on. **Use Original** goes back. The same picture is used for the light, dark and tinted Home Screen.

## Versions and devices

- **Another version:** choose **Choose Another Version…** in the menu at the top right. An older version may not understand data that a newer one saved.
- **Skip a version:** choose *Skip* in the same menu. The next one is offered again.
- **Another device:** press **Install** next to it on the app's page.
- **Only some devices:** Control-click a device and choose **Stop Updating on This Device**.
- If you delete an app from a device, or install another build with Xcode, DuoLoader leaves it alone and offers to put it back.

### If an update would erase data

iOS can't update an app that was signed by a different account. The app has to be deleted first, and its data goes with it. DuoLoader stops, says so, and changes nothing until you decide for that app on that device. *Update All* never erases anything.

![DuoLoader asks before it erases data](images/erase.jpg)

## Updating DuoLoader

DuoLoader looks for a new version of itself once a day, and shows it in the window, in the menu bar and as a notification. **Update** downloads it, puts it in the place of the old one and opens it again. Your apps, devices and settings stay. Nothing is installed until you click.

- **Look now:** choose **DuoLoader, Check for Updates…** in the menu bar at the top of the screen, or **Check for Updates** in *Settings*.
- **Skip a version:** choose **Skip This Version** in the notice's menu. The next one is offered again.
- **Early versions:** turn on **Include prereleases of DuoLoader** in *Settings*.
- **If macOS asks** whether DuoLoader may change apps on this Mac, allow it, or drag the new version to Applications yourself. DuoLoader shows where it is.

Versions before 1.2.0 can't do this yet. Install the new one [as the first time](../README.md#installation).

## Settings

| | Default |
| --- | --- |
| Colour | Sunset |
| Check GitHub for new builds | every hour |
| Open at login | as chosen when you add your first app |
| Notifications | off, until you allow them |
| Before signing runs out | renew it by itself |
| Look for a new DuoLoader once a day | on |
| Include prereleases of DuoLoader | off |
| Sign with | your account in Xcode, if there are several |

**Colour** offers six, and each follows the Mac's light or dark appearance. macOS always shows DuoLoader's own icon in the Finder. With another colour, the Dock shows the matching icon while DuoLoader is open.

![The settings, with the colours at the top](images/settings.jpg)

## Troubleshooting

| DuoLoader says | What to do |
| --- | --- |
| *Connect … to this Mac* | Use a cable, unlock the device and tap **Trust** |
| *Turn on Developer Mode* | On the device: *Settings, Privacy & Security, Developer Mode*. It restarts |
| *DuoLoader … can’t be trusted*, or *This isn’t from DuoLight’s maker* | A version on GitHub lacks the [maker's signature](security.md#who-signs). Don't install it by hand. If it stays that way, please open an [issue](https://github.com/DerekDefense/DuoLoader/issues) |
| *Xcode is getting … ready* | Wait a few minutes, with the device unlocked and nearby. This happens the first time and after a system update |
| *Sign in to Xcode* | In Xcode: *Settings, Apple Accounts* |
| *Let your Mac sign apps* | Enter your Mac's password when macOS asks, and click **Always Allow** |
| *This Mac can't use your certificate* | In Xcode: *Settings, Apple Accounts*, your team, *Manage Certificates*, and add an Apple Development certificate |
| *… already has three apps* | Delete one of your own apps from the device. Its data is deleted too |
| *Apple's limit of new apps is reached* | Wait a few days. Apps you already have aren't affected |
| *Signing couldn't be renewed yet* | Nothing yet. DuoLoader keeps trying |
| *Your signing certificate ends …* | Make a new one in Xcode, [as described above](#when-your-certificate-ends) |
| *… doesn't answer* | Wake the device. DuoLoader goes on by itself |
| *GitHub asked DuoLoader to wait* | Nothing. GitHub allows 60 requests an hour from one network address, which a VPN shares with others. DuoLoader reads the release page instead, and says this only if that is refused too |
| *That didn't work* | Open **Details**. Apple's message is there. Please [report it](https://github.com/DerekDefense/DuoLoader/issues) |

If an app is installed but doesn't open, allow it once on the device: *Settings, General, VPN & Device Management*, your name, **Trust**.

**Apps with widgets, app groups or push notifications:** every part is signed, and capabilities are carried over if the IPA is signed. IPAs built in the cloud are often unsigned and don't say what they need, so a widget may lose touch with its app.

## Removing

**An app:** choose **Remove from DuoLoader…** in the menu at the top right. It stays on your devices until its signing runs out.

**DuoLoader:** turn off *Open at login* in Settings, quit DuoLoader, and move it to the Trash. Its files are in `~/Library/Application Support/DuoLoader`, and can be deleted too.
