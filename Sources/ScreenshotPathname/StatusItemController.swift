import AppKit
import Observation

/// The menu-bar item: the crop marks and slash, with the slash dimmed while Auto Copy is
/// off and a check for a moment after each copy. Clicking it opens the panel.
@MainActor
final class StatusItemController: NSObject {
    enum Face: Equatable {
        case on, paused, copied
    }

    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let panel: PanelController

    init(model: AppModel, panel: PanelController) {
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
        model.justCopied ? .copied : model.autoCopy ? .on : .paused
    }

    static func image(for face: Face) -> NSImage {
        if face == .copied {
            // On the glyph's 18 pt canvas, so the item keeps its width and the menu bar doesn't shift.
            let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { rect in
                guard let symbol = NSImage(systemSymbolName: "checkmark", accessibilityDescription: nil)?
                    .withSymbolConfiguration(.init(pointSize: 13, weight: .semibold)) else { return false }
                let size = symbol.size
                symbol.draw(in: NSRect(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2, width: size.width, height: size.height))
                return true
            }
            image.isTemplate = true
            return image
        }
        // 18 pt template images from Assets.car; SF Symbols when run outside the app bundle (swift run).
        if let image = NSImage(named: face == .on ? "MenuBarIcon" : "MenuBarIconPaused") {
            image.isTemplate = true
            return image
        }
        return NSImage(systemSymbolName: face == .on ? "doc.on.clipboard" : "doc", accessibilityDescription: nil) ?? NSImage()
    }

    @objc private func clicked(_ sender: NSStatusBarButton) {
        panel.toggle(below: sender)
    }

    private func show(_ face: Face) {
        guard let button = item.button else { return }
        button.image = Self.image(for: face)
        let state = switch face {
        case .on: "Auto Copy on"
        case .paused: "Auto Copy off"
        case .copied: "Path copied"
        }
        button.toolTip = "Screenshot Pathname · \(state)"
        button.setAccessibilityLabel("Screenshot Pathname. \(state)")
    }
}
