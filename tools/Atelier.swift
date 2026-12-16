// A small vector paint box and contact-sheet renderer. No screen capture,
// app extraction, third-party fonts, or cloud calls.
import AppKit

let args = Array(CommandLine.arguments.dropFirst())
typealias Rect = NSRect
typealias Point = NSPoint
func die(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}
func color(_ hex: String) -> NSColor {
    guard hex.count == 6, let x = UInt32(hex, radix: 16) else { die("Expected six hex digits, got \(hex)") }
    return NSColor(
        srgbRed: CGFloat(x >> 16) / 255, green: CGFloat((x >> 8) & 255) / 255, blue: CGFloat(x & 255) / 255,
        alpha: 1)
}
func image(_ path: String) -> NSImage {
    guard let im = NSImage(contentsOfFile: path), im.size.width > 0, im.size.height > 0 else {
        die("Cannot decode \(path)")
    }
    return im
}
func render(_ file: String, _ w: Int, _ h: Int, _ scale: Int = 1, _ block: () -> Void) throws {
    guard
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: w * scale, pixelsHigh: h * scale, bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0,
            bitsPerPixel: 0)
    else { die("Cannot allocate canvas") }
    rep.size = NSSize(width: w, height: h)
    guard let ctx = NSGraphicsContext(bitmapImageRep: rep) else { die("No context") }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = ctx
    ctx.imageInterpolation = .high
    block()
    NSGraphicsContext.restoreGraphicsState()
    guard let png = rep.representation(using: .png, properties: [:]) else { die("PNG encoding failed") }
    try png.write(to: URL(fileURLWithPath: file), options: .atomic)
}
struct Layer: Decodable {
    let kind: String
    let points: [CGFloat]
    let fill: [String]?
    let stroke: String?
    let width: CGFloat?
    let opacity: CGFloat?
    let radius: CGFloat?
    let angle: CGFloat?
    let shadow: CGFloat?
    func draw() {
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        let p = points
        guard p.count >= 4, p.count % 2 == 0, p.allSatisfy({ abs($0) <= 512 }) else {
            die("Invalid coordinates")
        }
        let box = Rect(x: p[0], y: p[1], width: p[2], height: p[3])
        let r = radius ?? 0
        let path: NSBezierPath
        switch kind {
        case "oval": path = NSBezierPath(ovalIn: box)
        case "rect": path = NSBezierPath(roundedRect: box, xRadius: r, yRadius: r)
        case "poly", "line":
            path = NSBezierPath()
            path.move(to: Point(x: p[0], y: p[1]))
            for i in stride(from: 2, to: p.count, by: 2) { path.line(to: Point(x: p[i], y: p[i + 1])) }
            if kind == "poly" { path.close() }
        default: die("Unknown shape \(kind)")
        }
        if let blur = shadow {
            let s = NSShadow()
            s.shadowOffset = NSSize(width: 0, height: -1.6)
            s.shadowColor = NSColor.black.withAlphaComponent(0.45)
            s.shadowBlurRadius = blur
            s.set()
        }
        let a = opacity ?? 1
        if let colors = fill, let first = colors.first {
            if colors.count == 1 {
                color(first).withAlphaComponent(a).setFill()
                path.fill()
            } else {
                NSGradient(colors: colors.map { color($0).withAlphaComponent(a) })?.draw(
                    in: path, angle: angle ?? 90)
            }
        }
        if let ink = stroke {
            color(ink).withAlphaComponent(a).setStroke()
            path.lineWidth = width ?? 1.5
            path.lineJoinStyle = .round
            path.lineCapStyle = .round
            path.stroke()
        }
    }
}
func text(_ title: String, _ box: Rect, _ size: CGFloat, _ tint: String) {
    let style = NSMutableParagraphStyle()
    style.alignment = .center
    style.lineBreakMode = .byTruncatingTail
    (title as NSString).draw(
        in: box,
        withAttributes: [
            .font: NSFont.systemFont(ofSize: size, weight: .semibold), .foregroundColor: color(tint),
            .paragraphStyle: style,
        ])
}
struct Tile: Decodable {
    let name: String
    let path: String
}
guard args.count == 3 else { die("Use ./glossfield icons --help") }
let input = URL(fileURLWithPath: args[1])
let output = args[2]
switch args[0] {
case "validate":
    let files = try JSONDecoder().decode([String].self, from: Data(contentsOf: input))
    for file in files {
        autoreleasepool {
            guard let data = try? Data(contentsOf: URL(fileURLWithPath: file)),
                let rep = NSBitmapImageRep(data: data), rep.hasAlpha
            else { die("Undecodable PNG: \(file)") }
            var solid = 0
            var clear = 0
            for y in 0..<32 {
                for x in 0..<32 {
                    let a =
                        rep.colorAt(x: x * rep.pixelsWide / 32, y: y * rep.pixelsHigh / 32)?.alphaComponent
                        ?? 0
                    if a > 0.6 { solid += 1 }
                    if a < 0.08 { clear += 1 }
                }
            }
            if solid < 70 || clear < 20 {
                die("Expected a visible silhouette and transparent margins: \(file)")
            }
        }
    }
case "paint":
    let layers = try JSONDecoder().decode([Layer].self, from: Data(contentsOf: input))
    try render(output, 128, 128, 2) { for layer in layers { layer.draw() } }
case "normalize":
    guard let rep = NSBitmapImageRep(data: try Data(contentsOf: input)), rep.hasAlpha else {
        die("Use a transparent PNG, not an opaque RGB canvas.")
    }
    var transparent = 0
    for y in 0..<32 {
        for x in 0..<32 {
            if let c = rep.colorAt(x: x * rep.pixelsWide / 32, y: y * rep.pixelsHigh / 32),
                c.alphaComponent < 0.08
            {
                transparent += 1
            }
        }
    }
    if transparent < 20 { die("PNG needs real transparent margins before normalization.") }
    let im = image(input.path)
    let scale = 248 / max(im.size.width, im.size.height)
    let w = im.size.width * scale
    let h = im.size.height * scale
    try render(output, 256, 256) { im.draw(in: Rect(x: 128 - w / 2, y: 128 - h / 2, width: w, height: h)) }
case "sheet":
    let tiles = try JSONDecoder().decode([Tile].self, from: Data(contentsOf: input))
    guard (1...25).contains(tiles.count) else { die("Supply 1–25 apps") }
    let cols = min(5, tiles.count)
    let rows = (tiles.count + cols - 1) / cols
    let w = cols * 216
    let h = rows * 191 + 56
    try render(output, w, h, 2) {
        color("102640").setFill()
        Rect(x: 0, y: 0, width: w, height: h).fill()
        text(
            "Glossfield   /   \(tiles.count) icon\(tiles.count==1 ? "":"s")",
            Rect(x: 0, y: h - 41, width: w, height: 26), 17, "dcf2ff")
        for (i, tile) in tiles.enumerated() {
            let x = (i % cols) * 216
            let y = (rows - i / cols - 1) * 191
            let im = image(tile.path)
            color("eff6fa").setFill()
            Rect(x: x, y: y + 64, width: 216, height: 127).fill()
            im.draw(in: Rect(x: x + 60, y: y + 86, width: 96, height: 96))
            text(tile.name, Rect(x: x + 6, y: y + 68, width: 204, height: 17), 13, "132d46")
            let strip = Rect(x: x, y: y + 1, width: 216, height: 63)
            NSGradient(starting: color("103153"), ending: color("487ea1"))?.draw(in: strip, angle: 90)
            for (dx, s) in [(42, 24), (101, 32), (169, 44)] {
                im.draw(in: Rect(x: x + dx - s / 2, y: y + 32 - s / 2, width: s, height: s))
            }
        }
    }
default: die("Unknown operation")
}
