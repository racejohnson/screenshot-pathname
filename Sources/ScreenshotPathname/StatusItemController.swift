import AppKit
import Observation

/// The menu-bar item: the crop marks and slash, with the slash dimmed while Auto Copy is
/// off, a check for a moment after each copy and a cross after a copy that found nothing.
/// Clicking it opens the panel; Option-clicking copies the path of the file in the front window.
@MainActor
final class StatusItemController: NSObject {
    enum Face: Equatable {
        case on, paused, copied, missed
    }

    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let model: AppModel
    private let panel: PanelController

    init(model: AppModel, panel: PanelController) {
        self.model = model
        self.panel = panel
        super.init()

        guard let button = item.button else { return }
        button.target = self
        button.action = #selector(clicked(_:))
        // On mouse down, like the system's own menu-bar items, so the toggle and the
        // panel's outside-click monitor see the same moment.
        button.sendAction(on: [.leftMouseDown, .rightMouseDown])
        panel.onVisibilityChange = { [weak button] isVisible in
            button?.highlight(isVisible)
        }
        Task { [weak self, model] in
            for await face in Observations({ Self.face(of: model) }) {
                self?.show(face)
            }
        }
    }

    static func face(of model: AppModel) -> Face {
        face(copied: model.justCopied, missed: model.justMissed, autoCopy: model.autoCopy)
    }

    /// A copy's answer outranks the standing state, so the ✓ or ✕ shows even with Auto Copy off.
    nonisolated static func face(copied: Bool, missed: Bool, autoCopy: Bool) -> Face {
        copied ? .copied : missed ? .missed : autoCopy ? .on : .paused
    }

    static func image(for face: Face) -> NSImage {
        switch face {
        case .copied: return symbol("checkmark")
        case .missed: return symbol("xmark")
        case .on, .paused: break
        }
        // 18 pt template images from Assets.car; SF Symbols when run outside the app bundle (swift run).
        if let image = NSImage(named: face == .on ? "MenuBarIcon" : "MenuBarIconPaused") {
            image.isTemplate = true
            return image
        }
        return NSImage(systemSymbolName: face == .on ? "doc.on.clipboard" : "doc", accessibilityDescription: nil) ?? NSImage()
    }

    /// On the glyph's 18 pt canvas, so the item keeps its width and the menu bar doesn't shift.
    private static func symbol(_ name: String) -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { rect in
            guard let symbol = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(pointSize: 13, weight: .semibold)) else { return false }
            let size = symbol.size
            symbol.draw(in: NSRect(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2, width: size.width, height: size.height))
            return true
        }
        image.isTemplate = true
        return image
    }

    @objc private func clicked(_ sender: NSStatusBarButton) {
        // A click on a status item does not activate this app, so the user's app is still in front.
        if NSApp.currentEvent?.modifierFlags.contains(.option) == true {
            model.copyFrontDocument()
            // macOS's request would open under an open panel.
            if model.frontDocument == .needsAccess { panel.close() }
            return
        }
        panel.toggle(below: sender)
    }

    private func show(_ face: Face) {
        guard let button = item.button else { return }
        button.image = Self.image(for: face)
        let state = switch face {
        case .on: "Auto Copy on"
        case .paused: "Auto Copy off"
        case .copied: "Path copied"
        case .missed: "Nothing to copy"
        }
        button.toolTip = "Screenshot Pathname · \(state)"
        button.setAccessibilityLabel("Screenshot Pathname. \(state)")
    }
}
