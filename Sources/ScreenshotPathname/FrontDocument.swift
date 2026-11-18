import AppKit
import ApplicationServices
import os

/// What the window the user is working in has open.
enum FrontDocument: Equatable {
    /// A saved file on this Mac.
    case file(URL)
    /// Nothing to copy: no window, an unsaved document, or a web page. `appName` is the app's display name, for the panel's text.
    case none(appName: String?)
    /// macOS has not been told this app may read other apps' windows (Accessibility).
    case needsAccess

    private static let logger = Logger(subsystem: "com.racejohnson.ScreenshotPathname", category: "document")
    /// A hung app would otherwise block the menu bar for Accessibility's default of about 6 s.
    private static let messagingTimeout: Float = 0.25

    /// Pure rule: the Accessibility document value as a local file URL, or nil.
    /// Apps report a file URL (`file:///Users/me/A%20B.pdf`), sometimes a bare POSIX path;
    /// browsers report the page's web address, which is not a file.
    static func fileURL(fromAXDocument value: String?) -> URL? {
        guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else {
            return nil
        }
        let path: String
        if value.hasPrefix("/") {
            path = value
        } else {
            guard let url = URL(string: value), url.isFileURL else { return nil }
            // file://localhost/… is this Mac; any other host would be someone else's disk.
            if let host = url.host(), !host.isEmpty, host.lowercased() != "localhost" { return nil }
            path = url.path(percentEncoded: false)
        }
        let file = URL(fileURLWithPath: path).standardizedFileURL
        // The root alone names no file, however it is spelled.
        guard path.hasPrefix("/"), file.path != "/" else { return nil }
        return file
    }

    /// Reads `app`'s focused window, else its main window. Never prompts.
    @MainActor static func read(from app: NSRunningApplication?) -> FrontDocument {
        guard AXIsProcessTrusted() else { return .needsAccess }
        guard let app, app.processIdentifier != ProcessInfo.processInfo.processIdentifier else {
            return .none(appName: nil)
        }
        let appName = app.localizedName
        let element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(element, messagingTimeout)

        for attribute in [kAXFocusedWindowAttribute, kAXMainWindowAttribute] {
            guard let window = window(of: element, attribute: attribute as CFString) else { continue }
            var value: CFTypeRef?
            let error = AXUIElementCopyAttributeValue(window, kAXDocumentAttribute as CFString, &value)
            guard error == .success else {
                logger.debug("No document in \(appName ?? "?", privacy: .public): \(error.rawValue)")
                continue
            }
            if let url = fileURL(fromAXDocument: value as? String) {
                logger.debug("Document in \(appName ?? "?", privacy: .public): \(url.lastPathComponent, privacy: .private)")
                return .file(url)
            }
        }
        return .none(appName: appName)
    }

    /// Whether this app may read other apps' windows. Never prompts.
    @MainActor static var hasAccess: Bool { AXIsProcessTrusted() }

    /// Shows macOS's own Accessibility request (it adds the app to the list in System Settings).
    @MainActor static func requestAccess() {
        // The literal key: kAXTrustedCheckOptionPrompt is a mutable global Swift 6 rejects.
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        let trusted = AXIsProcessTrustedWithOptions(options)
        logger.info("Asked for Accessibility access; trusted: \(trusted, privacy: .public)")
    }

    private static func window(of app: AXUIElement, attribute: CFString) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, attribute, &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID()
        else { return nil }
        let window = unsafeDowncast(value, to: AXUIElement.self)
        // The timeout belongs to each element, so the app's does not cover its window.
        AXUIElementSetMessagingTimeout(window, messagingTimeout)
        return window
    }
}
