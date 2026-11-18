import CoreGraphics
import Foundation
import os

/// Watches for Option-clicks everywhere. A click on something `file` knows is swallowed and
/// handed to `copy`; every other click passes through untouched. Held for as long as this object lives.
@MainActor
final class OptionClickTap {
    private static let logger = Logger(subsystem: "com.racejohnson.ScreenshotPathname", category: "click")

    /// Marks a mouse-down this tap posted itself, so it passes through instead of being resolved again.
    private static let replayMarker: Int64 = 0x5350_7468 // 'SPth'

    /// A swallowed mouse-down waiting for its mouse-up.
    private struct Pending {
        let url: URL
        let location: CGPoint
        let down: CGEvent
    }

    private let file: @MainActor (CGPoint) -> URL?
    private let copy: @MainActor (URL) -> Void
    private var pending: Pending?
    // Written once in init, read by the callback and by deinit, which Swift 6 makes nonisolated.
    nonisolated(unsafe) private var tap: CFMachPort?
    nonisolated(unsafe) private var source: CFRunLoopSource?

    /// Nil when macOS refuses the tap, which it does without Accessibility access.
    init?(file: @escaping @MainActor (CGPoint) -> URL?, copy: @escaping @MainActor (URL) -> Void) {
        self.file = file
        self.copy = copy
        let mask = [CGEventType.leftMouseDown, .leftMouseUp, .leftMouseDragged]
            .reduce(CGEventMask(0)) { $0 | CGEventMask(1) << $1.rawValue }
        // Unretained: the tap is invalidated in deinit, so it never outlives self.
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: { _, type, event, userInfo in
                guard let userInfo else { return Unmanaged.passUnretained(event) }
                // The run loop source is on the main run loop, so this runs on the main thread.
                let pass = MainActor.assumeIsolated {
                    Unmanaged<OptionClickTap>.fromOpaque(userInfo).takeUnretainedValue().handle(type, event)
                }
                return pass ? Unmanaged.passUnretained(event) : nil
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            Self.logger.error("CGEvent.tapCreate failed; Accessibility access is probably missing")
            return nil
        }
        guard let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0) else {
            Self.logger.error("CFMachPortCreateRunLoopSource failed")
            CFMachPortInvalidate(tap)
            return nil
        }
        self.tap = tap
        self.source = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    deinit {
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap { CFMachPortInvalidate(tap) }
    }

    /// True when only Option is held among Command, Control, Shift and Option; Caps Lock, Fn and the like don't count.
    nonisolated static func isOptionClick(_ flags: CGEventFlags) -> Bool {
        flags.intersection([.maskCommand, .maskControl, .maskShift, .maskAlternate]) == .maskAlternate
    }

    /// True once the pointer has moved more than 4 points from where the button went down.
    nonisolated static func isDrag(from start: CGPoint, to end: CGPoint) -> Bool {
        hypot(end.x - start.x, end.y - start.y) > 4
    }

    /// Returns whether the event passes through; false swallows it.
    // This sees every left click and drag on the Mac, so the common cases return first.
    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        switch type {
        case .leftMouseDown:
            if event.getIntegerValueField(.eventSourceUserData) == Self.replayMarker { return true }
            guard Self.isOptionClick(event.flags) else {
                pending = nil
                return true
            }
            pending = nil
            let location = event.location
            guard let url = file(location), let down = event.copy() else { return true }
            down.setIntegerValueField(.eventSourceUserData, value: Self.replayMarker)
            pending = Pending(url: url, location: location, down: down)
            Self.logger.debug("Option-click on a file; waiting for mouse-up")
            return false

        case .leftMouseUp:
            guard let pending else { return true }
            self.pending = nil
            copy(pending.url)
            return false

        case .leftMouseDragged:
            guard let pending else { return true }
            guard Self.isDrag(from: pending.location, to: event.location) else { return false }
            // A drag, not a click: replay the down so Finder's Option-drag (copy the file) still works.
            // This drag is swallowed so the replayed down arrives before the next one.
            self.pending = nil
            pending.down.post(tap: .cgSessionEventTap)
            Self.logger.debug("Option-click became a drag; replayed mouse-down")
            return false

        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            pending = nil
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            Self.logger.notice("Event tap was disabled (\(type.rawValue)); re-enabled")
            return true

        default:
            return true
        }
    }
}
