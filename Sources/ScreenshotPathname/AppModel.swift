import AppKit
import Observation
import os
import QuickLookThumbnailing
import ServiceManagement
import UserNotifications

private let bundleID = "com.racejohnson.ScreenshotPathname"
private let log = Logger(subsystem: bundleID, category: "app")

@MainActor
@Observable
final class AppModel {
    /// How many screenshots the panel lists.
    static let recentLimit = 4

    var autoCopy: Bool {
        didSet { if !isDemo { defaults.set(autoCopy, forKey: Keys.autoCopy) } }
    }

    var notifyOnCopy: Bool {
        didSet {
            guard !isDemo else { return }
            defaults.set(notifyOnCopy, forKey: Keys.notifyOnCopy)
            if notifyOnCopy, !oldValue { Task { await checkNotificationPermission(userTurnedOn: true) } }
        }
    }

    /// ⌥C copies the front window's file path. A switch, because while the shortcut is held
    /// that key no longer types ç in any app.
    var fileShortcut: Bool {
        didSet {
            guard !isDemo else { return }
            defaults.set(fileShortcut, forKey: Keys.fileShortcut)
            updateHotkey()
        }
    }

    /// The shortcut is on but macOS refused it, most likely because another app holds ⌥C.
    private(set) var fileShortcutUnavailable = false

    /// Option-clicking a file anywhere copies its path. A switch, because while it is on
    /// that click never reaches the app the file is in.
    var optionClick: Bool {
        didSet {
            guard !isDemo else { return }
            defaults.set(optionClick, forKey: Keys.optionClick)
            updateClickTap()
        }
    }

    /// The switch is on, but macOS gives no event tap until the app has Accessibility access.
    private(set) var optionClickNeedsAccess = false

    private var customFolderPath: String? {
        didSet { if !isDemo { defaults.set(customFolderPath, forKey: Keys.customFolderPath) } }
    }

    private(set) var folder: URL
    private(set) var folderAvailable = false
    /// The newest screenshots in the folder, newest first.
    private(set) var recent: [Screenshot] = []
    private(set) var todayCount = 0
    /// Small pictures of `recent`, made on this Mac by Quick Look. Keyed by the screenshot,
    /// not its path, so a file saved over in place gets a new one.
    private(set) var thumbnails: [Screenshot: NSImage] = [:]
    /// The path copied since the panel last opened; its row is filled in.
    private(set) var copiedPath: String?
    /// The moment the rows' "5 minutes ago" is measured from.
    private(set) var now = Date()
    private(set) var justCopied = false
    /// A copy found nothing to copy; the icon says so for a moment. Never true with `justCopied`.
    private(set) var justMissed = false
    /// What the front window had open when the panel opened; the panel's row offers it.
    private(set) var frontDocument: FrontDocument = .none(appName: nil)
    private(set) var loginItem = LoginItemState.off
    var opensAtLogin: Bool { loginItem.isRegistered }

    /// Draws the README's pictures: made-up screenshots, and nothing outside the app is
    /// read or changed (no folder, clipboard, settings, login item or notifications).
    let isDemo: Bool

    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private var isPanelOpen = false
    @ObservationIgnored private var watchTask: Task<Void, Never>?
    @ObservationIgnored private var copyTask: Task<Void, Never>?
    @ObservationIgnored private var feedbackTask: Task<Void, Never>?
    @ObservationIgnored private var hotkey: Hotkey?
    @ObservationIgnored private var clickTap: OptionClickTap?
    @ObservationIgnored private var loadingThumbnails: Set<Screenshot> = []
    @ObservationIgnored private let notificationPresenter = NotificationPresenter()

    private enum Keys {
        static let autoCopy = "autoCopyEnabled"
        static let notifyOnCopy = "notifyOnCopy"
        static let fileShortcut = "fileShortcutEnabled"
        static let optionClick = "optionClickEnabled"
        static let customFolderPath = "customFolderPath"
        static let openAtLogin = "openAtLogin"
    }

    init(isDemo: Bool = false) {
        self.isDemo = isDemo
        guard !isDemo else {
            autoCopy = true
            notifyOnCopy = false
            fileShortcut = true
            optionClick = true
            folder = URL(fileURLWithPath: NSHomeDirectory() + "/Screenshots", isDirectory: true)
            folderAvailable = true
            return
        }

        // Read before anything below saves a setting.
        let isNewInstall = defaults.persistentDomain(forName: bundleID) == nil
        defaults.register(defaults: [
            Keys.autoCopy: true, Keys.notifyOnCopy: false, Keys.fileShortcut: true, Keys.optionClick: true,
        ])
        // Left over from version 1: its login choice moves to the new key, and the folder is
        // now a plain path because the app is not sandboxed.
        if let legacy = defaults.object(forKey: "startAtLoginEnabled") as? Bool {
            defaults.set(legacy, forKey: Keys.openAtLogin)
        }
        defaults.removeObject(forKey: "startAtLoginEnabled")
        defaults.removeObject(forKey: "selectedFolderBookmarkData")
        // A new install opens at login. One that already has settings was never asked, so it
        // stays as it is; either way the answer is recorded, and this runs once.
        if defaults.object(forKey: Keys.openAtLogin) == nil {
            let registered = LoginItemState.read(SMAppService.mainApp.status, requested: false).isRegistered
            defaults.set(isNewInstall || registered, forKey: Keys.openAtLogin)
        }

        autoCopy = defaults.bool(forKey: Keys.autoCopy)
        notifyOnCopy = defaults.bool(forKey: Keys.notifyOnCopy)
        fileShortcut = defaults.bool(forKey: Keys.fileShortcut)
        optionClick = defaults.bool(forKey: Keys.optionClick)
        let custom = defaults.string(forKey: Keys.customFolderPath)
        customFolderPath = custom
        folder = ScreenshotFolder.current(custom: custom)

        UNUserNotificationCenter.current().delegate = notificationPresenter
        // The permission can be undecided even with the toggle on (it was turned on under an
        // older signature, or reset in System Settings), and macOS then hides every notification.
        if notifyOnCopy { Task { await checkNotificationPermission(userTurnedOn: false) } }

        restoreLoginItem()
        updateHotkey()
        updateClickTap()
        refresh()
        Task { await pollForChanges() }
    }

    // MARK: Folder

    var followsSystemLocation: Bool { customFolderPath == nil }

    func followSystemLocation() {
        customFolderPath = nil
        refresh()
    }

    func chooseFolder() {
        guard !isDemo else { return }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.directoryURL = folder
        panel.prompt = "Watch Folder"
        let previous = NSWorkspace.shared.frontmostApplication
        NSApp.activate()
        // Left active with no window, this app would keep the keyboard from the one the user was in.
        defer { previous?.activate() }
        guard panel.runModal() == .OK, let url = panel.url else { return }
        customFolderPath = url.path
        refresh()
    }

    func showFolderInFinder() {
        guard !isDemo else { return }
        NSWorkspace.shared.open(folder)
    }

    func showInFinder(_ url: URL) {
        guard !isDemo else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    /// The macOS location can change at any time (Cmd-Shift-5 > Options) and drives come and
    /// go, so re-read both every few seconds; the watcher restarts only when something changed.
    private func pollForChanges() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(5))
            refresh()
        }
    }

    private func refresh() {
        guard !isDemo else { return }
        // Access is granted in System Settings, with no word to the app; the tap follows here.
        updateClickTap()
        readLoginItem()

        let resolved = ScreenshotFolder.current(custom: customFolderPath)
        let available = ScreenshotFolder.isDirectory(resolved)
        guard resolved != folder || available != folderAvailable else {
            // Screenshots are often deleted right after capture; the next newest takes the row.
            let current = Date()
            if (isPanelOpen && !Calendar.current.isDate(now, inSameDayAs: current))
                || recent.contains(where: { !FileManager.default.fileExists(atPath: $0.url.path) }) {
                rescan()
            } else if isPanelOpen {
                // Keep "Just now" and the relative times fresh without another folder scan.
                now = current
            }
            return
        }

        folder = resolved
        folderAvailable = available
        watchTask?.cancel()
        watchTask = nil
        copyTask?.cancel()
        copyTask = nil
        rescan()
        guard available else {
            log.notice("Folder unavailable: \(resolved.path, privacy: .public)")
            return
        }

        log.info("Watching \(resolved.path, privacy: .public)")
        let screenshots = ScreenshotWatcher.screenshots(in: resolved)
        watchTask = Task {
            for await url in screenshots {
                handleNewScreenshot(url)
            }
        }
    }

    // MARK: Recent screenshots

    /// The bar and its action share a target. Copying the front file should
    /// never leave the newest screenshot at the top with a different path.
    enum PathTarget: Equatable {
        case screenshot(Screenshot)
        case frontFile(URL)

        var url: URL {
            switch self {
            case .screenshot(let shot): shot.url
            case .frontFile(let file): file
            }
        }
    }

    var featured: PathTarget? {
        if case .file(let url) = frontDocument, isCopied(url) { return .frontFile(url) }
        return (recent.first(where: isCopied) ?? recent.first).map(PathTarget.screenshot)
    }

    func copyFeatured(_ target: PathTarget) {
        switch target {
        case .screenshot(let shot): copy(shot)
        case .frontFile(let file):
            guard frontDocument == .file(file) else { return }
            copyCapturedDocument()
        }
    }

    func isCopied(_ screenshot: Screenshot) -> Bool {
        isCopied(screenshot.url)
    }

    func isCopied(_ url: URL) -> Bool {
        url.path == copiedPath
    }

    /// The list is only as fresh as the last look, so it is read again each time the panel
    /// opens. The filled row is the answer to a copy, not a standing state: left over from
    /// an earlier visit it reads as a stuck selection, so every visit starts with none.
    func panelDidOpen() {
        isPanelOpen = true
        copiedPath = nil
        if !isDemo {
            readLoginItem()
            rescan()
        }
    }

    func panelDidClose() {
        isPanelOpen = false
    }

    private func rescan() {
        now = Date()
        let all = folderAvailable ? Screenshot.list(in: folder) : []
        recent = Array(all.prefix(Self.recentLimit))
        todayCount = all.count { Calendar.current.isDate($0.created, inSameDayAs: now) }
        thumbnails = thumbnails.filter { recent.contains($0.key) }
        loadThumbnails()
    }

    private func loadThumbnails() {
        let scale = NSScreen.main?.backingScaleFactor ?? 2
        for screenshot in recent where thumbnails[screenshot] == nil && !loadingThumbnails.contains(screenshot) {
            loadingThumbnails.insert(screenshot)
            Task {
                let image = await Self.thumbnail(of: screenshot.url, scale: scale)
                // A failure is tried again at the next look.
                loadingThumbnails.remove(screenshot)
                if let image, recent.contains(screenshot) {
                    thumbnails[screenshot] = NSImage(cgImage: image, size: .zero)
                }
            }
        }
    }

    /// Larger than the row's 38 × 26 pt picture, so a tall or wide screenshot still fills it.
    private nonisolated static func thumbnail(of url: URL, scale: CGFloat) async -> CGImage? {
        let request = QLThumbnailGenerator.Request(
            fileAt: url, size: CGSize(width: 80, height: 80), scale: scale, representationTypes: .thumbnail
        )
        return try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).cgImage
    }

    // MARK: Copying

    /// Files that land together (one per display) settle on the newest with a single copy.
    private func handleNewScreenshot(_ url: URL) {
        copyTask?.cancel()
        copyTask = Task {
            // Let the capture tool finish writing the file and its own clipboard work first.
            try? await Task.sleep(for: .seconds(0.4))
            guard !Task.isCancelled else { return }
            rescan()
            guard autoCopy, FileManager.default.fileExists(atPath: url.path) else { return }
            // FSEvents reports the real path; copy the path as the folder spells it, which
            // is the one the list shows.
            copy(recent.first { $0.url.lastPathComponent == url.lastPathComponent }?.url ?? url)
        }
    }

    func chooseShortcut(_ number: Int) -> Bool {
        guard number > 0, number <= recent.count, number <= Self.recentLimit else { return false }
        copy(recent[number - 1])
        return true
    }

    func copy(_ screenshot: Screenshot) {
        guard isDemo || FileManager.default.fileExists(atPath: screenshot.url.path) else {
            showFeedback(copied: false)
            rescan()
            return
        }
        copy(screenshot.url)
    }

    private func copy(_ url: URL, title: String = "Screenshot path copied") {
        if !isDemo {
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            guard pasteboard.setString(url.path, forType: .string) else {
                copiedPath = nil
                showFeedback(copied: false)
                log.error("The clipboard did not accept the path")
                return
            }
        }
        copiedPath = url.path
        showFeedback(copied: true)
        guard !isDemo else { return }
        log.info("Copied \(url.lastPathComponent, privacy: .public)")
        if notifyOnCopy { postNotification(title: title, for: url) }
    }

    /// The icon's ✓ or ✕, for a moment; the newer answer replaces the older.
    private func showFeedback(copied: Bool) {
        justCopied = copied
        justMissed = !copied
        feedbackTask?.cancel()
        feedbackTask = Task {
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            justCopied = false
            justMissed = false
        }
    }

    // MARK: Front window

    /// Read while the user's window still has the keyboard, before the panel takes it.
    func captureFrontDocument() {
        guard !isDemo else { return }
        frontDocument = readFrontFile()
    }

    /// The shortcut and the Option-click on the icon: the user's app is still in front, so
    /// read it now. Kept in `frontDocument` too, so an open panel's row agrees. Not tied to
    /// Auto Copy, which is about new screenshots.
    func copyFrontDocument() {
        guard !isDemo else { return }
        var found = readFrontFile()
        // An open Dock stack has no selection and no window; the item under the pointer is the one meant.
        if case .none = found, let height = NSScreen.screens.first?.frame.height,
           let url = ClickedFile.file(at: Self.quartzPoint(fromCocoa: NSEvent.mouseLocation, primaryScreenHeight: height)) {
            found = .file(url)
        }
        frontDocument = found
        switch frontDocument {
        case .file(let url):
            copy(url, title: "File path copied")
        case .none(let appName):
            log.info("No saved file in \(appName ?? "the front window", privacy: .public)")
            showFeedback(copied: false)
        case .needsAccess:
            showFeedback(copied: false)
            FrontDocument.requestAccess()
        }
    }

    /// The selected item comes first: a Finder window names no document, and in Finder the
    /// file meant is the one selected.
    private func readFrontFile() -> FrontDocument {
        guard FrontDocument.hasAccess else { return .needsAccess }
        let app = NSWorkspace.shared.frontmostApplication
        if let url = ClickedFile.selectedFile(in: app) { return .file(url) }
        return FrontDocument.read(from: app)
    }

    /// Pure rule. Cocoa's screen points (`NSEvent.mouseLocation`) start at the primary
    /// screen's bottom-left corner, Quartz's at its top-left.
    nonisolated static func quartzPoint(fromCocoa point: CGPoint, primaryScreenHeight: CGFloat) -> CGPoint {
        CGPoint(x: point.x, y: primaryScreenHeight - point.y)
    }

    /// Held only while the switch is on. Turning it on again retries a registration macOS refused.
    private func updateHotkey() {
        guard fileShortcut else {
            hotkey = nil
            fileShortcutUnavailable = false
            return
        }
        guard hotkey == nil else { return }
        // Weak: the model holds the hotkey, and the hotkey holds this action.
        hotkey = Hotkey.copyDocumentPath { [weak self] in self?.copyFrontDocument() }
        fileShortcutUnavailable = hotkey == nil
    }

    /// Held only while the switch is on and the app has Accessibility access. Without access
    /// macOS refuses the tap, so it is not asked (each refusal is logged as an error); the
    /// 5-second poll tries again, and the tap appears soon after the user allows it.
    private func updateClickTap() {
        guard !isDemo else { return }
        guard optionClick, FrontDocument.hasAccess else {
            clickTap = nil
            optionClickNeedsAccess = optionClick
            return
        }
        if clickTap == nil {
            // Weak: the model holds the tap, and the tap holds this action.
            clickTap = OptionClickTap(
                file: { ClickedFile.file(at: $0) },
                copy: { [weak self] url in self?.copy(url, title: "File path copied") }
            )
        }
        optionClickNeedsAccess = clickTap == nil
    }

    /// The panel's row: copies what it shows, which was read as the panel opened.
    func copyCapturedDocument() {
        switch frontDocument {
        case .file(let url):
            // The file may have moved after we captured the front window.
            guard isDemo || FileManager.default.fileExists(atPath: url.path) else {
                if isCopied(url) { copiedPath = nil }
                frontDocument = .none(appName: nil)
                showFeedback(copied: false)
                return
            }
            copy(url, title: "File path copied")
        case .needsAccess:
            guard !isDemo else { return }
            FrontDocument.requestAccess()
        case .none:
            break
        }
    }

    // MARK: Notifications

    /// Asks while the permission is undecided. A denial turns the toggle off; when the user
    /// just turned it on, open System Settings too, because macOS will not ask a second time.
    private func checkNotificationPermission(userTurnedOn: Bool) async {
        let center = UNUserNotificationCenter.current()
        switch await center.notificationSettings().authorizationStatus {
        case .notDetermined:
            do {
                if try await center.requestAuthorization(options: [.alert]) { return }
            } catch {
                log.error("Notification permission request failed: \(error.localizedDescription, privacy: .public)")
            }
            notifyOnCopy = false
        case .denied:
            log.notice("Notifications are turned off in System Settings")
            notifyOnCopy = false
            if userTurnedOn,
               let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
                NSWorkspace.shared.open(url)
            }
        default:
            break
        }
    }

    private func postNotification(title: String, for url: URL) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = url.lastPathComponent
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        Task {
            do {
                try await UNUserNotificationCenter.current().add(request)
            } catch {
                log.error("Posting notification failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    // MARK: Login item

    /// macOS can drop the login item when the app is rebuilt (a new ad-hoc signature) or
    /// moved, so the user's choice lives in defaults and is restored at launch. A login item
    /// removed in System Settings while the app runs is recorded by `readLoginItem()`.
    private func restoreLoginItem() {
        let service = SMAppService.mainApp
        guard defaults.bool(forKey: Keys.openAtLogin), service.status == .notRegistered else { return }
        do {
            try service.register()
            log.info("Restored Open at Login")
        } catch {
            log.error("Restoring Open at Login failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func readLoginItem(removing: Bool = false) {
        let status = SMAppService.mainApp.status
        if loginItem.wasRemoved(status) { defaults.set(false, forKey: Keys.openAtLogin) }
        loginItem = .read(
            status, requested: defaults.bool(forKey: Keys.openAtLogin),
            removing: removing || loginItem == .removeFailed
        )
    }

    func openLoginItems() {
        guard !isDemo else { return }
        SMAppService.openSystemSettingsLoginItems()
    }

    func setOpensAtLogin(_ enabled: Bool) {
        guard !isDemo else {
            loginItem = enabled ? .on : .off
            return
        }
        defaults.set(enabled, forKey: Keys.openAtLogin)
        let service = SMAppService.mainApp
        do {
            if enabled {
                try service.register()
            } else {
                try service.unregister()
            }
        } catch {
            log.error("Open at Login failed: \(error.localizedDescription, privacy: .public)")
        }
        readLoginItem(removing: !enabled)
    }

    // MARK: README pictures

    /// One made-up state for the README's pictures.
    struct Demo {
        var recent: [Screenshot]
        var thumbnails: [Screenshot: NSImage]
        var copied: Screenshot?
        var autoCopy = true
        var todayCount: Int
        var now: Date
        var frontDocument: FrontDocument = .none(appName: nil)
        var folder: URL?
        var folderAvailable = true
        var loginItem: LoginItemState = .on
    }

    func show(_ demo: Demo) {
        guard isDemo else { return }
        recent = demo.recent
        thumbnails = demo.thumbnails
        copiedPath = demo.copied?.url.path
        autoCopy = demo.autoCopy
        todayCount = demo.todayCount
        now = demo.now
        frontDocument = demo.frontDocument
        if let folder = demo.folder { self.folder = folder }
        folderAvailable = demo.folderAvailable
        loginItem = demo.loginItem
    }
}

/// macOS hides notifications from the active app unless asked to show them, and this app
/// becomes active while the folder chooser is open.
private final class NotificationPresenter: NSObject, UNUserNotificationCenterDelegate {
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list]
    }
}
