import AppKit
import os
import SwiftUI

private let log = Logger(subsystem: "com.racejohnson.ScreenshotPathname", category: "readme")

/// `--readme <folder>`: the README's pictures, drawn from made-up screenshots in a fixed
/// language and calendar, so they do not depend on the Mac's own. No window is shown, and
/// nothing outside the app is touched.
@MainActor
enum ReadmePictures {
    private struct Shot {
        var panel: CGImage
        var size: CGSize
        var face: NSImage
        var isDark: Bool
    }

    private static let locale = Locale(identifier: "en_US")
    private static let calendar = Calendar(identifier: .gregorian)

    /// Whether every picture was drawn and written.
    static func write(to folder: URL) -> Bool {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let model = AppModel(isDemo: true)
        // Sunday 15 November 2026, 3:24 PM.
        let now = calendar.date(from: DateComponents(year: 2026, month: 11, day: 15, hour: 15, minute: 24, second: 40)) ?? Date()
        let made: [(name: String, minutesAgo: Double)] = [
            ("Screenshot 2026-11-15 at 3.24.21 PM.png", 0.3),
            ("Screenshot 2026-11-15 at 3.19.02 PM.png", 5.6),
            ("CleanShot 2026-11-15 at 14.58.11@2x.png", 26.5),
            ("Screenshot 2026-11-15 at 11.07.45 AM.png", 257),
        ]
        let recent = made.map { shot in
            let created = now.addingTimeInterval(-shot.minutesAgo * 60)
            return Screenshot(url: model.folder.appendingPathComponent(shot.name), created: created, modified: created)
        }
        var thumbnails: [Screenshot: NSImage] = [:]
        for (index, screenshot) in recent.enumerated() {
            let renderer = ImageRenderer(content: MadeUpScreenshot(index: index).frame(width: 76, height: 52))
            renderer.scale = 3
            thumbnails[screenshot] = renderer.nsImage
        }
        let brief = FrontDocument.file(URL(fileURLWithPath: NSHomeDirectory() + "/Documents/Partner Brief.pdf"))
        func demo(copied: Screenshot?, autoCopy: Bool = true, front: FrontDocument = brief) -> AppModel.Demo {
            AppModel.Demo(
                recent: recent, thumbnails: thumbnails, copied: copied, autoCopy: autoCopy, todayCount: 6, now: now,
                frontDocument: front
            )
        }

        var shots: [Shot] = []
        func shoot(dark: Bool) {
            guard let rep = render(model, dark: dark), let image = rep.cgImage else { return }
            let face = StatusItemController.image(for: model.autoCopy ? .on : .paused)
            shots.append(Shot(panel: image, size: rep.size, face: face, isDark: dark))
        }

        // 1. A screenshot was taken with the panel open: its path was just copied.
        model.show(demo(copied: recent[0]))
        shoot(dark: false)
        // 2. A copy from the front window updates the bar as well as its row.
        model.show(demo(copied: nil))
        model.copyCapturedDocument()
        shoot(dark: false)
        // 3. Auto Copy off, in dark mode, with a web page in front.
        model.show(demo(copied: nil, autoCopy: false, front: .none(appName: "Safari")))
        shoot(dark: true)

        var written = shots.count == 3
        written = save(hero(shots), to: folder.appendingPathComponent("panel.png")) && written
        written = save(chip(StatusItemController.image(for: .on)), to: folder.appendingPathComponent("icon-on.png")) && written
        written = save(chip(StatusItemController.image(for: .paused)), to: folder.appendingPathComponent("icon-off.png")) && written
        guard written else {
            log.error("Could not draw or write every picture in \(folder.path, privacy: .public)")
            return false
        }
        log.info("Wrote the README's pictures to \(folder.path, privacy: .public)")
        return true
    }

    /// The panel's content on a flat stand-in for the glass, at the display's scale.
    private static func render(_ model: AppModel, dark: Bool) -> NSBitmapImageRep? {
        let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let view = PanelView(model: model, close: {}, shortcuts: PanelShortcuts(pinned: dark))
            .background(Color(nsColor: backdrop(dark: dark)))
            .environment(\.colorScheme, dark ? .dark : .light)
            .environment(\.locale, locale)
            .environment(\.calendar, calendar)
            .environment(\.drawsForPictures, true)
        let host = NSHostingView(rootView: view)
        host.appearance = appearance
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize), styleMask: .borderless, backing: .buffered, defer: false)
        window.appearance = appearance
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return nil }
        host.cacheDisplay(in: host.bounds, to: rep)
        return rep
    }

    private static func backdrop(dark: Bool) -> NSColor {
        dark ? NSColor(white: 0.14, alpha: 1) : NSColor(white: 0.95, alpha: 1)
    }

    /// The panels side by side, each under a strip of menu bar with its item pressed.
    private static func hero(_ shots: [Shot]) -> NSImage {
        let panelWidth: CGFloat = 312, gap: CGFloat = 44, margin: CGFloat = 40
        let barHeight: CGFloat = 30, barGap: CGFloat = 7, radius: CGFloat = 22
        let tallest = shots.map(\.size.height).max() ?? 0
        let width = margin * 2 + CGFloat(shots.count) * panelWidth + CGFloat(max(shots.count - 1, 0)) * gap
        let height = margin * 0.6 + barHeight + barGap + tallest + margin * 1.4
        return draw(width: width, height: height) { context in
            for (index, shot) in shots.enumerated() {
                let left = margin + CGFloat(index) * (panelWidth + gap)
                let top = height - margin * 0.6

                // The menu bar: black, fading out to either side.
                let bar = CGRect(x: left - 6, y: top - barHeight, width: panelWidth + 12, height: barHeight)
                context.saveGState()
                context.clip(to: bar)
                let fade = CGGradient(
                    colorsSpace: CGColorSpaceCreateDeviceRGB(),
                    colors: [0, 1, 1, 0].map { CGColor(gray: 0, alpha: $0) } as CFArray, locations: [0, 0.3, 0.7, 1]
                )
                if let fade {
                    context.drawLinearGradient(fade, start: CGPoint(x: bar.minX, y: 0), end: CGPoint(x: bar.maxX, y: 0), options: [])
                }
                context.restoreGState()
                let face = shot.face.size
                let pressed = CGRect(x: bar.midX - face.width / 2 - 6, y: bar.midY - 12, width: face.width + 12, height: 24)
                context.setFillColor(CGColor(gray: 1, alpha: 0.18))
                context.addPath(CGPath(roundedRect: pressed, cornerWidth: 7, cornerHeight: 7, transform: nil))
                context.fillPath()
                drawWhite(shot.face, at: CGPoint(x: bar.midX - face.width / 2, y: bar.midY - face.height / 2), in: context)

                // The panel: rounded, with its shadow and a hairline edge.
                let frame = CGRect(x: left, y: bar.minY - barGap - shot.size.height, width: panelWidth, height: shot.size.height)
                let shape = CGPath(roundedRect: frame, cornerWidth: radius, cornerHeight: radius, transform: nil)
                context.saveGState()
                context.setShadow(offset: CGSize(width: 0, height: -12), blur: 30, color: CGColor(gray: 0, alpha: 0.22))
                context.setFillColor(backdrop(dark: shot.isDark).cgColor)
                context.addPath(shape)
                context.fillPath()
                context.restoreGState()
                context.saveGState()
                context.addPath(shape)
                context.clip()
                context.draw(shot.panel, in: frame)
                context.restoreGState()
                context.setStrokeColor(CGColor(gray: shot.isDark ? 1 : 0, alpha: shot.isDark ? 0.16 : 0.12))
                context.setLineWidth(0.5)
                context.addPath(CGPath(roundedRect: frame.insetBy(dx: 0.25, dy: 0.25), cornerWidth: radius, cornerHeight: radius, transform: nil))
                context.strokePath()
            }
        }
    }

    /// The menu-bar icon on a piece of menu bar, to sit in a line of text.
    private static func chip(_ face: NSImage) -> NSImage {
        let size = CGSize(width: face.size.width + 16, height: 30)
        return draw(width: size.width, height: size.height) { context in
            context.setFillColor(.black)
            context.addPath(CGPath(roundedRect: CGRect(origin: .zero, size: size), cornerWidth: 7, cornerHeight: 7, transform: nil))
            context.fillPath()
            drawWhite(face, at: CGPoint(x: 8, y: (size.height - face.size.height) / 2), in: context)
        }
    }

    /// A template image is one ink: draw it, then tint what was drawn.
    private static func drawWhite(_ image: NSImage, at origin: CGPoint, in context: CGContext) {
        let rect = CGRect(origin: origin, size: image.size)
        context.beginTransparencyLayer(in: rect, auxiliaryInfo: nil)
        image.draw(in: rect)
        context.setBlendMode(.sourceIn)
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(rect)
        context.endTransparencyLayer()
        context.setBlendMode(.normal)
    }

    /// A 2× bitmap drawn in points.
    private static func draw(width: CGFloat, height: CGFloat, _ body: (CGContext) -> Void) -> NSImage {
        let size = CGSize(width: width, height: height)
        let image = NSImage(size: size)
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int((width * 2).rounded(.up)), pixelsHigh: Int((height * 2).rounded(.up)),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ) else { return image }
        // Set before the context is made, so drawing is in points, not pixels.
        rep.size = size
        guard let context = NSGraphicsContext(bitmapImageRep: rep) else { return image }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        body(context.cgContext)
        NSGraphicsContext.restoreGraphicsState()
        image.addRepresentation(rep)
        return image
    }

    /// Whether the picture was written.
    private static func save(_ image: NSImage, to url: URL) -> Bool {
        guard let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else {
            log.error("Drawing \(url.lastPathComponent, privacy: .public) failed")
            return false
        }
        do {
            try png.write(to: url)
            return true
        } catch {
            log.error("Writing \(url.lastPathComponent, privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }
}

/// A stand-in for a screenshot's thumbnail: a code editor, a chart, a web page or a chat,
/// each drawn from a few blocks.
private struct MadeUpScreenshot: View {
    let index: Int

    private struct Block {
        var x, y, w, h: CGFloat
        var hex: Int
        var r: CGFloat = 0.02
    }

    private static let pictures: [(background: Int, blocks: [Block])] = [
        (0x1D1F27, [
            Block(x: 0, y: 0, w: 0.22, h: 1, hex: 0x272A35, r: 0),
            Block(x: 0.04, y: 0.14, w: 0.14, h: 0.05, hex: 0x4B5063), Block(x: 0.04, y: 0.26, w: 0.11, h: 0.05, hex: 0x4B5063),
            Block(x: 0.04, y: 0.38, w: 0.13, h: 0.05, hex: 0x4B5063),
            Block(x: 0.28, y: 0.14, w: 0.30, h: 0.07, hex: 0xC678DD), Block(x: 0.28, y: 0.28, w: 0.50, h: 0.07, hex: 0x61AFEF),
            Block(x: 0.34, y: 0.42, w: 0.40, h: 0.07, hex: 0x98C379), Block(x: 0.34, y: 0.56, w: 0.26, h: 0.07, hex: 0xE5C07B),
            Block(x: 0.28, y: 0.70, w: 0.44, h: 0.07, hex: 0x61AFEF), Block(x: 0.28, y: 0.84, w: 0.20, h: 0.07, hex: 0xABB2BF),
        ]),
        (0xFFFFFF, [
            Block(x: 0.08, y: 0.08, w: 0.30, h: 0.06, hex: 0x30333B),
            Block(x: 0.12, y: 0.56, w: 0.11, h: 0.30, hex: 0x4B8DFF), Block(x: 0.28, y: 0.41, w: 0.11, h: 0.45, hex: 0x4B8DFF),
            Block(x: 0.44, y: 0.49, w: 0.11, h: 0.37, hex: 0x4B8DFF), Block(x: 0.60, y: 0.28, w: 0.11, h: 0.58, hex: 0x9479F0),
            Block(x: 0.76, y: 0.18, w: 0.11, h: 0.68, hex: 0x9479F0), Block(x: 0.08, y: 0.86, w: 0.84, h: 0.02, hex: 0xD0D3DA, r: 0),
        ]),
        (0xF7F5F0, [
            Block(x: 0, y: 0, w: 1, h: 0.14, hex: 0xFFFFFF, r: 0), Block(x: 0.05, y: 0.045, w: 0.10, h: 0.05, hex: 0x222222),
            Block(x: 0.70, y: 0.045, w: 0.08, h: 0.05, hex: 0xB8B8B8), Block(x: 0.82, y: 0.045, w: 0.08, h: 0.05, hex: 0xB8B8B8),
            Block(x: 0.05, y: 0.22, w: 0.90, h: 0.42, hex: 0xFF8A5B, r: 0.06),
            Block(x: 0.05, y: 0.72, w: 0.60, h: 0.06, hex: 0x333333), Block(x: 0.05, y: 0.84, w: 0.40, h: 0.06, hex: 0xAAAAAA),
        ]),
        (0xFFFFFF, [
            Block(x: 0.06, y: 0.09, w: 0.50, h: 0.16, hex: 0xE9E9EB, r: 0.08), Block(x: 0.44, y: 0.31, w: 0.50, h: 0.16, hex: 0x0A84FF, r: 0.08),
            Block(x: 0.06, y: 0.53, w: 0.38, h: 0.16, hex: 0xE9E9EB, r: 0.08), Block(x: 0.34, y: 0.75, w: 0.60, h: 0.16, hex: 0x0A84FF, r: 0.08),
        ]),
    ]

    var body: some View {
        let picture = Self.pictures[index % Self.pictures.count]
        GeometryReader { geometry in
            let w = geometry.size.width, h = geometry.size.height
            ZStack(alignment: .topLeading) {
                Rectangle().fill(Self.color(picture.background))
                ForEach(Array(picture.blocks.enumerated()), id: \.offset) { _, block in
                    RoundedRectangle(cornerRadius: block.r * h, style: .continuous)
                        .fill(Self.color(block.hex))
                        .frame(width: block.w * w, height: block.h * h)
                        .offset(x: block.x * w, y: block.y * h)
                }
            }
        }
    }

    private static func color(_ hex: Int) -> Color {
        Color(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}
