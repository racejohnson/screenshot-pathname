import CoreServices
import Foundation

/// A screenshot file, and the rules for what counts as one, kept pure so every clause is unit tested.
struct Screenshot: Identifiable, Equatable {
    let url: URL
    let created: Date

    var id: String { url.path }

    static let extensions: Set<String> = ["png", "jpg", "jpeg", "heic", "heif", "tiff", "tif", "gif"]

    /// Moving or renaming an older file into the folder is not a new capture.
    static let maxAge: TimeInterval = 30

    /// A visible image file name. screencapture writes a hidden `.Screenshot…` file first.
    static func isImage(named name: String) -> Bool {
        !name.hasPrefix(".") && extensions.contains((name as NSString).pathExtension.lowercased())
    }

    /// Whether an FSEvents event points at a new screenshot in `folder`.
    /// The kind of event is not trusted: tools save by creating, renaming or cloning, and
    /// CleanShot's clone reports a first event without the Created flag. The file itself
    /// decides; the watcher skips paths it has already handled.
    /// - Parameter created: the file's creation date now, or nil when the path no longer
    ///   exists (removals and the old name in a rename report events too).
    static func isNew(
        path: String,
        flags: FSEventStreamEventFlags,
        in folder: String,
        created: Date?,
        now: Date
    ) -> Bool {
        let isFile = FSEventStreamEventFlags(kFSEventStreamEventFlagItemIsFile)
        guard flags & isFile != 0, let created else { return false }

        let url = URL(fileURLWithPath: path)
        // FSEvents is recursive; only direct children count.
        return url.deletingLastPathComponent().path == URL(fileURLWithPath: folder).path
            && isImage(named: url.lastPathComponent)
            && now.timeIntervalSince(created) < maxAge
    }

    /// Every screenshot in `folder`, newest first: one directory listing.
    static func list(in folder: URL) -> [Screenshot] {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: [.creationDateKey],
            options: .skipsHiddenFiles
        )) ?? []
        return files
            .filter { isImage(named: $0.lastPathComponent) }
            .map { Screenshot(url: $0, created: (try? $0.resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? .distantPast) }
            .sorted { $0.created > $1.created }
    }

    /// When a screenshot was taken, as its row says it: "Just now", "5 minutes ago", then the
    /// time of day, with "Yesterday" or the date in front once it is no longer today.
    static func when(_ created: Date, now: Date, calendar: Calendar = .current, locale: Locale = .current) -> String {
        let seconds = now.timeIntervalSince(created)
        if seconds < 60 { return "Just now" }
        if seconds < 3600 {
            let minutes = Int(seconds / 60)
            return minutes == 1 ? "1 minute ago" : "\(minutes) minutes ago"
        }
        let time = Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, calendar: calendar, timeZone: calendar.timeZone)
        if calendar.isDate(created, inSameDayAs: now) { return created.formatted(time) }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(created, inSameDayAs: yesterday) {
            return "Yesterday, \(created.formatted(time))"
        }
        return created.formatted(time.month(.abbreviated).day())
    }
}
