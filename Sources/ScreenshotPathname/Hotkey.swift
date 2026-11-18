import Carbon.HIToolbox
import os

/// A system-wide keyboard shortcut, held for as long as this object lives.
@MainActor
final class Hotkey {
    /// ⌥C, beside ⌘C: one copies the thing, the other its path. It takes ç off that key
    /// while the app runs. Nil when macOS refuses the registration.
    static func copyDocumentPath(action: @escaping @MainActor () -> Void) -> Hotkey? {
        let hotkey = Hotkey(id: EventHotKeyID(signature: 0x5350_7468, id: 1), action: action) // 'SPth'
        return hotkey.register(keyCode: kVK_ANSI_C, modifiers: optionKey) ? hotkey : nil
    }

    /// The shortcut as the panel shows it: "⌥C".
    static let copyDocumentPathLabel = "⌥C"

    private static let logger = Logger(subsystem: "com.racejohnson.ScreenshotPathname", category: "hotkey")

    private let id: EventHotKeyID
    private let action: @MainActor () -> Void
    // Written once during registration, read only by deinit, which Swift 6 makes nonisolated.
    nonisolated(unsafe) private var hotKeyRef: EventHotKeyRef?
    nonisolated(unsafe) private var handlerRef: EventHandlerRef?

    private init(id: EventHotKeyID, action: @escaping @MainActor () -> Void) {
        self.id = id
        self.action = action
    }

    deinit {
        if let hotKeyRef { UnregisterEventHotKey(hotKeyRef) }
        if let handlerRef { RemoveEventHandler(handlerRef) }
    }

    private func register(keyCode: Int, modifiers: Int) -> Bool {
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        // Unretained: the handler is removed in deinit, so it never outlives self.
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, userData in
                guard let event, let userData else { return OSStatus(eventNotHandledErr) }
                var pressed = EventHotKeyID()
                let read = GetEventParameter(
                    event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                    nil, MemoryLayout<EventHotKeyID>.size, nil, &pressed
                )
                guard read == noErr else { return read }
                // Carbon delivers hot key events on the main thread.
                return MainActor.assumeIsolated {
                    let hotkey = Unmanaged<Hotkey>.fromOpaque(userData).takeUnretainedValue()
                    guard pressed.signature == hotkey.id.signature, pressed.id == hotkey.id.id else {
                        return OSStatus(eventNotHandledErr)
                    }
                    hotkey.action()
                    return noErr
                }
            },
            1, &eventType, Unmanaged.passUnretained(self).toOpaque(), &handlerRef
        )
        guard status == noErr else {
            Self.logger.error("InstallEventHandler failed: \(status)")
            return false
        }
        let registered = RegisterEventHotKey(
            UInt32(keyCode), UInt32(modifiers), id, GetApplicationEventTarget(), 0, &hotKeyRef
        )
        guard registered == noErr else {
            Self.logger.error("RegisterEventHotKey failed: \(registered)")
            return false
        }
        return true
    }
}
