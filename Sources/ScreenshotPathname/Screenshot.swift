import CoreServices
import Foundation

/// A screenshot file, and the rules for what counts as one, kept pure so every clause is unit tested.
struct Screenshot: Identifiable, Hashable {
    let url: URL
    let created: Date
    /// Changes when the file is saved over in place (marked up, cropped), which its path and
    /// creation date do not show.
    let modified: Date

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
            includingPropertiesForKeys: [.creationDateKey, .contentModificationDateKey],
            options: .skipsHiddenFiles
        )) ?? []
        return files
            .filter { isImage(named: $0.lastPathComponent) }
            .map { url in
                let dates = try? url.resourceValues(forKeys: [.creationDateKey, .contentModificationDateKey])
                return Screenshot(
                    url: url,
                    created: dates?.creationDate ?? .distantPast,
                    modified: dates?.contentModificationDate ?? .distantPast
                )
            }
            .sorted { $0.created > $1.created }
    }

    /// When a screenshot was taken, as its row says it: "Just now", "5 minutes ago", then the
    /// time of day, with "Yesterday" or the date in front once it is no longer today, and the
    /// year once it is no longer this year. A date ahead of the clock gets its time of day.
    static func when(_ created: Date, now: Date, calendar: Calendar = .current, locale: Locale = .current) -> String {
        let seconds = now.timeIntervalSince(created)
        if abs(seconds) < 60 { return "Just now" }
        if seconds > 0, seconds < 3600 {
            let minutes = Int(seconds / 60)
            return minutes == 1 ? "1 minute ago" : "\(minutes) minutes ago"
        }
        // The words around it are English, so the date's words are too. The region keeps its
        // say over 12- or 24-hour time.
        var english = Locale.Components(locale: locale)
        english.languageComponents.languageCode = .english
        english.hourCycle = locale.hourCycle
        let time = Date.FormatStyle(
            date: .omitted, time: .shortened, locale: Locale(components: english), calendar: calendar, timeZone: calendar.timeZone
        )
        if calendar.isDate(created, inSameDayAs: now) { return created.formatted(time) }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(created, inSameDayAs: yesterday) {
            return "Yesterday, \(created.formatted(time))"
        }
        let date = time.month(.abbreviated).day()
        return created.formatted(calendar.isDate(created, equalTo: now, toGranularity: .year) ? date : date.year())
    }

    /// The panel footer's line: whether the folder is watched, then how many screenshots are from today.
    static func summary(watching: Bool, hasAny: Bool, today: Int) -> String {
        if !watching { return "Not watching" }
        if !hasAny { return "Watching for screenshots" }
        switch today {
        case 0: return "None today"
        case 1: return "1 screenshot today"
        default: return "\(today) screenshots today"
        }
    }
}
