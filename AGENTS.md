# Screenshot Pathname

## Project Overview

Screenshot Pathname is a macOS menu bar app (Swift 6, macOS 26+) that copies the POSIX path of each new screenshot to the clipboard, and on request the path of the file in the front window or of any file Option-clicked. Its panel is the Control Center–style one DayNight and Audio Priority use (`~/Projects/daynight-menubar-app`, `~/Projects/audio-priority-menubar-app`); keep the three in step (the Front Window row is this app's own). SwiftPM only, no Xcode project. Bundle ID `com.racejohnson.ScreenshotPathname` (keep it: it carries the owner's defaults, login item and notification permission).

## Commands

- **Build**: `swift build`
- **Test**: `swift test` (single suite: `swift test --filter ScreenshotTests`)
- **Build app**: `scripts/build-app.sh` → `build/Screenshot Pathname.app` (universal release; `--debug` for a native debug build). Signs with the first Developer ID or Apple Development identity in the keychain, else ad-hoc; `SIGN_IDENTITY` overrides. It also records the real SDK version so macOS doesn't run the app in compatibility mode.
- **Install**: `scripts/install.sh` (builds, moves the bundle to `/Applications/Screenshot Pathname.app`, relaunches)
- **README images**: `scripts/readme-pictures.sh` redraws `docs/panel.png`, `icon-on.png` and `icon-off.png` from made-up screenshots (`--readme <folder>`; safe beside the installed app, and it removes the debug bundle it builds). Run it when the panel or menu bar icon changes. `docs/icon.png` is the app icon as macOS draws it (512 px, with the system's margin and shadow); replace it when `AppIcon.icon` changes.
- **Icon preview**: `scripts/icon-preview.sh` (renders `AppIcon.icon` in every appearance and at Finder sizes into `build/icon-preview/`)

Don't launch a second copy while the installed app runs: both would copy paths. The app quits at launch if another copy is running, however it was started.

## Architecture

```
Sources/ScreenshotPathname/
├── Main.swift                   # @main, AppDelegate: the real app, or --readme
├── AppModel.swift               # @MainActor @Observable state: settings, watching, recents, copying, the ⌥C hotkey, the Option-click tap, login item
├── LoginItemState.swift         # registration, approval and recovery for Open at Login
├── StatusItemController.swift   # menu bar icon (on, off, ✓ after a copy, ✕ after a miss); a click toggles the panel, an Option-click copies the front file's path
├── PanelController.swift        # glass panel under the icon (from DayNight and Audio Priority)
├── PanelViewport.swift          # fits the panel to its screen and scrolls when needed
├── PanelShortcuts.swift  # Panel-only Command shortcuts and the keyboard button
├── PanelStyle.swift             # dimensions, badges, checks, switches and footer
├── PanelView.swift              # the panel: path bar, Recent with folder menu, front window, switches, footer
├── ReadmePictures.swift         # --readme: docs/ pictures from made-up screenshots
├── FrontDocument.swift          # the file in the front window (Accessibility document attribute; pure rule for its value)
├── ClickedFile.swift            # the file an element on screen stands for (Finder, Dock stacks), and an app's selected file
├── OptionClickTap.swift         # system-wide event tap: an Option-click on a file is swallowed and its path copied
├── Hotkey.swift                 # ⌥C system-wide (Carbon); AppModel holds it while File Path Shortcut is on
├── ScreenshotFolder.swift       # which folder: custom path or macOS screencapture location (pure resolve)
├── Screenshot.swift             # a screenshot; what counts as a new one and its time label (pure rules); listing
└── ScreenshotWatcher.swift      # FSEvents stream → AsyncStream<URL>
Resources/
├── Info.plist                   # real values, copied as-is into the bundle
├── AppIcon.icon                 # app icon (Icon Composer), compiled by actool
└── Assets.xcassets              # MenuBarIcon / MenuBarIconPaused template images
```

The model re-resolves the folder every 5 s and restarts the watcher only when the folder or its availability changes. New screenshots are copied 0.4 s after detection so capture tools finish first.

The panel lists the four newest screenshots with Quick Look thumbnails (made on this Mac), and lists the folder again each time it opens. Copying a screenshot or the front file checks its row and puts its folder and filename in the bar at the top. The selection clears the next time the panel opens, so it never reads as a stuck selection. `AppModel(isDemo: true)` (the `--readme` mode) reads and changes nothing outside the app.

The front window's file is copied three ways: ⌥C (Race uses it many times a day, so it is two keys; it takes ç off that key, so the File Path Shortcut switch turns it off for people who type ç, and the panel says so when macOS refuses it), an Option-click on the icon, and the panel's Front Window row. The panel reads the file as it opens, before it takes the keyboard, because the row shows what a click will copy. ⌥C and the panel look first at the front app's selected item (Finder's windows name no document), then at the window's document; ⌥C alone then tries the item under the pointer, for an open Dock stack. A miss (no saved local file, or no Accessibility access) leaves the clipboard alone and shows ✕ on the icon.

An Option-click on any file or folder copies its path too (the Option-Click Files switch). macOS gives the event tap only once the app has Accessibility access, so the model creates it only then, retrying from the 5 s poll; it appears a few seconds after access is granted. A click on a file is swallowed whole; one that becomes a drag replays its mouse-down, so Finder's Option-drag still copies the file. Clicks on anything that names no file pass through, and so do Finder's disclosure triangles and app icons in the Dock. A click on a standard window's title or a blank part of its toolbar (or, for a window with no toolbar, its top 32 points) resolves to the window's AXDocument, tried last so a file under the pointer always wins; content, toolbar controls and the window buttons never do, because apps use Option-click there. Finder windows report no document, so their title bars pass through. Dock stack items carry only a name, so the path is the stack's folder plus that name (or the one item whose display name matches, when Finder hides the extension). Accessibility access follows the code signature, so an ad-hoc build loses it on every rebuild: `tccutil reset Accessibility com.racejohnson.ScreenshotPathname` clears the stale entry.

## Conventions

- One `@Observable` model, no Combine, no protocols for single implementations. AppKit owns the status item and panel; SwiftUI draws the panel's content.
- Panel sizes, type and spacing follow Audio Priority's `PanelStyle`. The checked row uses `Color.copied`. Hovering reveals Show in Finder in the same space.
- Keep decisions in pure functions (`ScreenshotFolder.resolve`, `Screenshot.isNew`, `Screenshot.when`, `Screenshot.summary`, `FrontDocument.fileURL`, `ClickedFile.url`, `ClickedFile.file(in:named:)`, `OptionClickTap.isOptionClick`, `OptionClickTap.isDrag`, `AppModel.quartzPoint`, `StatusItemController.face`) and test them with Swift Testing.
- Log with `os.Logger` (subsystem = bundle ID), never `print`. No force unwraps.
- Comments only where a reader needs the why.
- UserDefaults keys: `autoCopyEnabled`, `notifyOnCopy`, `fileShortcutEnabled`, `optionClickEnabled`, `customFolderPath`, `openAtLogin` (the login choice: on for a new install, restored at launch if macOS drops the registration after a rebuild or move).
