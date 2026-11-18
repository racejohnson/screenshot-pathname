import Foundation
import Testing
@testable import ScreenshotPathname

@Suite struct FrontDocumentTests {
    func path(_ value: String?) -> String? {
        FrontDocument.fileURL(fromAXDocument: value)?.path
    }

    @Test func acceptsFileURL() {
        #expect(path("file:///Users/me/Downloads/Report.pdf") == "/Users/me/Downloads/Report.pdf")
    }

    @Test func decodesPercentEncoding() {
        #expect(path("file:///Users/me/Downloads/Some%20File.pdf") == "/Users/me/Downloads/Some File.pdf")
    }

    @Test func decodesNonASCII() {
        #expect(path("file:///Users/me/Caf%C3%A9/%E6%97%A5%E8%A8%98.md") == "/Users/me/Café/日記.md")
    }

    @Test func rejectsWebPages() {
        #expect(path("http://localhost:3000/") == nil)
        #expect(path("https://example.com/file.pdf") == nil)
    }

    @Test func rejectsNothing() {
        #expect(path(nil) == nil)
        #expect(path("") == nil)
        #expect(path("   ") == nil)
    }

    @Test func rejectsTheRootAlone() {
        #expect(path("/") == nil)
        #expect(path("//") == nil)
        #expect(path("file:///") == nil)
    }

    @Test func acceptsPlainAbsolutePath() {
        #expect(path("/Users/me/Notes/Plan.md") == "/Users/me/Notes/Plan.md")
        #expect(path("/Users/me/My Notes/Plan.md") == "/Users/me/My Notes/Plan.md")
    }

    @Test func rejectsRelativeJunk() {
        #expect(path("Notes/Plan.md") == nil)
        #expect(path("~/Notes/Plan.md") == nil)
        #expect(path("Untitled") == nil)
        #expect(path("file://") == nil)
        #expect(path("file:///") == nil)
    }

    @Test func acceptsLocalhostFileURL() {
        #expect(path("file://localhost/Users/me/Report.pdf") == "/Users/me/Report.pdf")
    }

    @Test func rejectsOtherHosts() {
        #expect(path("file://server/Users/me/Report.pdf") == nil)
    }
}
