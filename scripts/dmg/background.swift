// Draws the Cam Group disk image window background for one app:
//   swift background.swift <App name> <output folder>   writes background.png, 640 × 400 px at 72 dpi
// The layout matches settings.py: a 640 × 400 pt view, the app icon at (160, 160) and the Applications link at
// (480, 160), 128 pt icons. Finder draws icon labels in black over a background picture, so the backdrop stays light in
// both appearances. Everything that matters sits above y = 372: with the path bar on, Finder covers the bottom 28 pt.
// shortcut: 1x only. Finder on macOS 27 draws a HiDPI TIFF or a 144-dpi PNG at a quarter of its area in the bottom-left
// corner (checked 2026-12-19), so Retina shows this upscaled; add a 2x image once Finder draws one right.
import AppKit

let arguments = CommandLine.arguments
guard arguments.count == 3, !arguments[1].isEmpty else {
    FileHandle.standardError.write(Data("usage: swift background.swift <App name> <output folder>\n".utf8))
    exit(2)
}
let appName = arguments[1]
let folder = URL(fileURLWithPath: arguments[2], isDirectory: true)
let size = CGSize(width: 640, height: 400)

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 0xff) / 255, green: CGFloat(hex >> 8 & 0xff) / 255,
            blue: CGFloat(hex & 0xff) / 255, alpha: alpha)
}
// The Cam Group site and README colours (cam-site/assets/style.css).
let paper = color(0xfbfaf8), ink = color(0x1d1d1f), muted = color(0x5f5f64)
let brand = [color(0xfa9e5c), color(0x8c5cd9), color(0x293885)]

/// Draws `text` centred on `centerX` with its baseline box starting at `top`, in top-left coordinates.
func draw(_ text: String, size points: CGFloat, weight: NSFont.Weight, color: CGColor, centerX: CGFloat, top: CGFloat) {
    let attributes: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: points, weight: weight),
        .foregroundColor: NSColor(cgColor: color) ?? .black,
    ]
    let string = NSAttributedString(string: text, attributes: attributes)
    let bounds = string.size()
    string.draw(at: CGPoint(x: centerX - bounds.width / 2, y: top))
}

func render(scale: CGFloat) throws -> Data {
    guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale),
                                        pixelsHigh: Int(size.height * scale), bitsPerSample: 8, samplesPerPixel: 4,
                                        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                        bytesPerRow: 0, bitsPerPixel: 0),
          let graphics = NSGraphicsContext(bitmapImageRep: bitmap) else { throw CocoaError(.fileWriteUnknown) }
    bitmap.size = size   // points, so the PNG carries 144 dpi at 2x
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = graphics
    let context = graphics.cgContext
    // Top-left origin, as Finder places icons.
    context.translateBy(x: 0, y: size.height)
    context.scaleBy(x: 1, y: -1)
    let flipped = NSGraphicsContext(cgContext: context, flipped: true)
    NSGraphicsContext.current = flipped

    context.setFillColor(paper)
    context.fill(CGRect(origin: .zero, size: size))
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    // A soft glow behind each icon: the app in the brand orange, Applications in its indigo end.
    for (center, tint) in [(CGPoint(x: 160, y: 160), color(0xfa9e5c, 0.16)), (CGPoint(x: 480, y: 160), color(0x8c5cd9, 0.10))] {
        let glow = CGGradient(colorsSpace: space, colors: [tint, color(0xfbfaf8, 0)] as CFArray, locations: [0, 1])!
        context.drawRadialGradient(glow, startCenter: center, startRadius: 0, endCenter: center, endRadius: 150, options: [])
    }
    // The brand gradient as a hairline along the top edge.
    let band = CGGradient(colorsSpace: space, colors: brand as CFArray, locations: [0, 0.55, 1])!
    context.saveGState()
    context.clip(to: CGRect(x: 0, y: 0, width: size.width, height: 4))
    context.drawLinearGradient(band, start: .zero, end: CGPoint(x: size.width, y: 0), options: [])
    context.restoreGState()

    // The arrow from the app to Applications, in the gradient, with a rounded head.
    let arrow = CGMutablePath()
    arrow.move(to: CGPoint(x: 258, y: 160)); arrow.addLine(to: CGPoint(x: 380, y: 160))
    arrow.move(to: CGPoint(x: 366, y: 146)); arrow.addLine(to: CGPoint(x: 382, y: 160)); arrow.addLine(to: CGPoint(x: 366, y: 174))
    context.saveGState()
    context.addPath(arrow.copy(strokingWithWidth: 5, lineCap: .round, lineJoin: .round, miterLimit: 4))
    context.clip()
    context.drawLinearGradient(band, start: CGPoint(x: 258, y: 0), end: CGPoint(x: 400, y: 0), options: [])
    context.restoreGState()

    // The instruction, in English and Vietnamese, on a card below the icons' labels.
    let card = CGRect(x: 72, y: 264, width: 496, height: 62)
    context.setShadow(offset: CGSize(width: 0, height: 2), blur: 10, color: color(0x140f08, 0.08))
    context.addPath(CGPath(roundedRect: card, cornerWidth: 14, cornerHeight: 14, transform: nil))
    context.setFillColor(color(0xffffff))
    context.fillPath()
    context.setShadow(offset: .zero, blur: 0, color: nil)
    context.addPath(CGPath(roundedRect: card.insetBy(dx: 0.5, dy: 0.5), cornerWidth: 14, cornerHeight: 14, transform: nil))
    context.setStrokeColor(color(0x000000, 0.08))
    context.setLineWidth(1)
    context.strokePath()
    draw("Drag \(appName) into Applications, then open it from there.", size: 13, weight: .semibold, color: ink,
         centerX: size.width / 2, top: 275)
    draw("Kéo \(appName) vào Applications, rồi mở app từ đó.", size: 12, weight: .regular, color: muted,
         centerX: size.width / 2, top: 296)

    // The Cam Group mark: the orange dot and the name, quiet at the bottom.
    let mark = NSAttributedString(string: "Cam Group", attributes: [
        .font: NSFont.systemFont(ofSize: 11, weight: .medium), .foregroundColor: NSColor(cgColor: muted) ?? .gray,
    ])
    let markWidth = mark.size().width + 12
    let markX = (size.width - markWidth) / 2
    context.setFillColor(color(0xf28c28))
    context.fillEllipse(in: CGRect(x: markX, y: 347, width: 7, height: 7))
    mark.draw(at: CGPoint(x: markX + 12, y: 342))

    NSGraphicsContext.restoreGraphicsState()
    guard let png = bitmap.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
    return png
}

do {
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try render(scale: 1).write(to: folder.appendingPathComponent("background.png"))
} catch {
    FileHandle.standardError.write(Data("background: \(error)\n".utf8))
    exit(1)
}
