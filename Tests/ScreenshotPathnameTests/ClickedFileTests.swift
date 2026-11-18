import Foundation
import Testing
@testable import ScreenshotPathname

@Suite struct ClickedFileTests {
    typealias Element = ClickedFile.Element

    func path(
        _ elements: [Element], rowURLs: [String] = [], isDock: Bool = false,
        named: (URL, String) -> URL? = { _, _ in nil }
    ) -> String? {
        ClickedFile.url(path: elements, rowURLs: rowURLs, isDock: isDock, named: named)?.path
    }

    /// The folder a Dock stack shows, as the stack's Dock item and list hold it.
    let stack = [
        Element(role: "AXList"),
        Element(role: "AXDockItem", subrole: "AXFolderDockItem", title: "Downloads",
                url: "file:///Users/me/Downloads/"),
        Element(role: "AXList"),
    ]

    @Test func findsAFinderIcon() {
        let icon = [
            Element(role: "AXImage", title: "Report.pdf", url: "file:///Users/me/Desktop/Report.pdf"),
            Element(role: "AXGroup"),
            Element(role: "AXScrollArea"),
        ]
        #expect(path(icon) == "/Users/me/Desktop/Report.pdf")
    }

    @Test func findsAListRowThroughItsCells() {
        let row = [
            Element(role: "AXTextField", title: "Report.pdf"),
            Element(role: "AXCell"),
            Element(role: "AXRow"),
            Element(role: "AXOutline"),
        ]
        #expect(path(row, rowURLs: ["file:///Users/me/Documents/Report.pdf"]) == "/Users/me/Documents/Report.pdf")
        #expect(path(row) == nil)
    }

    @Test func findsAURLOnAnAncestorCell() {
        let cell = [
            Element(role: "AXImage"),
            Element(role: "AXCell", url: "file:///Users/me/Documents/Plan%20B.md"),
            Element(role: "AXRow"),
            Element(role: "AXTable"),
        ]
        #expect(path(cell, rowURLs: ["file:///Users/me/Other.md"]) == "/Users/me/Documents/Plan B.md")
    }

    @Test func leavesDisclosureTrianglesAlone() {
        let triangle = [
            Element(role: "AXDisclosureTriangle", url: "file:///Users/me/Documents/"),
            Element(role: "AXCell"),
            Element(role: "AXRow"),
        ]
        #expect(path(triangle, rowURLs: ["file:///Users/me/Documents/"]) == nil)
        #expect(path([]) == nil)
    }

    @Test func findsADockStackItemByName() {
        var asked: (folder: String, title: String)?
        let item = [Element(role: "AXImage", title: "Report.pdf")] + stack
        let found = path(item, isDock: true) { folder, title in
            asked = (folder.path, title)
            return folder.appending(component: title)
        }
        #expect(found == "/Users/me/Downloads/Report.pdf")
        #expect(asked?.folder == "/Users/me/Downloads")
        #expect(asked?.title == "Report.pdf")
    }

    @Test func skipsTheStacksMoreInFinderItem() {
        let more = [Element(role: "AXImage", title: "117 More in Finder")] + stack
        #expect(path(more, isDock: true) == nil)
    }

    @Test func skipsDockStackItemsWithoutAName() {
        let item = [Element(role: "AXImage", title: "")] + stack
        #expect(path(item, isDock: true) { folder, title in folder.appending(component: title) } == nil)
    }

    @Test func neverTakesADockAppIcon() {
        let app = [
            Element(role: "AXDockItem", subrole: "AXApplicationDockItem", title: "Safari",
                    url: "file:///Applications/Safari.app/"),
            Element(role: "AXList"),
        ]
        #expect(path(app, isDock: true) == nil)
    }

    @Test func findsADockFolderOrDocument() {
        let folder = [stack[1], stack[2]]
        #expect(path(folder, isDock: true) == "/Users/me/Downloads")
        let document = [
            Element(role: "AXDockItem", subrole: "AXDocumentDockItem", title: "Notes.txt",
                    url: "file:///Users/me/Notes.txt"),
            Element(role: "AXList"),
        ]
        #expect(path(document, isDock: true) == "/Users/me/Notes.txt")
    }

    @Test func ignoresDockElementsThatAreNotStackItems() {
        // Outside the Dock this element would count; in the Dock only the stack rule applies.
        let other = [Element(role: "AXImage", title: "Report.pdf", url: "file:///Users/me/Report.pdf")]
        #expect(path(other, isDock: true) == nil)
    }

    @Test func rejectsWebAddresses() {
        let link = [
            Element(role: "AXLink", url: "https://example.com/Report.pdf"),
            Element(role: "AXGroup"),
        ]
        #expect(path(link, rowURLs: ["https://example.com/"]) == nil)
    }

    @Test func stopsAtTheFirstContainer() {
        let background = [
            Element(role: "AXScrollArea"),
            Element(role: "AXWindow", url: "file:///Users/me/Documents/"),
        ]
        #expect(path(background) == nil)
        let group = [
            Element(role: "AXGroup"),
            Element(role: "AXSplitGroup"),
            Element(role: "AXGroup", url: "file:///Users/me/Documents/"),
        ]
        #expect(path(group) == nil)
    }

    @Test func looksAtNoMoreThanEightElements() {
        let deep = Array(repeating: Element(role: "AXGroup"), count: 8)
            + [Element(role: "AXGroup", url: "file:///Users/me/Deep.txt")]
        #expect(path(deep) == nil)
        #expect(path(Array(deep.dropFirst())) == "/Users/me/Deep.txt")
    }

    // MARK: - Finding a stack item on disk

    func temporaryFolder() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("ClickedFileTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    /// Finder with extensions hidden, whatever this Mac's setting.
    func hidingExtensions(_ path: String) -> String {
        URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
    }

    @Test func namedFindsAnExactName() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        try Data().write(to: folder.appending(component: "Report.pdf"))

        let found = ClickedFile.file(in: folder, named: "Report.pdf")
        #expect(found?.lastPathComponent == "Report.pdf")
        #expect(found?.deletingLastPathComponent().standardizedFileURL == folder.standardizedFileURL)
    }

    @Test func namedFindsAHiddenExtension() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        try Data().write(to: folder.appending(component: "Report.pdf"))
        try Data().write(to: folder.appending(component: "Notes.txt"))

        let found = ClickedFile.file(in: folder, named: "Report", displayName: hidingExtensions)
        #expect(found?.lastPathComponent == "Report.pdf")
    }

    @Test func namedRefusesTwoFilesWithOneName() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        try Data().write(to: folder.appending(component: "Report.pdf"))
        try Data().write(to: folder.appending(component: "Report.docx"))

        #expect(ClickedFile.file(in: folder, named: "Report", displayName: hidingExtensions) == nil)
    }

    @Test func namedFindsNothing() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        try Data().write(to: folder.appending(component: "Report.pdf"))

        #expect(ClickedFile.file(in: folder, named: "117 More in Finder") == nil)
        #expect(ClickedFile.file(in: folder, named: "..") == nil)
        #expect(ClickedFile.file(in: folder.appending(component: "missing"), named: "Report.pdf") == nil)
    }
}
