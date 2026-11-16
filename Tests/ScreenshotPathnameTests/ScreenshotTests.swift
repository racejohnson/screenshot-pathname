import CoreServices
import Foundation
import Testing
@testable import ScreenshotPathname

@Suite struct ScreenshotTests {
    let folder = "/Users/test/Screenshots"
    let now = Date(timeIntervalSinceReferenceDate: 800_000_000)
    let created = FSEventStreamEventFlags(kFSEventStreamEventFlagItemCreated | kFSEventStreamEventFlagItemIsFile)
    let renamed = FSEventStreamEventFlags(kFSEventStreamEventFlagItemRenamed | kFSEventStreamEventFlagItemIsFile)

    func isNew(
        _ name: String,
        flags: FSEventStreamEventFlags? = nil,
        in directory: String? = nil,
        age: TimeInterval? = 1
    ) -> Bool {
        Screenshot.isNew(
            path: (directory ?? folder) + "/" + name,
            flags: flags ?? created,
            in: folder,
            created: age.map { now.addingTimeInterval(-$0) },
            now: now
        )
    }

    @Test func acceptsRealScreenshotNames() {
        #expect(isNew("Screenshot 2026-11-08 at 1.23.45\u{202F}PM.png"))
        #expect(isNew("CleanShot-2026-11-08-130635.png"))
        #expect(isNew("CleanShot 2026-11-08 at 10.11.12 AM@2x.png", flags: renamed))
        #expect(isNew("CleanShot 2026-11-08 at 10.11.12-beautified.png"))
    }

    @Test func rejectsHiddenTempFile() {
        #expect(!isNew(".Screenshot 2026-11-08 at 1.23.45\u{202F}PM.png"))
    }

    @Test func rejectsRenameAway() {
        // The old name of a rename: the path is gone, so there is no creation date.
        #expect(!isNew("Screenshot.png", flags: renamed, age: nil))
    }

    @Test func rejectsSubfolder() {
        #expect(!isNew("Screenshot.png", in: folder + "/Archive"))
        #expect(!isNew("Screenshot.png", in: "/Users/test"))
    }

    @Test func rejectsOldFile() {
        #expect(!isNew("Screenshot.png", flags: renamed, age: 3600))
        #expect(!isNew("Screenshot.png", age: Screenshot.maxAge))
    }

    @Test func rejectsWrongExtension() {
        #expect(!isNew("Screen Recording 2026-11-08 at 1.23.45\u{202F}PM.mov"))
        #expect(!isNew("download.webp"))
        #expect(!isNew("notes.txt"))
        #expect(!isNew("png"))
    }

    @Test func acceptsUppercaseExtension() {
        #expect(isNew("IMG_0001.PNG"))
        #expect(isNew("photo.HeIc"))
    }

    @Test func acceptsAnyEventForAFile() {
        // CleanShot's clone: the first event has no Created flag.
        #expect(isNew("CleanShot-2026-11-08-143030.png", flags: FSEventStreamEventFlags(
            kFSEventStreamEventFlagItemCloned | kFSEventStreamEventFlagItemIsFile)))
        #expect(!isNew("Screenshot.png", flags: FSEventStreamEventFlags(
            kFSEventStreamEventFlagItemCreated | kFSEventStreamEventFlagItemIsDir)))
    }

    @Test func listsImagesNewestFirst() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("ScreenshotPathnameTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        for (index, name) in ["a.png", "b.jpg", "c.txt", ".d.png"].enumerated() {
            let url = directory.appendingPathComponent(name)
            try Data().write(to: url)
            try FileManager.default.setAttributes(
                [.creationDate: Date(timeIntervalSinceNow: Double(index * 60))], ofItemAtPath: url.path)
        }
        #expect(Screenshot.list(in: directory).map(\.url.lastPathComponent) == ["b.jpg", "a.png"])
        #expect(Screenshot.list(in: directory.appendingPathComponent("missing")).isEmpty)
    }

    @Test func saysWhenAScreenshotWasTaken() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))
        let locale = Locale(identifier: "en_US")
        // 15 Nov 2026, 3:24 PM.
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 15, hour: 15, minute: 24)))
        func when(_ ago: TimeInterval) -> String {
            // The time of day is written with a narrow no-break space before AM and PM.
            Screenshot.when(now.addingTimeInterval(-ago), now: now, calendar: calendar, locale: locale)
                .replacingOccurrences(of: "\u{202F}", with: " ")
        }
        #expect(when(0) == "Just now")
        #expect(when(59) == "Just now")
        #expect(when(60) == "1 minute ago")
        #expect(when(5 * 60 + 30) == "5 minutes ago")
        #expect(when(3600) == "2:24 PM")
        #expect(when(15 * 3600) == "12:24 AM")
        #expect(when(16 * 3600) == "Yesterday, 11:24 PM")
        #expect(when(3 * 86400) == "Nov 12 at 3:24 PM")
    }
}
