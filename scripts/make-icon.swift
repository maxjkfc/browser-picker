#!/usr/bin/env swift
// Generates Resources/AppIcon.icns: a link (bottom) forking into three doors (top).
// Usage: swift scripts/make-icon.swift   (run from the repo root; needs `iconutil`)
import AppKit

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

/// Draws on a 1024x1024 canvas, origin bottom-left. Apple's template leaves ~100px of margin.
func draw(_ ctx: CGContext) {
    let body = NSBezierPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), xRadius: 186, yRadius: 186)

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 28, color: NSColor.black.withAlphaComponent(0.35).cgColor)
    color(0x3B2FC9).setFill()
    body.fill()
    ctx.restoreGState()

    NSGradient(colors: [color(0x5B9BFF), color(0x3B2FC9)])!.draw(in: body, angle: -90)

    let hub = CGPoint(x: 512, y: 470)
    let left = CGPoint(x: 290, y: 760), middle = CGPoint(x: 512, y: 775), right = CGPoint(x: 734, y: 760)

    let branches = NSBezierPath()
    branches.lineWidth = 58
    branches.lineCapStyle = .round
    branches.lineJoinStyle = .round
    branches.move(to: CGPoint(x: 512, y: 270))
    branches.line(to: hub)
    branches.curve(to: left, controlPoint1: CGPoint(x: 512, y: 610), controlPoint2: CGPoint(x: 290, y: 600))
    branches.move(to: hub)
    branches.line(to: middle)
    branches.move(to: hub)
    branches.curve(to: right, controlPoint1: CGPoint(x: 512, y: 610), controlPoint2: CGPoint(x: 734, y: 600))
    NSColor.white.setStroke()
    branches.stroke()

    func dot(_ center: CGPoint, _ radius: CGFloat, _ fill: NSColor) {
        fill.setFill()
        NSBezierPath(ovalIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)).fill()
    }
    dot(CGPoint(x: 512, y: 270), 50, .white)
    dot(left, 78, .white)
    dot(right, 78, .white)
    dot(middle, 88, color(0xFFC857)) // the door that is chosen
}

func render(pixels: Int) -> Data {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: pixels, height: pixels)
    NSGraphicsContext.saveGraphicsState()
    let context = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = context
    context.cgContext.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
    draw(context.cgContext)
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let iconset = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon-\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: iconset) }

for base in [16, 32, 128, 256, 512] {
    try render(pixels: base).write(to: iconset.appendingPathComponent("icon_\(base)x\(base).png"))
    try render(pixels: base * 2).write(to: iconset.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}

let out = "Resources/AppIcon.icns"
let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", iconset.path, "-o", out]
try process.run()
process.waitUntilExit()
guard process.terminationStatus == 0 else { fatalError("iconutil failed") }
try render(pixels: 1024).write(to: URL(fileURLWithPath: "/tmp/AppIcon-preview.png"))
print("wrote \(out)")
