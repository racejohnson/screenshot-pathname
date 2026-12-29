import AppKit
import SwiftUI

/// The folder menu sits beside the screenshots it controls.
struct PanelView: View {
    let model: AppModel
    /// Puts the panel away, for actions that open a window of their own.
    let close: () -> Void

    var shortcuts = PanelShortcuts()

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 0) {
            if !model.folderAvailable {
                PanelNote(text: "Can’t find \(ScreenshotFolder.displayPath(model.folder)). Check the drive or choose another folder.")
                    .padding(.bottom, 8)
            }

            if let target = model.featured {
                PathBar(model: model, target: target)
                    .padding(.bottom, 6)
            }

            SectionHeader(title: "Recent") {
                FolderMenu(model: model, close: close)
            }
            .padding(.bottom, PanelMetrics.rowGap)
            if model.recent.isEmpty {
                if model.folderAvailable {
                    HStack(spacing: 8) {
                        Image(systemName: "viewfinder")
                            .font(.system(size: 13, weight: .medium))
                            .panelBadge(nil)
                            .frame(width: ScreenshotRow.thumbnailWidth)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("No screenshots yet")
                                .font(.system(size: 13, weight: .medium))
                            Text(model.followsSystemLocation ? "Capture an area with ⇧⌘4" : "Save a screenshot in this folder")
                                .font(.system(size: 11))
                                .foregroundStyle(.primary.opacity(0.7))
                        }
                    }
                    .frame(minHeight: PanelMetrics.rowHeight)
                    .padding(.horizontal, 8)
                    .accessibilityElement(children: .combine)
                }
            } else {
                VStack(spacing: PanelMetrics.rowGap) {
                    ForEach(Array(model.recent.enumerated()), id: \.element.id) { index, screenshot in
                        ScreenshotRow(model: model, screenshot: screenshot, shortcut: index + 1)
                    }
                }
            }
            Rule()

            SectionHeader(title: "Front Window") {
                Text(documentHint)
            }
            .padding(.bottom, PanelMetrics.rowGap)
            DocumentRow(model: model, close: close)
            Rule()

            VStack(spacing: 5) {
                SwitchRow(title: "Auto Copy", isOn: $model.autoCopy)
                    .help("Copy the path of each new screenshot")
                    .accessibilityHint("Copies the path of each new screenshot")
                SwitchRow(
                    title: "File Path Shortcut",
                    hint: model.fileShortcutUnavailable ? "Another app is using \(Hotkey.copyDocumentPathLabel)" : nil,
                    shortcut: Hotkey.copyDocumentPathLabel, isOn: $model.fileShortcut
                )
                .help("Copy the selection or front file’s path with \(Hotkey.copyDocumentPathLabel). Turn off to type ç.")
                .accessibilityHint("Copies the selection or front file’s path instead of typing ç")
                SwitchRow(
                    title: "Option-Click Files",
                    hint: model.optionClickNeedsAccess ? "Needs Accessibility access" : nil, isOn: $model.optionClick
                )
                .help("Option-click a file, folder or window title to copy its path")
                .accessibilityHint("Copies a file or folder’s path when you Option-click it")
                SwitchRow(title: "Notify on Copy", isOn: $model.notifyOnCopy)
                LoginItemRow(model: model)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 2)

            Rule()
            PanelFooter(appName: "Screenshot Pathname") {
                Text(Screenshot.summary(watching: model.folderAvailable, hasAny: !model.recent.isEmpty, today: model.todayCount))
            }
        }
        .padding(PanelMetrics.inset)
        .frame(width: PanelMetrics.width)
        .environment(\.controlActiveState, .key)
        .environment(shortcuts)
        // A nonactivating window must accept the first click on a row or switch.
        .allowsWindowActivationEvents(true)
    }

    private var documentHint: String {
        guard case .file = model.frontDocument else { return "" }
        if model.fileShortcut, !model.fileShortcutUnavailable {
            return "\(Hotkey.copyDocumentPathLabel) from any app"
        }
        return "Click to copy the path"
    }
}

private struct LoginItemRow: View {
    let model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            SwitchRow(title: "Open at Login", isOn: Binding(get: { model.opensAtLogin }, set: model.setOpensAtLogin))
            if let message = model.loginItem.message {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(message)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if model.loginItem == .needsApproval {
                        Button("Open Login Items", action: model.openLoginItems)
                            .buttonStyle(.link)
                    }
                }
                .font(.system(size: 11))
            }
        }
    }
}

// MARK: Colours

extension Color {
    /// The app icon’s aqua, darkened for the checkmark on light glass.
    static let copied = dynamic(light: 0x097CA6, dark: 0x32BBE1)
    static let copiedText = dynamic(light: 0x005E80, dark: 0x66D2EE)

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

// MARK: Path bar

/// Give the filename the full width. In a narrow panel, shortening a
/// single combined path usually loses the part that identifies the file.
private struct PathBar: View {
    let model: AppModel
    let target: AppModel.PathTarget
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false

    var body: some View {
        let url = target.url
        let copied = model.isCopied(url)
        let offerRepeat = hovering && copied && !model.justCopied
        let folder = ScreenshotFolder.displayPath(url.deletingLastPathComponent())
        let shape = RoundedRectangle(cornerRadius: 15, style: .continuous)
        Button {
            withAnimation(Motion.glide) { model.copyFeatured(target) }
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Image(systemName: "folder")
                    Text(folder)
                        .lineLimit(1)
                        .truncationMode(.head)
                    Spacer(minLength: 3)
                    HStack(spacing: 4) {
                        Image(systemName: copied && !offerRepeat ? "checkmark.circle.fill" : "doc.on.doc")
                            .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                        Text(offerRepeat ? "Copy Again" : copied ? "Copied" : "Copy Path")
                    }
                    .fontWeight(.semibold)
                    .foregroundStyle(copied && contrast != .increased ? AnyShapeStyle(Color.copiedText) : AnyShapeStyle(.primary))
                    .fixedSize()
                }
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.primary.opacity(0.74))
                Text(url.lastPathComponent)
                    .font(.system(size: 12.5, weight: .medium))
                    .lineLimit(1)
                    .allowsTightening(true)
                    .truncationMode(.middle)
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
            .background(.primary.opacity(hovering ? 0.085 : 0.044), in: shape)
            .overlay(shape.strokeBorder(.primary.opacity(contrast == .increased ? 0.5 : 0.075), lineWidth: 0.5))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(copied ? "Copied: \(url.path)" : "Click to copy \(url.path)")
        .accessibilityLabel("Copy path, \(url.lastPathComponent)")
        .accessibilityValue(copied ? "Copied, \(folder)" : folder)
    }
}

// MARK: Copy actions

/// The front file and recent screenshots share a hit target, a Finder action,
/// keyboard navigation and exactly the same copy confirmation.
private struct CopyRow<Artwork: View>: View {
    let model: AppModel
    let url: URL
    let title: String
    let detail: String
    let spokenLabel: String
    var shortcut: Int?
    let copy: () -> Void
    @Environment(PanelShortcuts.self) private var shortcuts
    @ViewBuilder let artwork: Artwork

    @State private var isHovering = false
    @FocusState private var isFocused: Bool

    var body: some View {
        let isCurrent = model.isCopied(url)
        // A stationary pointer should not hide one number when Command is held.
        let showsFinder = isHovering && !(shortcuts.commandDown && shortcut != nil)
        HStack(spacing: 8) {
            artwork
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 13, weight: isCurrent ? .semibold : .medium))
                    .truncationMode(.middle)
                // Keep ordinary paths at the system width. Tighten just the
                // long names so common timestamped captures fit in full.
                ViewThatFits(in: .horizontal) {
                    Text(detail).fixedSize()
                    Text(detail)
                        .fontWidth(.init(Font.Width.condensed.value * 0.72))
                        .minimumScaleFactor(0.94)
                        .allowsTightening(true)
                        .truncationMode(.middle)
                }
                .font(.system(size: 11))
                .foregroundStyle(.primary.opacity(0.7))
            }
            .lineLimit(1)
            Spacer(minLength: 0)
            if shortcuts.isShowing, !showsFinder, let shortcut {
                PanelKeycap(key: String(shortcut), selected: isCurrent).frame(width: 16)
            } else {
                SelectionMark(tint: .copied)
                    .opacity(isCurrent && !showsFinder ? 1 : 0)
            }
        }
        .padding(.leading, 8)
        .padding(.trailing, PanelMetrics.inset)
        .panelRow(selection: isCurrent ? .copied : nil, hovered: isHovering, focused: isFocused)
        .onTapGesture {
            isFocused = false
            performCopy()
        }
        .help(isCurrent ? "Copied: \(url.path)" : "Click to copy \(url.path)")
        .contextMenu {
            Button("Copy Path", action: performCopy)
            Button("Show in Finder") { model.showInFinder(url) }
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress(keys: [.return, .space]) { _ in
            performCopy()
            return .handled
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenLabel)
        .accessibilityValue(isCurrent ? "Path copied" : "")
        .accessibilityHint("Copies the full path")
        .panelShortcut(shortcut)
        .accessibilityAddTraits(isCurrent ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { performCopy() }
        .accessibilityAction(named: "Show in Finder") { model.showInFinder(url) }
        // A sibling of the copy target so a reveal never changes the clipboard.
        .overlay(alignment: .trailing) {
            if showsFinder {
                Button { model.showInFinder(url) } label: {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11, weight: .semibold))
                        .frame(width: 26, height: 26)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .focusable(false)
                .help("Show in Finder")
                .accessibilityHidden(true)
                .padding(.trailing, 5)
            }
        }
        .onHover { isHovering = $0 }
    }

    private func performCopy() {
        withAnimation(Motion.glide) { copy() }
    }
}

// MARK: Recent screenshots

private struct ScreenshotRow: View {
    static let thumbnailWidth: CGFloat = 38

    let model: AppModel
    let screenshot: Screenshot
    let shortcut: Int

    @Environment(\.locale) private var locale
    @Environment(\.calendar) private var calendar

    var body: some View {
        let when = Screenshot.when(screenshot.created, now: model.now, calendar: calendar, locale: locale)
        let name = screenshot.url.lastPathComponent
        CopyRow(
            model: model, url: screenshot.url, title: when, detail: name,
            spokenLabel: "\(when), \(name)", shortcut: shortcut, copy: { model.copy(screenshot) }
        ) {
            thumbnail(isCurrent: model.isCopied(screenshot))
        }
    }

    @ViewBuilder
    private func thumbnail(isCurrent: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 5, style: .continuous)
        Group {
            if let image = model.thumbnails[screenshot] {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                // Until Quick Look answers, or when it has no picture to give.
                Image(systemName: "photo")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(isCurrent ? AnyShapeStyle(Color.copied) : AnyShapeStyle(.secondary))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(isCurrent ? AnyShapeStyle(Color.copied.opacity(0.12)) : AnyShapeStyle(.primary.opacity(0.075)))
            }
        }
        .frame(width: Self.thumbnailWidth, height: 26)
        .clipShape(shape)
        .overlay(shape.strokeBorder(isCurrent ? AnyShapeStyle(Color.copied) : AnyShapeStyle(.primary.opacity(0.14)), lineWidth: 0.5))
        .accessibilityHidden(true)
    }
}

// MARK: Front window

/// The file the front window had open when the panel opened, ready to copy. Without
/// Accessibility access it asks for it instead.
private struct DocumentRow: View {
    let model: AppModel
    let close: () -> Void

    var body: some View {
        switch model.frontDocument {
        case .file(let url):
            CopyRow(
                model: model, url: url, title: url.lastPathComponent,
                detail: ScreenshotFolder.displayPath(url.deletingLastPathComponent()),
                spokenLabel: "Front window, \(url.lastPathComponent)", copy: model.copyCapturedDocument
            ) {
                glyph("doc.fill", selected: model.isCopied(url))
            }
        case .needsAccess:
            HStack(spacing: 8) {
                glyph("lock.fill")
                VStack(alignment: .leading, spacing: 1) {
                    Text("Accessibility")
                        .font(.system(size: 13, weight: .medium))
                    Text("Read the front file’s path")
                        .font(.system(size: 11))
                        .foregroundStyle(.primary.opacity(0.7))
                }
                Spacer(minLength: 2)
                Button("Allow…") {
                    close()
                    model.copyCapturedDocument()
                }
                .accessibilityLabel("Allow Accessibility access")
                .help("Allow Screenshot Pathname to read the front file’s path")
                .buttonStyle(PillButtonStyle())
            }
            .padding(.leading, 8)
            .padding(.trailing, PanelMetrics.inset)
            .frame(minHeight: PanelMetrics.rowHeight)
        case .none(let appName):
            HStack(spacing: 8) {
                glyph("doc.fill")
                Text("No saved file in \(appName ?? "this window")")
                    .font(.system(size: 12))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .foregroundStyle(.primary.opacity(0.7))
            .padding(.horizontal, 8)
            .frame(height: PanelMetrics.rowHeight)
            .accessibilityElement(children: .combine)
        }
    }

    private func glyph(_ name: String, selected: Bool = false) -> some View {
        Image(systemName: name)
            .font(.system(size: 11, weight: .semibold))
            .panelBadge(selected ? .copied : nil)
            .frame(width: ScreenshotRow.thumbnailWidth)
    }
}

// MARK: Folder

private struct FolderMenu: View {
    let model: AppModel
    let close: () -> Void
    @Environment(\.drawsForPictures) private var drawsForPictures

    var body: some View {
        let path = ScreenshotFolder.displayPath(model.folder)
        let alreadyShown = model.featured?.url.deletingLastPathComponent().path == model.folder.path
        let label = HStack(spacing: 5) {
            Image(systemName: model.folderAvailable ? "folder.fill" : "folder.badge.questionmark")
            Text(alreadyShown ? "Folder" : path)
                .lineLimit(1)
                .truncationMode(.head)
            Image(systemName: "chevron.down")
                .font(.system(size: 9, weight: .semibold))
        }
        .font(.system(size: 11.5, weight: .medium))
        .frame(minHeight: 23)
        .contentShape(Rectangle())

        if drawsForPictures {
            label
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
                label
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .frame(maxWidth: 200, alignment: .trailing)
            .menuIndicator(.hidden)
            .help("Screenshot folder\n\(model.folder.path)")
            .accessibilityLabel("Change screenshot folder")
            .accessibilityValue(path)
        }
    }

    private func chooseFolder() {
        close()
        model.chooseFolder()
    }
}
