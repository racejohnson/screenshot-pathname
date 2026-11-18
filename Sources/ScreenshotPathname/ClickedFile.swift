import AppKit
import ApplicationServices
import os

/// The file an element on screen stands for: a Finder icon or row, an item in a Dock stack,
/// or the title bar of a window that has a saved document open.
enum ClickedFile {
    /// What Accessibility says about one element.
    struct Element: Equatable {
        var role: String
        var subrole: String?
        var title: String?
        /// Its AXURL, as the absolute string.
        var url: String?
        /// Its AXDocument; only windows have one.
        var document: String?
    }

    private static let logger = Logger(subsystem: "com.racejohnson.ScreenshotPathname", category: "click")
    /// A hung app would otherwise block for Accessibility's default of about 6 s.
    private static let messagingTimeout: Float = 0.25
    /// The click is read inside a mouse event tap, where any stall freezes the pointer's clicks.
    private static let budget: Duration = .milliseconds(500)
    private static let pathLimit = 8
    private static let subtreeDepth = 3
    private static let subtreeLimit = 40
    private static let selectionLevels = 6
    /// A window without a toolbar answers with itself for blank parts of its body too, so only its top counts.
    private static let titleBarHeight: CGFloat = 32
    /// A title or toolbar lower than this is something in the content, not the window's own bar.
    private static let toolbarDepth: CGFloat = 80

    /// Elements that hold many files: a URL beyond one belongs to something other than what was clicked.
    private static let containerRoles: Set<String> = [
        "AXWindow", "AXSheet", "AXScrollArea", "AXOutline", "AXTable", "AXList",
        "AXBrowser", "AXSplitGroup", "AXToolbar", "AXMenuBar", "AXApplication",
    ]

    /// Pure rule. `path` is the element under the pointer first, then its ancestors outward.
    /// `rowURLs` are the AXURL values found inside the list row the pointer is in (nearest first), empty outside a row.
    /// `belowWindowTop` is how far the pointer is below the top edge of the window it is in, in points (nil when unknown).
    /// `named` finds the file a Dock stack shows under a title inside a folder (nil when there is none).
    /// Last, outside the Dock, a click on a document window's title bar (its title or a blank part of its toolbar)
    /// stands for the window's document; its content, toolbar controls and window buttons never do.
    static func url(
        path: [Element], rowURLs: [String], isDock: Bool, belowWindowTop: CGFloat? = nil,
        named: (URL, String) -> URL?
    ) -> URL? {
        guard let first = path.first,
              // Finder's Option-click on a triangle expands every level; leave it alone.
              first.role != "AXDisclosureTriangle"
        else { return nil }
        if isDock { return dockURL(path: path, named: named) }

        for element in path.prefix(pathLimit) {
            if containerRoles.contains(element.role) { break }
            if let url = FrontDocument.fileURL(fromAXDocument: element.url) { return url }
        }
        if let url = rowURLs.lazy.compactMap({ FrontDocument.fileURL(fromAXDocument: $0) }).first { return url }
        return titleBarURL(path: path, belowWindowTop: belowWindowTop)
    }

    private static func titleBarURL(path: [Element], belowWindowTop: CGFloat?) -> URL? {
        guard let index = path.firstIndex(where: { $0.role == "AXWindow" }),
              path[index].subrole == "AXStandardWindow",
              let document = FrontDocument.fileURL(fromAXDocument: path[index].document)
        else { return nil }
        switch index {
        case 0:
            guard let belowWindowTop, (0...titleBarHeight).contains(belowWindowTop) else { return nil }
            return document
        case 1:
            // The title, or the toolbar itself where it has no control; never a button beside them.
            guard path[0].role == "AXStaticText" || path[0].role == "AXToolbar",
                  (belowWindowTop ?? 0) <= toolbarDepth
            else { return nil }
            return document
        default:
            return nil
        }
    }

    private static func dockURL(path: [Element], named: (URL, String) -> URL?) -> URL? {
        guard let item = path.first else { return nil }
        if item.role == "AXDockItem" {
            // An Option-click on an app icon hides the other apps; only folders and documents name a file.
            guard item.subrole == "AXFolderDockItem" || item.subrole == "AXDocumentDockItem" else { return nil }
            return FrontDocument.fileURL(fromAXDocument: item.url)
        }
        // A stack's items carry only their name; the stack's Dock item carries the folder.
        guard path.count >= 3,
              path[1].role == "AXList",
              path[2].role == "AXDockItem", path[2].subrole == "AXFolderDockItem",
              let folder = FrontDocument.fileURL(fromAXDocument: path[2].url),
              let title = item.title, !title.isEmpty
        else { return nil }
        return named(folder, title)
    }

    /// The item a Dock stack shows as `title` inside `folder`: `folder/title` when it exists, else the one item
    /// whose display name is `title` (Finder may hide extensions). Nil when there is none or more than one.
    /// `displayName` is replaceable because whether macOS hides an extension depends on the Mac's Finder settings.
    static func file(
        in folder: URL, named title: String,
        displayName: (String) -> String = { FileManager.default.displayName(atPath: $0) }
    ) -> URL? {
        let manager = FileManager.default
        if !title.contains("/"), title != ".", title != ".." {
            let exact = folder.appending(component: title)
            if manager.fileExists(atPath: exact.path(percentEncoded: false)) { return exact }
        }
        guard let names = try? manager.contentsOfDirectory(atPath: folder.path(percentEncoded: false)) else {
            return nil
        }
        // Finder shows ":" in a file name as "/". Only names starting with the title can hide an extension down to it,
        // so a large folder costs one display-name lookup per likely candidate, not per item.
        let prefix = title.replacing("/", with: ":")
        let matches = names.filter { name in
            name.hasPrefix(prefix)
                && displayName(folder.appending(component: name).path(percentEncoded: false)) == title
        }
        guard matches.count == 1, let name = matches.first else { return nil }
        return folder.appending(component: name)
    }

    /// The file at a screen point, in Quartz coordinates (top-left origin, as `CGEvent.location` gives). Never prompts.
    /// Nil without Accessibility access, for this app's own elements, and when the app under the pointer is too slow to answer.
    @MainActor static func file(at point: CGPoint) -> URL? {
        guard AXIsProcessTrusted() else { return nil }
        let reader = Reader()
        let systemWide = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(systemWide, messagingTimeout)

        var hitElement: AXUIElement?
        let error = AXUIElementCopyElementAtPosition(systemWide, Float(point.x), Float(point.y), &hitElement)
        guard error == .success, let hitElement else {
            logger.debug("Nothing under the pointer: \(error.rawValue)")
            return nil
        }
        // The system-wide element's timeout does not cover the elements it returns.
        AXUIElementSetMessagingTimeout(hitElement, messagingTimeout)

        var pid: pid_t = 0
        guard AXUIElementGetPid(hitElement, &pid) == .success,
              pid != ProcessInfo.processInfo.processIdentifier
        else { return nil }
        let isDock = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier == "com.apple.dock"

        var path: [Element] = []
        var windowTop: CGFloat?
        var row: AXUIElement?
        var current: AXUIElement? = hitElement
        // The element and up to `pathLimit` ancestors.
        while let element = current, path.count <= pathLimit {
            let attributes = [
                kAXRoleAttribute, kAXSubroleAttribute, kAXTitleAttribute, kAXDescriptionAttribute,
                kAXURLAttribute, kAXParentAttribute, kAXDocumentAttribute, kAXPositionAttribute,
            ]
            guard let values = reader.values(of: element, attributes) else {
                if reader.isOverBudget { return overBudget() }
                break
            }
            let title = string(values[2]).flatMap { $0.isEmpty ? nil : $0 } ?? string(values[3])
            let node = Element(role: string(values[0]) ?? "", subrole: string(values[1]), title: title,
                               url: urlString(values[4]), document: urlString(values[6]))
            path.append(node)
            if row == nil, node.role == "AXRow" { row = element }
            if windowTop == nil, node.role == "AXWindow" { windowTop = position(values[7])?.y }
            current = self.element(values[5])
        }

        var rowURLs: [String] = []
        if let row {
            guard let urls = urls(under: row, reader: reader) else { return overBudget() }
            rowURLs = urls
        }
        if reader.isOverBudget { return overBudget() }

        let belowWindowTop = windowTop.map { point.y - $0 }
        let url = ClickedFile.url(path: path, rowURLs: rowURLs, isDock: isDock, belowWindowTop: belowWindowTop) {
            file(in: $0, named: $1)
        }
        let roles = path.map(\.role).joined(separator: " < ")
        if let url {
            logger.debug("Clicked \(url.lastPathComponent, privacy: .private) via \(roles, privacy: .public)")
        } else {
            logger.debug("No file under the pointer: \(roles, privacy: .public)")
        }
        return url
    }

    /// The selected item in `app`'s focused list (Finder's selection), for the keyboard shortcut. Never prompts.
    @MainActor static func selectedFile(in app: NSRunningApplication?) -> URL? {
        guard let app, app.processIdentifier != ProcessInfo.processInfo.processIdentifier,
              AXIsProcessTrusted()
        else { return nil }
        let reader = Reader()
        let appElement = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(appElement, messagingTimeout)

        guard let focusedValues = reader.values(of: appElement, [kAXFocusedUIElementAttribute]),
              let focused = element(focusedValues[0])
        else {
            if reader.isOverBudget { return overBudget() }
            return nil
        }

        var current: AXUIElement? = focused
        for level in 0..<selectionLevels {
            guard let element = current,
                  let values = reader.values(of: element, [kAXURLAttribute, kAXParentAttribute])
            else { break }
            if level == 0, let url = FrontDocument.fileURL(fromAXDocument: urlString(values[0])) {
                logger.debug("Focused \(url.lastPathComponent, privacy: .private)")
                return url
            }
            let selected = reader.first(of: element, kAXSelectedChildrenAttribute)
                ?? reader.first(of: element, kAXSelectedRowsAttribute)
            if let selected {
                guard let urls = urls(under: selected, reader: reader) else { return overBudget() }
                if let url = urls.lazy.compactMap({ FrontDocument.fileURL(fromAXDocument: $0) }).first {
                    logger.debug("Selected \(url.lastPathComponent, privacy: .private)")
                    return url
                }
            }
            current = self.element(values[1])
        }
        if reader.isOverBudget { return overBudget() }
        logger.debug("No selected file in \(app.localizedName ?? "?", privacy: .public)")
        return nil
    }

    // MARK: - Reading

    private static func overBudget() -> URL? {
        logger.debug("The app under the pointer answered too slowly")
        return nil
    }

    /// The AXURLs of `root` and its descendants, breadth first, or nil when the budget ran out.
    private static func urls(under root: AXUIElement, reader: Reader) -> [String]? {
        var urls: [String] = []
        var queue: [(element: AXUIElement, depth: Int)] = [(root, 0)]
        var index = 0
        while index < queue.count, index < subtreeLimit {
            let (element, depth) = queue[index]
            index += 1
            guard let values = reader.values(of: element, [kAXURLAttribute, kAXChildrenAttribute]) else {
                if reader.isOverBudget { return nil }
                continue
            }
            if let url = urlString(values[0]) { urls.append(url) }
            if depth < subtreeDepth {
                queue += elements(values[1]).map { ($0, depth + 1) }
            }
        }
        return urls
    }

    /// Reads against one deadline, so a run of slow answers cannot add up past the budget.
    private struct Reader {
        let deadline = ContinuousClock.now + ClickedFile.budget

        var isOverBudget: Bool { ContinuousClock.now >= deadline }

        /// The attributes' values in order (an error value for any the element lacks), or nil.
        func values(of element: AXUIElement, _ attributes: [String]) -> [AnyObject]? {
            guard !isOverBudget else { return nil }
            var values: CFArray?
            let error = AXUIElementCopyMultipleAttributeValues(
                element, attributes as CFArray, AXCopyMultipleAttributeOptions(rawValue: 0), &values)
            guard error == .success, let values else { return nil }
            let list = values as [AnyObject]
            return list.count == attributes.count ? list : nil
        }

        /// The first element of an array attribute, without copying a selection of thousands.
        func first(of element: AXUIElement, _ attribute: String) -> AXUIElement? {
            guard !isOverBudget else { return nil }
            var values: CFArray?
            guard AXUIElementCopyAttributeValues(element, attribute as CFString, 0, 1, &values) == .success,
                  let values
            else { return nil }
            return (values as [AnyObject]).lazy.compactMap(ClickedFile.element).first
        }
    }

    private static func string(_ value: AnyObject) -> String? {
        guard CFGetTypeID(value) == CFStringGetTypeID() else { return nil }
        return unsafeDowncast(value, to: CFString.self) as String
    }

    /// AXURL arrives as a CFURL from most apps, as a string from some.
    private static func urlString(_ value: AnyObject) -> String? {
        if CFGetTypeID(value) == CFURLGetTypeID() {
            return (unsafeDowncast(value, to: CFURL.self) as URL).absoluteString
        }
        return string(value)
    }

    /// AXPosition, in the same top-left-origin space as the click.
    private static func position(_ value: AnyObject) -> CGPoint? {
        guard CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        let axValue = unsafeDowncast(value, to: AXValue.self)
        var point = CGPoint.zero
        guard AXValueGetType(axValue) == .cgPoint, AXValueGetValue(axValue, .cgPoint, &point) else { return nil }
        return point
    }

    private static func element(_ value: AnyObject) -> AXUIElement? {
        guard CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        let element = unsafeDowncast(value, to: AXUIElement.self)
        // The timeout belongs to each element, so its parent's does not cover it.
        AXUIElementSetMessagingTimeout(element, messagingTimeout)
        return element
    }

    private static func elements(_ value: AnyObject) -> [AXUIElement] {
        guard CFGetTypeID(value) == CFArrayGetTypeID() else { return [] }
        return (unsafeDowncast(value, to: CFArray.self) as [AnyObject]).compactMap(element)
    }
}
