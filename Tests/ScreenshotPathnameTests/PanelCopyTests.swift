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

    @Test func numbersFollowTheCurrentOrderAndIgnoreUnusedSlots() {
        let model = AppModel(isDemo: true)
        let now = Date()
        let files = (1...4).map {
            Screenshot(url: model.folder.appendingPathComponent("Shot \($0).png"), created: now, modified: now)
        }
        model.show(.init(recent: files, thumbnails: [:], copied: nil, todayCount: 4, now: now))
        for (index, file) in files.enumerated() {
            #expect(model.chooseShortcut(index + 1))
            #expect(model.isCopied(file))
            #expect(model.featured == .screenshot(file))
        }
        model.show(.init(recent: [files[2]], thumbnails: [:], copied: nil, todayCount: 1, now: now))
        #expect(!model.chooseShortcut(0))
        #expect(!model.chooseShortcut(2))
        #expect(model.copiedPath == nil)
        #expect(model.chooseShortcut(1))
        #expect(model.isCopied(files[2]))
    }

    @Test func frontFileCanFillAnEmptyBarAndNeverCopiesADifferentFile() {
        let model = AppModel(isDemo: true)
        let file = URL(fileURLWithPath: "/Documents/Only file.pdf")
        let stale = URL(fileURLWithPath: "/Documents/Stale.pdf")
        model.show(.init(recent: [], thumbnails: [:], copied: nil, todayCount: 0, now: Date(), frontDocument: .file(file)))
        #expect(model.featured == nil)
        model.copyFeatured(.frontFile(stale))
        #expect(model.copiedPath == nil)
        model.copyCapturedDocument()
        #expect(model.featured?.url == file)
        model.panelDidClose()
        model.panelDidOpen()
        #expect(model.featured == nil)
    }

    @Test func selectionFollowsTheCopiedPathAndClearsOnReopen() {
        let model = AppModel(isDemo: true)
        let now = Date()
        let first = Screenshot(url: model.folder.appendingPathComponent("Newest.png"), created: now, modified: now)
        let second = Screenshot(url: model.folder.appendingPathComponent("Older.png"), created: now.addingTimeInterval(-120), modified: now)
        let file = URL(fileURLWithPath: "/Documents/Example.pdf")
        model.show(.init(recent: [first, second], thumbnails: [:], copied: nil, todayCount: 2, now: now, frontDocument: .file(file)))

        model.panelDidOpen()
        #expect(model.featured == .screenshot(first))
        model.copyFeatured(.screenshot(second))
        #expect(model.isCopied(second))
        #expect(model.featured == .screenshot(second))
        let size = NSHostingView(rootView: PanelView(model: model, close: {})).fittingSize
        model.copyCapturedDocument()
        #expect(NSHostingView(rootView: PanelView(model: model, close: {})).fittingSize == size)
        #expect(model.isCopied(file))
        #expect(model.featured == .frontFile(file))
        model.copyFeatured(.frontFile(file))
        #expect(model.isCopied(file))
        #expect(!model.isCopied(second))
        model.panelDidClose()
        model.panelDidOpen()
        #expect(model.copiedPath == nil)
        #expect(model.featured == .screenshot(first))
    }
}
