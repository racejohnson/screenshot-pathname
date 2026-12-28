import Foundation
import SwiftUI
import Testing
@testable import ScreenshotPathname

@MainActor
struct PanelCopyTests {
    @Test func contentFitsForLongPathsAndSetup() {
        let model = AppModel(isDemo: true)
        let now = Date()
        let folder = model.folder.appendingPathComponent(String(repeating: "An exceptionally long folder name/", count: 6))
        let url = folder.appendingPathComponent(String(repeating: "long filename ", count: 6) + ".png")
        let screenshot = Screenshot(url: url, created: now, modified: now)
        let documents: [FrontDocument] = [.file(url), .none(appName: "Safari"), .needsAccess]
        for document in documents {
            for available in [true, false] {
                model.show(.init(
                    recent: available ? [screenshot] : [], thumbnails: [:], copied: nil,
                    todayCount: 1, now: now, frontDocument: document, folder: folder, folderAvailable: available
                ))
                let content = PanelView(model: model, close: {})
                let size = NSHostingView(rootView: content).fittingSize
                #expect(size.width == PanelMetrics.width)
                #expect(size.height > PanelMetrics.rowHeight)
            }
        }
    }

    @Test func selectionFollowsTheCopiedPathAndClearsOnReopen() {
        let model = AppModel(isDemo: true)
        let now = Date()
        let first = Screenshot(url: model.folder.appendingPathComponent("Newest.png"), created: now, modified: now)
        let second = Screenshot(url: model.folder.appendingPathComponent("Older.png"), created: now.addingTimeInterval(-120), modified: now)
        let file = URL(fileURLWithPath: "/Documents/Example.pdf")
        model.show(.init(recent: [first, second], thumbnails: [:], copied: nil, todayCount: 2, now: now, frontDocument: .file(file)))

        model.panelDidOpen()
        #expect(model.featured == first)
        model.copy(second)
        #expect(model.isCopied(second))
        #expect(model.featured == second)
        model.copyCapturedDocument()
        #expect(model.isCopied(file))
        #expect(!model.isCopied(second))
        model.panelDidClose()
        model.panelDidOpen()
        #expect(model.copiedPath == nil)
        #expect(model.featured == first)
    }
}
