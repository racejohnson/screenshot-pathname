<p align="center">
  <img src="docs/icon.png" width="128" height="128" alt="Screenshot Pathname app icon">
</p>

<h1 align="center">Screenshot Pathname</h1>

<p align="center">
  Take a screenshot. Its file path is already on your clipboard.
</p>

<p align="center">
  macOS 26 or later &nbsp;·&nbsp; Free and open source
</p>

---

AI tools like Claude Code and Codex can look at a screenshot if you give them its file path. Getting that path usually means opening Finder, finding the file and dragging it in, every single time.

Screenshot Pathname does it for you. It sits in your menu bar, and whenever you take a screenshot it copies the file's full path to your clipboard. Paste it into a terminal, a chat or anywhere else that takes a path.

<p align="center">
  <img src="docs/panel.png" width="840" alt="The Screenshot Pathname panel open below its menu-bar icon, three times: a screenshot just taken and its path copied, the front document’s path copied, and Auto Copy turned off, in dark mode with shortcuts visible. Each also offers the file in the front window">
</p>

- **Nothing to remember.** Take screenshots the way you already do; the path is ready to paste half a second later.
- **Works with your screenshot app.** macOS screenshots, and apps like CleanShot X, as long as they save to the same folder.
- **Go back for an older one.** The panel lists your last four screenshots with a small picture of each. Click one and its path is on your clipboard.
- **Any open file, too.** Press Option-C and the path of the file in the window you're working in is on your clipboard.
- **Option-click any file.** Hold Option and click a file or folder in Finder, on the Desktop or in a Dock stack, or the title bar of a window with a file open, and its path is copied.
- **Follows your screenshot folder.** It watches wherever macOS saves screenshots, or a folder you pick.
- **Only new screenshots.** Renaming or moving an old file into the folder won't replace what's on your clipboard.
- **Private.** No account, no tracking, and it never connects to the internet. Your screenshots never leave your Mac.
- **Small and native.** Made for macOS, on Apple silicon and Intel Macs.

## Install

You need macOS 26 or later and [Xcode](https://apps.apple.com/app/xcode/id497799835) 26 or later (free from the App Store). In Terminal, run:

```bash
git clone https://github.com/racejohnson/screenshot-pathname.git
cd screenshot-pathname
./scripts/install.sh
```

This builds the app, puts it in your **Applications** folder and opens it. To update later, run `git pull` and `./scripts/install.sh` again.

## Use it

Screenshot Pathname has no Dock icon; it lives in your menu bar. Take a screenshot, and when the icon flashes a ✓ the path is on your clipboard. Click the icon to open the panel, and click it again to close it. If the icon is hidden, open the running app again from Spotlight or Finder. The panel opens at the top right of the screen.

- **The bar at the top** shows the folder and filename on separate lines. It starts with the newest screenshot and follows whichever screenshot or front file you copy. Click it to copy that full path again.
- **Recent**: your last four screenshots. Click one to copy its path. The copied row gets a checkmark until the next visit. To reveal a file in Finder, hover over its row and click the magnifying glass, or right-click and choose **Show in Finder**.
- Click **the folder menu beside Recent** to choose another one, return to the macOS screenshot location, or show the folder in Finder.
- **Auto Copy**: on, each new screenshot's path is copied. Off, new screenshots aren't copied, and you can still click one to copy its path.
- **File Path Shortcut**: on, Option-C copies the path of the file in the front window. Off, Option-C types ç again, and Option-clicking the icon still copies the path. On by default.
- **Option-Click Files**: on, Option-clicking a file or folder copies its path. Off, Option-clicks work as they always did. On by default.
- **Notify on Copy**: also show a notification each time a path is copied. Off by default.
- **Open at Login**: start Screenshot Pathname when you log in. On by default. If macOS needs approval, click **Open Login Items** under the switch.
- **Quit**.

The icon looks like <img src="docs/icon-on.png" height="20" alt="the crop-marks-and-slash icon"> while Auto Copy is on and dims its slash to <img src="docs/icon-off.png" height="20" alt="the icon with a dimmed slash"> while it's off.

With the panel open, hold **⌘** or click the keyboard icon to see shortcuts. **⌘1** copies the newest screenshot’s path. **⌘2** through **⌘4** copy the other rows in order.

Tab moves between screenshots, Return copies one's path, and Esc or **⌘W** closes the panel.

### The file you're working in

Screenshot Pathname can also copy the path of a file you're working with: a PDF in Preview, a document in your editor, a file in Finder.

- Hold **Option** and click a file or folder: in a Finder window, on the Desktop, or in a stack opened from the Dock. Its path is copied and nothing else happens, so the file isn't opened or moved. Dragging with Option held still copies the file, as usual. Option-clicking the title bar of a window (its title or a blank part of the bar) copies the path of the file that window has open, such as a PDF in Preview; clicks inside the window are left to the app.
- Press **Option-C** in any app. It copies the selected item in Finder, the item under the pointer in an open Dock stack, or else the file open in the front window.
- Hold **Option** and click the menu-bar icon, for the file in the front window.
- Open the panel and click the row under **Front Window**, which shows the file it found.

The icon flashes a ✓ when the path is copied. It flashes an ✕, and leaves your clipboard alone, when there's no saved file to copy: an unsaved document, a web page, or no window at all.

Option-clicking works only where an app tells macOS which file an item is, as Finder and the Dock do. Many apps don't, such as the file lists in code editors, web pages and terminals; there an Option-click does what it always did. Two of macOS's own Option-clicks are left alone on purpose: on a folder's triangle in a Finder list (it opens every folder inside) and on an app's icon in the Dock (it hides the other apps).

While the shortcut is on, Option-C no longer types ç; press and hold C for that, or turn off **File Path Shortcut** in the panel.

The first time, macOS asks you to allow Screenshot Pathname under **Accessibility**. That is how one app is allowed to ask another which file a window or an item shows, and it covers Option-clicking too: that starts working a few seconds after you allow it. Screenshot Pathname reads nothing else from your apps.

## Questions

**Which folder does it watch?**
The one macOS saves screenshots to: your Desktop, unless you've changed it. To change it, press Shift-Command-5, click **Options**, and choose a location; Screenshot Pathname follows within a few seconds. If you use another screenshot app, point it at the same folder, or click the folder beside **Recent** and choose **Choose Folder…**.

**What counts as a new screenshot?**
An image (PNG, JPEG, HEIC, TIFF or GIF) that appears directly in the folder. Screen recordings, files in subfolders, and older files you rename or move in are ignored.

**The path doesn't work when I paste it into a shell command.**
macOS screenshot names contain spaces, so put quotes around the path: `open "/Users/you/Desktop/Screenshot 2026-11-08 at 3.24.21 PM.png"`. AI tools like Claude Code take the path as it is.

**The shortcut shows an ✕ on a file I can see.**
Some apps don't tell macOS which file a window shows, and Screenshot Pathname has nothing to read. If it happens in every app, open System Settings > Privacy & Security > Accessibility, remove Screenshot Pathname from the list with the minus button, and press the shortcut again to be asked afresh. This is needed after an update if the app was built without a signing certificate (see For developers).

**Notifications don't appear.**
Open System Settings > Notifications > Screenshot Pathname and turn on **Allow notifications**. If the app isn't listed there, quit and reopen it with **Notify on Copy** turned on, and choose **Allow** when macOS asks.

**Notifications show a blank icon.**
macOS can hold on to an old copy of the app's icon. Clear its icon cache in Terminal, then try again:

```bash
sudo rm -rf /Library/Caches/com.apple.iconservices.store
killall NotificationCenter
```

**How do I uninstall it?**
Open the panel, turn off **Open at Login** and click **Quit**. Then drag Screenshot Pathname from Applications to the Trash.

## For developers

It's a Swift package; there's no Xcode project.

```bash
swift test                   # run the tests
./scripts/build-app.sh       # build/Screenshot Pathname.app
./scripts/readme-pictures.sh # redraw this page's pictures in docs/
./scripts/icon-preview.sh    # render the app icon in every appearance
```

Builds are signed with the first Developer ID or Apple Development certificate in your keychain, or ad-hoc if there's none. Set `SIGN_IDENTITY` to pick one (`-` forces ad-hoc). An ad-hoc build gets a new identity every time, which macOS can treat as a different app, so a free Apple Development certificate (Xcode → Settings → Accounts) is worth having. Without one, each rebuild loses the Accessibility permission; `tccutil reset Accessibility com.racejohnson.ScreenshotPathname` clears the old entry so macOS asks again.

## License

[MIT](LICENSE).
