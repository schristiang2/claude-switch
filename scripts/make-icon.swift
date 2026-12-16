// Draws the app icon (a 🔄-style blue tile with two white circling arrows)
// and writes Resources/AppIcon.icns. Original artwork drawn in code, so the
// repo doesn't ship Apple's emoji or SF Symbols images.
//
// Usage: swift scripts/make-icon.swift

import AppKit
import zlib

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

/// Re-deflates a PNG's image data at maximum compression. AppKit writes
/// PNGs with weak settings; this keeps every pixel and roughly halves the size.
func recompress(_ png: Data) -> Data {
    let bytes = [UInt8](png)
    func u32(_ i: Int) -> Int { Int(bytes[i]) << 24 | Int(bytes[i+1]) << 16 | Int(bytes[i+2]) << 8 | Int(bytes[i+3]) }

    // Split into chunks; collect the compressed image data.
    var chunks: [(type: String, data: [UInt8])] = []
    var idat: [UInt8] = []
    var i = 8
    while i + 8 <= bytes.count {
        let length = u32(i)
        let type = String(bytes: bytes[(i+4)..<(i+8)], encoding: .ascii) ?? ""
        let data = Array(bytes[(i+8)..<(i+8+length)])
        if type == "IDAT" { idat += data } else { chunks.append((type, data)) }
        i += 12 + length
    }

    // Inflate.
    var raw: [UInt8] = []
    var stream = z_stream()
    guard inflateInit_(&stream, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size)) == Z_OK else { return png }
    var buffer = [UInt8](repeating: 0, count: 1 << 16)
    idat.withUnsafeMutableBufferPointer { input in
        stream.next_in = input.baseAddress
        stream.avail_in = uInt(input.count)
        var status: Int32 = Z_OK
        repeat {
            buffer.withUnsafeMutableBufferPointer { out in
                stream.next_out = out.baseAddress
                stream.avail_out = uInt(out.count)
                status = inflate(&stream, Z_NO_FLUSH)
                raw += out[0..<(out.count - Int(stream.avail_out))]
            }
        } while status == Z_OK
    }
    inflateEnd(&stream)

    // Deflate at level 9.
    var bound = compressBound(uLong(raw.count))
    var packed = [UInt8](repeating: 0, count: Int(bound))
    guard compress2(&packed, &bound, raw, uLong(raw.count), 9) == Z_OK else { return png }
    packed.removeSubrange(Int(bound)...)
    guard packed.count < idat.count else { return png }

    // Reassemble: IDAT goes right before IEND.
    var out = Array(bytes[0..<8])
    func append(_ type: String, _ data: [UInt8]) {
        let typeBytes = Array(type.utf8)
        withUnsafeBytes(of: UInt32(data.count).bigEndian) { out += $0 }
        out += typeBytes + data
        let crc = crc32(crc32(0, typeBytes, uInt(typeBytes.count)), data, uInt(data.count))
        withUnsafeBytes(of: UInt32(crc).bigEndian) { out += $0 }
    }
    for chunk in chunks {
        if chunk.type == "IEND" { append("IDAT", packed) }
        append(chunk.type, chunk.data)
    }
    return Data(out)
}

try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    try recompress(drawIcon(size: base)).write(to: iconset.appendingPathComponent("icon_\(base)x\(base).png"))
    try recompress(drawIcon(size: base * 2)).write(to: iconset.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
try FileManager.default.createDirectory(at: output.deletingLastPathComponent(), withIntermediateDirectories: true)

let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", output.path]
try iconutil.run()
iconutil.waitUntilExit()
guard iconutil.terminationStatus == 0 else { print("iconutil failed"); exit(1) }

// iconutil re-encodes the PNGs with weak compression, so recompress each
// PNG inside the finished .icns. (Entries: 4-byte type, 4-byte length.)
let icns = [UInt8](try Data(contentsOf: output))
var entries: [UInt8] = []
var offset = 8
while offset + 8 <= icns.count {
    let length = Int(icns[offset+4]) << 24 | Int(icns[offset+5]) << 16
        | Int(icns[offset+6]) << 8 | Int(icns[offset+7])
    var payload = Data(icns[(offset+8)..<(offset+length)])
    if payload.starts(with: [0x89, 0x50, 0x4E, 0x47]) { payload = recompress(payload) }
    entries += icns[offset..<(offset+4)]
    withUnsafeBytes(of: UInt32(payload.count + 8).bigEndian) { entries += $0 }
    entries += payload
    offset += length
}
var file: [UInt8] = Array("icns".utf8)
withUnsafeBytes(of: UInt32(entries.count + 8).bigEndian) { file += $0 }
try Data(file + entries).write(to: output)

let preview = root.appendingPathComponent("Resources/AppIcon-preview.png")
try? FileManager.default.removeItem(at: preview)
try FileManager.default.copyItem(at: iconset.appendingPathComponent("icon_512x512@2x.png"), to: preview)
print("wrote \(output.path)")
