import AppKit
import SwiftUI

/// The panel: the clipboard bar, the recent screenshots, the folder, the switches and a
/// quiet footer. Its sizes are Audio Priority's, so the two panels read as one family.
struct PanelView: View {
    let model: AppModel
    /// Puts the panel away, for actions that open a window of their own.
    let close: () -> Void

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 0) {
            if !model.folderAvailable {
                Banner(text: "Can’t find \(ScreenshotFolder.displayPath(model.folder)). Is its drive connected?")
            } else if !model.autoCopy {
                Banner(text: "Auto Copy is off. Click a screenshot to copy its path.")
            }

            ClipboardBar(model: model)
                .padding(.bottom, 6)

            SectionHeader(title: "Recent", hint: "click to copy its path")
            if model.recent.isEmpty {
                Text(model.folderAvailable ? "No screenshots yet" : "Nothing to show while the folder is away")
                    .font(.system(size: 12))
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 10)
                    .frame(height: ScreenshotRow.height)
            } else {
                VStack(spacing: 1) {
                    ForEach(model.recent) { screenshot in
                        ScreenshotRow(model: model, screenshot: screenshot)
                    }
                }
            }
            Rule()

            FolderRow(model: model, close: close)
            Rule()

            VStack(spacing: 8) {
                SwitchRow(
                    title: "Auto Copy",
                    hint: model.autoCopy ? "Each new screenshot’s path is copied" : "New screenshots are left alone",
                    isOn: $model.autoCopy
                )
                SwitchRow(title: "Notify on Copy", isOn: $model.notifyOnCopy)
                SwitchRow(title: "Open at Login", isOn: Binding(get: { model.opensAtLogin }, set: model.setOpensAtLogin))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 2)

            Rule()
            Footer(model: model)
        }
        .padding(10)
        .frame(width: 312)
        // The panel takes key focus without activating the app; without this its
        // controls would draw in the inactive (grey) style.
        .environment(\.controlActiveState, .key)
    }
}

// MARK: Colours

extension Color {
    /// The aqua of the app icon's slash, deep enough to carry white text; brighter in dark mode.
    static let onClipboard = dynamic(light: 0x0B84B0, dark: 0x1FA3D4)

    private static func dynamic(light: Int, dark: Int) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(
                srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: 1
            )
        })
    }
}

// MARK: Motion

@MainActor
enum Motion {
    /// The panel's one animation, or none when the user has asked macOS to reduce motion.
    static var glide: Animation? {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? nil : .snappy(duration: 0.2)
    }
}

// MARK: Small pieces

private struct Rule: View {
    var body: some View {
        Divider()
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
    }
}

private struct Banner: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 11.5))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(.primary.opacity(0.075)))
            .padding(.bottom, 8)
    }
}

private struct SectionHeader: View {
    let title: String
    let hint: String

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
            Spacer()
            Text(hint)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 10)
        .padding(.top, 2)
        .padding(.bottom, 3)
    }
}

private struct SwitchRow: View {
    let title: String
    var hint: String?
    @Binding var isOn: Bool
    @Environment(\.drawsForPictures) private var drawsSwitch

    var body: some View {
        let toggle = Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                if let hint {
                    Text(hint)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        if drawsSwitch {
            toggle.toggleStyle(DrawnSwitchStyle())
        } else {
            toggle.toggleStyle(.switch).controlSize(.mini)
        }
    }
}

extension EnvironmentValues {
    /// True in the README's off-screen pictures, where the system switch draws grey because
    /// its window is not the key window.
    @Entry var drawsForPictures = false
}

/// A stand-in for the system's mini switch as it looks in the open panel.
private struct DrawnSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack {
            configuration.label
            Capsule()
                .fill(configuration.isOn ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.primary.opacity(0.16)))
                .frame(width: 36, height: 17)
                .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                    Capsule()
                        .fill(.white)
                        .frame(width: 22, height: 13)
                        .shadow(color: .black.opacity(0.15), radius: 1, y: 0.5)
                        .padding(2)
                }
        }
    }
}

private struct Pill: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.primary)
            .padding(.horizontal, 9)
            .padding(.vertical, 2)
            .background(Capsule().fill(.background).shadow(color: .black.opacity(0.14), radius: 0.75, y: 0.5))
            .overlay(Capsule().strokeBorder(.primary.opacity(0.12), lineWidth: 0.5))
            .fixedSize()
    }
}

private struct Footer: View {
    let model: AppModel
    @State private var isHoveringQuit = false

    var body: some View {
        HStack(spacing: 0) {
            Text(summary)
                .foregroundStyle(.secondary)
            Spacer()
            Button("Quit") { NSApp.terminate(nil) }
                .buttonStyle(.plain)
                .foregroundStyle(isHoveringQuit ? .primary : .secondary)
                .onHover { isHoveringQuit = $0 }
                .help("Quit Screenshot Pathname (⌘Q)")
        }
        .font(.system(size: 11.5))
        .padding(.horizontal, 10)
        .padding(.bottom, 2)
    }

    private var summary: String {
        if !model.folderAvailable { return "Not watching" }
        if model.recent.isEmpty { return "Watching for screenshots" }
        switch model.todayCount {
        case 0: return "None today"
        case 1: return "1 screenshot today"
        default: return "\(model.todayCount) screenshots today"
        }
    }
}

// MARK: Clipboard bar

/// The capsule at the top, where Audio Priority has its level sliders. It holds the path
/// that is on the clipboard, filled white as a slider at full is; when no recent
/// screenshot is on the clipboard it offers the newest one instead.
private struct ClipboardBar: View {
    let model: AppModel
    @State private var isHovering = false

    var body: some View {
        let screenshot = model.featured
        let isFilled = screenshot.map(model.isOnClipboard) ?? false
        let path = screenshot.map { ScreenshotFolder.displayPath($0.url) }
        HStack(spacing: 8) {
            Image(systemName: screenshot == nil ? "photo" : isFilled ? "checkmark" : "doc.on.clipboard")
                .font(.system(size: 12, weight: .medium))
                .frame(width: 24)
            Text(path ?? (model.folderAvailable ? "No screenshots yet" : "Folder unavailable"))
                .font(.system(size: 11.5, weight: .medium))
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 4)
            if screenshot != nil {
                Text(isFilled ? "Copied" : "Copy")
                    .font(.system(size: 10.5, weight: .semibold))
                    .opacity(0.6)
            }
        }
        .padding(.leading, 8)
        .padding(.trailing, 11)
        .frame(height: 30)
        .frame(maxWidth: .infinity)
        // White in both appearances, as in Control Center. A plain colour, because
        // `.primary` goes grey on glass.
        .foregroundStyle(isFilled ? AnyShapeStyle(Color.black) : AnyShapeStyle(.primary))
        .background(Capsule().fill(isFilled ? AnyShapeStyle(Color.white.opacity(0.92)) : AnyShapeStyle(.primary.opacity(isHovering && screenshot != nil ? 0.12 : 0.08))))
        .contentShape(Capsule())
        .onHover { isHovering = $0 }
        .onTapGesture {
            if let screenshot { withAnimation(Motion.glide) { model.copy(screenshot) } }
        }
        // The path in full, since it is cut short in the bar.
        .help(screenshot.map { isFilled ? "On your clipboard: \($0.url.path)" : "Click to copy \($0.url.path)" } ?? "")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(screenshot.map { "\(isFilled ? "On your clipboard" : "Copy path"), \($0.url.lastPathComponent)" } ?? "No screenshots yet")
        .accessibilityAddTraits(screenshot == nil ? [] : .isButton)
    }
}

// MARK: Recent screenshots

private struct ScreenshotRow: View {
    static let height: CGFloat = 38

    let model: AppModel
    let screenshot: Screenshot

    @State private var isHovering = false
    @FocusState private var isFocused: Bool

    var body: some View {
        let isCurrent = model.isOnClipboard(screenshot)
        let when = Screenshot.when(screenshot.created, now: model.now)
        HStack(spacing: 8) {
            thumbnail(isCurrent: isCurrent)
            VStack(alignment: .leading, spacing: 0) {
                Text(when)
                    .font(.system(size: 13, weight: isCurrent ? .semibold : .medium))
                    .lineLimit(1)
                Text(screenshot.url.lastPathComponent)
                    .font(.system(size: 11))
                    .foregroundStyle(isCurrent ? AnyShapeStyle(.white.opacity(0.8)) : AnyShapeStyle(.secondary))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .foregroundStyle(isCurrent ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            Spacer(minLength: 2)
            if isCurrent {
                Image(systemName: "checkmark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white.opacity(0.9))
            }
        }
        // The right edge lines up with the headings, rules and switches.
        .padding(.leading, 8)
        .padding(.trailing, 10)
        .frame(height: Self.height)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(isCurrent ? AnyShapeStyle(Color.onClipboard) : AnyShapeStyle(.primary.opacity(isHovering || isFocused ? 0.055 : 0)))
        )
        .contentShape(Rectangle())
        .onHover { isHovering = $0 }
        .onTapGesture {
            // A click focuses the row; let go, so its fill does not outstay the pointer.
            isFocused = false
            withAnimation(Motion.glide) { model.copy(screenshot) }
        }
        .help(isCurrent ? "On your clipboard: \(screenshot.url.path)" : "Click to copy \(screenshot.url.path)")
        .contextMenu {
            Button("Copy Path") { model.copy(screenshot) }
            Button("Show in Finder") { model.showInFinder(screenshot) }
        }
        .focusable()
        .focused($isFocused)
        // No system focus ring: a click focuses the row, and the ring then reads as a
        // stray border. A focused row takes the hover fill instead.
        .focusEffectDisabled()
        .onKeyPress(keys: [.return, .space]) { _ in
            model.copy(screenshot)
            return .handled
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(when), \(screenshot.url.lastPathComponent)\(isCurrent ? ", on your clipboard" : "")")
        .accessibilityAddTraits(isCurrent ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(named: "Show in Finder") { model.showInFinder(screenshot) }
    }

    @ViewBuilder
    private func thumbnail(isCurrent: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 5, style: .continuous)
        Group {
            if let image = model.thumbnails[screenshot.id] {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                // Until Quick Look answers, or when it has no picture to give.
                Image(systemName: "photo")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(isCurrent ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(isCurrent ? AnyShapeStyle(.white.opacity(0.24)) : AnyShapeStyle(.primary.opacity(0.075)))
            }
        }
        .frame(width: 38, height: 26)
        .clipShape(shape)
        .overlay(shape.strokeBorder(isCurrent ? AnyShapeStyle(.white.opacity(0.5)) : AnyShapeStyle(.primary.opacity(0.14)), lineWidth: 0.5))
        .accessibilityHidden(true)
    }
}

// MARK: Folder

private struct FolderRow: View {
    let model: AppModel
    let close: () -> Void
    @Environment(\.drawsForPictures) private var drawsForPictures

    var body: some View {
        let path = ScreenshotFolder.displayPath(model.folder)
        HStack(spacing: 8) {
            Image(systemName: model.folderAvailable ? "folder.fill" : "folder.badge.questionmark")
                .font(.system(size: 10, weight: .semibold))
                .frame(width: 26, height: 26)
                .background(Circle().fill(.primary.opacity(0.075)))
                .opacity(model.folderAvailable ? 1 : 0.42)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(path)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                    .truncationMode(.head)
                    .opacity(model.folderAvailable ? 1 : 0.42)
                if model.folderAvailable {
                    Text(model.followsSystemLocation ? "macOS screenshot location" : "A folder you chose")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else {
                    Text("Not available")
                        .font(.system(size: 11))
                        .foregroundStyle(.orange)
                }
            }
            .layoutPriority(1)
            .help(model.folder.path)
            .accessibilityElement(children: .combine)
            Spacer(minLength: 2)
            if drawsForPictures {
                // A menu button draws grey in a window that is not on screen.
                Pill(text: "Change")
            } else {
                Menu {
                    Toggle("Use macOS Screenshot Location", isOn: Binding(
                        get: { model.followsSystemLocation },
                        set: { $0 ? model.followSystemLocation() : chooseFolder() }
                    ))
                    Button("Choose Folder…", action: chooseFolder)
                    Divider()
                    Button("Show in Finder") { model.showFolderInFinder() }
                        .disabled(!model.folderAvailable)
                } label: {
                    Pill(text: "Change")
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Change the folder being watched")
                .accessibilityLabel("Change folder")
            }
        }
        .padding(.leading, 8)
        .padding(.trailing, 10)
        .frame(height: ScreenshotRow.height)
    }

    private func chooseFolder() {
        close()
        model.chooseFolder()
    }
}
