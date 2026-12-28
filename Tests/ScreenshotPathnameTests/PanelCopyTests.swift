import Foundation
import Testing
@testable import ScreenshotPathname

@MainActor
struct PanelCopyTests {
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
