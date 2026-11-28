import AppKit
import Foundation

private let directory = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
private let ink = NSColor(srgbRed: 0.055, green: 0.105, blue: 0.18, alpha: 1)
private let muted = NSColor(srgbRed: 0.31, green: 0.38, blue: 0.48, alpha: 1)
private let accent = NSColor(srgbRed: 0.11, green: 0.37, blue: 0.71, alpha: 1)

private func drawText(_ text: String, x: CGFloat, y: CGFloat, size: CGFloat,
                      weight: NSFont.Weight, color: NSColor, tracking: CGFloat = 0) {
    let attributes: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: size, weight: weight),
        .foregroundColor: color,
        .kern: tracking,
    ]
    (text as NSString).draw(at: NSPoint(x: x, y: y), withAttributes: attributes)
}

private func drawBar(x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat) {
    accent.setFill()
    NSBezierPath(roundedRect: NSRect(x: x, y: y, width: width, height: height),
                 xRadius: height / 2, yRadius: height / 2).fill()
}

private func render(source: String, destination: String, width: Int, height: Int,
                    content: () -> Void) throws {
    let sourceURL = directory.appendingPathComponent(source)
    let destinationURL = directory.appendingPathComponent(destination)
    guard let background = NSImage(contentsOf: sourceURL),
          let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
                                       bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                       isPlanar: false, colorSpaceName: .deviceRGB,
                                       bytesPerRow: 0, bitsPerPixel: 0),
          let context = NSGraphicsContext(bitmapImageRep: bitmap) else {
        throw NSError(domain: "StelyraAppStoreArt", code: 1,
                      userInfo: [NSLocalizedDescriptionKey: "Could not open image or graphics context"])
    }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    context.imageInterpolation = .high
    background.draw(in: NSRect(x: 0, y: 0, width: width, height: height),
                    from: .zero, operation: .copy, fraction: 1)
    content()
    context.flushGraphics()
    NSGraphicsContext.restoreGraphicsState()
    guard let data = bitmap.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "StelyraAppStoreArt", code: 2,
                      userInfo: [NSLocalizedDescriptionKey: "Could not encode PNG"])
    }
    try data.write(to: destinationURL, options: .atomic)
    print("Rendered \(destination): \(width) × \(height)")
}

try render(source: "title-5244x2950.png", destination: "title-5244x2950-v2.png",
           width: 5244, height: 2950) {
    drawBar(x: 550, y: 2390, width: 260, height: 15)
    drawText("STELYRA  /  ASTROLOGY AGENT", x: 550, y: 2460, size: 74,
             weight: .semibold, color: accent, tracking: 9)
    drawText("Astrology,", x: 530, y: 1770, size: 285, weight: .bold, color: ink, tracking: -5)
    drawText("with context.", x: 530, y: 1420, size: 285, weight: .bold, color: ink, tracking: -5)
    drawText("Explore your chart through", x: 550, y: 1120, size: 106,
             weight: .regular, color: muted)
    drawText("private conversation.", x: 550, y: 975, size: 106,
             weight: .regular, color: muted)
    drawBar(x: 550, y: 530, width: 110, height: 12)
    drawText("LOCAL CHARTS  ·  AI INTERPRETATION", x: 550, y: 400, size: 69,
             weight: .semibold, color: muted, tracking: 4)
}

try render(source: "search-1920x1280.png", destination: "search-1920x1280-v2.png",
           width: 1920, height: 1280) {
    drawBar(x: 140, y: 1030, width: 105, height: 8)
    drawText("STELYRA", x: 140, y: 1060, size: 43,
             weight: .semibold, color: accent, tracking: 7)
    drawText("Your chart,", x: 130, y: 790, size: 115, weight: .bold, color: ink, tracking: -2)
    drawText("in conversation.", x: 130, y: 640, size: 105, weight: .bold, color: ink, tracking: -2)
    drawText("Explore with local charts", x: 140, y: 465, size: 55,
             weight: .regular, color: muted)
    drawText("and AI interpretation.", x: 140, y: 390, size: 55,
             weight: .regular, color: muted)
    drawBar(x: 140, y: 215, width: 65, height: 7)
    drawText("STELYRA: ASTROLOGY AGENT", x: 140, y: 150, size: 36,
             weight: .semibold, color: muted, tracking: 2)
}
