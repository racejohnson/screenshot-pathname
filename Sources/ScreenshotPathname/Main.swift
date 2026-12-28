import AppKit

@main
@MainActor
enum ScreenshotPathnameMain {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: StatusItemController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // `--readme <folder>` draws the README's pictures from made-up screenshots and quits.
        let arguments = CommandLine.arguments
        if let flag = arguments.firstIndex(of: "--readme") {
            // Without its folder, or when a picture could not be written, quit with an error
            // rather than start the app or let the script report success.
            guard arguments.indices.contains(flag + 1),
                  ReadmePictures.write(to: URL(fileURLWithPath: arguments[flag + 1])) else { exit(1) }
            NSApp.terminate(nil)
            return
        }
        // Two copies would both copy each path. Info.plist's LSMultipleInstancesProhibited only
        // covers launches through Launch Services, not `swift run` or the bare binary.
        if NSRunningApplication.runningApplications(withBundleIdentifier: "com.racejohnson.ScreenshotPathname")
            .contains(where: { $0 != .current }) {
            NSApp.terminate(nil)
            return
        }
        let model = AppModel()
        statusItem = StatusItemController(model: model, panel: PanelController(model: model))
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        statusItem?.showPanel()
        return false
    }
}
