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
        if let flag = arguments.firstIndex(of: "--readme"), arguments.indices.contains(flag + 1) {
            ReadmePictures.write(to: URL(fileURLWithPath: arguments[flag + 1]))
            NSApp.terminate(nil)
            return
        }
        let model = AppModel()
        statusItem = StatusItemController(model: model, panel: PanelController(model: model))
    }
}
