// Draws the app icon (a 🔄-style blue tile with two white circling arrows)
// and writes Resources/AppIcon.icns. Original artwork drawn in code, so the
// repo doesn't ship Apple's emoji or SF Symbols images.
//
// Usage: swift scripts/make-icon.swift

import AppKit

let root = URL(fileURLWithPath: CommandLine.arguments[0])
    .deletingLastPathComponent().deletingLastPathComponent()
let iconset = FileManager.default.temporaryDirectory
    .appendingPathComponent("AppIcon-\(UUID().uuidString).iconset")
let output = root.appendingPathComponent("Resources/AppIcon.icns")

func drawIcon(size: Int) -> Data {
    let s = CGFloat(size)
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext
    let k = s / 1024 // design on a 1024 canvas

    // Tile: macOS icon grid (824pt square, inset 100pt), soft drop shadow.
    let tile = CGRect(x: 100 * k, y: 100 * k, width: 824 * k, height: 824 * k)
    let tilePath = CGPath(roundedRect: tile, cornerWidth: 185 * k, cornerHeight: 185 * k, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10 * k), blur: 24 * k,
                  color: NSColor.black.withAlphaComponent(0.25).cgColor)
    ctx.addPath(tilePath)
    ctx.setFillColor(NSColor(red: 0.24, green: 0.52, blue: 0.95, alpha: 1).cgColor)
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(tilePath)
    ctx.clip()
    let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [
        NSColor(red: 0.36, green: 0.64, blue: 1.00, alpha: 1).cgColor,
        NSColor(red: 0.16, green: 0.42, blue: 0.90, alpha: 1).cgColor,
    ] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: tile.maxY),
                           end: CGPoint(x: 0, y: tile.minY), options: [])
    ctx.restoreGState()

    // Two arrows chasing each other around a circle.
    let center = CGPoint(x: 512 * k, y: 512 * k)
    let radius = 235 * k
    let line = 78 * k
    let headLength = 120 * k
    let headWidth = 105 * k
    ctx.setStrokeColor(NSColor.white.cgColor)
    ctx.setFillColor(NSColor.white.cgColor)
    ctx.setLineWidth(line)
    ctx.setLineCap(.round)

    for startDeg in [30.0, 210.0] {
        let start = startDeg * .pi / 180
        let end = (startDeg + 120) * .pi / 180
        // Arc stops short so the arrowhead covers its end.
        let arcEnd = end - Double(headLength * 0.45 / radius)
        ctx.addArc(center: center, radius: radius, startAngle: start, endAngle: arcEnd, clockwise: false)
        ctx.strokePath()

        let p = CGPoint(x: center.x + radius * cos(end), y: center.y + radius * sin(end))
        let tangent = CGPoint(x: -sin(end), y: cos(end)) // counterclockwise direction
        let normal = CGPoint(x: cos(end), y: sin(end))
        let base = CGPoint(x: p.x - tangent.x * headLength * 0.5, y: p.y - tangent.y * headLength * 0.5)
        let tip = CGPoint(x: p.x + tangent.x * headLength * 0.5, y: p.y + tangent.y * headLength * 0.5)
        ctx.move(to: tip)
        ctx.addLine(to: CGPoint(x: base.x + normal.x * headWidth, y: base.y + normal.y * headWidth))
        ctx.addLine(to: CGPoint(x: base.x - normal.x * headWidth, y: base.y - normal.y * headWidth))
        ctx.closePath()
        ctx.fillPath()
    }

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    try drawIcon(size: base).write(to: iconset.appendingPathComponent("icon_\(base)x\(base).png"))
    try drawIcon(size: base * 2).write(to: iconset.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
try FileManager.default.createDirectory(at: output.deletingLastPathComponent(), withIntermediateDirectories: true)

let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", output.path]
try iconutil.run()
iconutil.waitUntilExit()
try? FileManager.default.copyItem(
    at: iconset.appendingPathComponent("icon_512x512@2x.png"),
    to: root.appendingPathComponent("Resources/AppIcon-preview.png")
)
print(iconutil.terminationStatus == 0 ? "wrote \(output.path)" : "iconutil failed")
