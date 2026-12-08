import AppKit

let outputDirectory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let variants = [(16, ""), (32, ""), (128, ""), (256, ""), (512, ""),
                (16, "@2x"), (32, "@2x"), (128, "@2x"), (256, "@2x"), (512, "@2x")]

for (size, scale) in variants {
    let px = size * (scale.isEmpty ? 1 : 2)
    guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0),
        let context = NSGraphicsContext(bitmapImageRep: bitmap) else { continue }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    let scale = CGFloat(px) / 512
    context.cgContext.scaleBy(x: scale, y: scale)
    let background = NSBezierPath(roundedRect: NSRect(x: 28, y: 28, width: 456, height: 456), xRadius: 106, yRadius: 106)
    NSColor(srgbRed: 0.06, green: 0.13, blue: 0.15, alpha: 1).setFill()
    background.fill()
    NSColor(srgbRed: 0.4, green: 0.94, blue: 0.77, alpha: 1).setFill()
    NSBezierPath(roundedRect: NSRect(x: 113, y: 125, width: 135, height: 262), xRadius: 28, yRadius: 28).fill()
    NSColor(srgbRed: 0.20, green: 0.53, blue: 0.52, alpha: 1).setFill()
    NSBezierPath(roundedRect: NSRect(x: 265, y: 125, width: 134, height: 262), xRadius: 28, yRadius: 28).fill()
    NSColor(srgbRed: 0.06, green: 0.13, blue: 0.15, alpha: 1).setFill()
    NSBezierPath(roundedRect: NSRect(x: 139, y: 344, width: 75, height: 14), xRadius: 7, yRadius: 7).fill()
    NSGraphicsContext.restoreGraphicsState()
    let suffix = px == size ? "" : "@2x"
    try bitmap.representation(using: .png, properties: [:])!.write(to: outputDirectory.appendingPathComponent("icon_\(size)x\(size)\(suffix).png"))
}
