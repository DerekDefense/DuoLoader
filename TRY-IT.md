# Try it with your own devices

About 15 minutes. Everything here has been rehearsed on a Mac at GitHub with pretend devices. What only you can find out is whether Apple's side behaves the same with a real account, iPhone and iPad. If something differs, the most useful thing to send back is the step's number and what DuoLoader said.

You need your Mac, both devices, a cable, and two versions of one of your apps on GitHub, or two IPAs.

## 1. Open it (2 minutes)

1. Download `DuoLoader.zip` from [Releases](https://github.com/derekdefense/duoloader/releases). Open it and drag DuoLoader to Applications.
2. Open it. macOS blocks it. Click **Done**, not the blue Move to Trash.
3. Open System Settings, then Privacy & Security. Scroll down to Security and click **Open Anyway**. It asks once more: **Open Anyway** again.

   ![The first window](docs/first.jpg)

## 2. Put an app on both (4 minutes)

4. If your devices have never been used with Xcode, connect each with a cable, unlock it and tap Trust.
5. Paste your repository's link and press Return. Under Version, choose the **older** of your two.

   ![Ready to install](docs/ready.jpg)

6. Tick both devices and press **Install on iPhone and iPad**.
7. If macOS asks for your password for “codesign”, enter it and click **Always Allow**. *Does it ask again later? It shouldn't.*
8. With a free account, trust yourself on each device, as DuoLoader describes. Then open the app on both, and change something in it that you'd notice losing.

## 3. Your own name and icon (2 minutes)

9. Click the app's icon in DuoLoader. Type a name, choose a picture, drag it into place, and press **Save**.

   ![The name and icon](docs/look.jpg)

10. Look at both Home Screens. *Are the name and icon there, and is your data still there?*

## 4. One click, with the iPad away (4 minutes)

11. Unplug everything. Switch the iPad's Wi-Fi off.
12. Close DuoLoader's window. Click its icon in the menu bar, and press **Update**.

    ![Updating from the menu bar](docs/menu.jpg)

13. The iPhone gets the newer version without a cable. DuoLoader says the iPad gets it when it's back.
14. Quit DuoLoader, open it again, and switch the iPad's Wi-Fi on. *Within a few minutes, does the iPad get it by itself, once?*

## 5. Renewing (3 minutes)

These two things are only reported by other people, never seen here, so they're the most useful of all.

15. Quit Xcode. In DuoLoader, Control-click a device and choose **Renew Signing Now**. *Does the “Signed until” date move? With a free account signed today it can be the same day, but Recently should say Renewed and not that signing couldn't be renewed.*
16. Do it again, and lock your Mac straight away with Control-Command-Q. Unlock it after two minutes. *Did it renew while locked, or does it say it was waiting for this Mac?* Either is fine. DuoLoader is built for both.

Leave DuoLoader open, and look again next week. Both copies should still open, with nothing asked of you.

## Afterwards

To stop, choose **Remove from DuoLoader** under the menu at the top right. The app stays on your devices until its signing runs out.
