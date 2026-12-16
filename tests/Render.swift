import AppKit

// Draw the real views against fixture data. No screen recording or app inventory.
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let samples = [
    "Dia", "Warp", "Microsoft Teams", "Slack", "Google Chrome", "Preview", "QuickTime Player",
    "System Settings",
    "Calendar", "Xcode", "Ghostty",
]
func draw(_ v: NSView, _ x: CGFloat, _ y: CGFloat) {
    withPaint {
        let transform = NSAffineTransform()
        transform.translateX(by: x, yBy: y)
        transform.concat()
        v.bounds.clip()
        v.draw(v.bounds)
    }
}
for (w, h) in [(1440, 900), (840, 640)] {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: w * 2, pixelsHigh: h * 2, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: w, height: h)
    withPaint {
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)!
        let background = CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : "Bliss"
        let wall = NSImage(contentsOf: pack.appendingPathComponent("Wallpapers/" + background + ".jpg"))!
        let scale = max(CGFloat(w) / wall.size.width, CGFloat(h) / wall.size.height)
        let width = wall.size.width * scale
        let height = wall.size.height * scale
        wall.draw(
            in: R(x: (CGFloat(w) - width) / 2, y: (CGFloat(h) - height) / 2, width: width, height: height))
        let bar = Taskbar(frame: R(x: 0, y: 0, width: w, height: 56))
        var tasks = [finder]
        for (i, s) in samples.prefix(w > 1000 ? 11 : 8).enumerated() {
            var item = Item(s, appArtwork("", s, ""), "", s)
            item.running = [0, 1, 3, 7].contains(i)
            tasks.append(item)
            precondition(!item.art.isEmpty, s)
        }
        tasks[0].running = true
        bar.items = tasks + [downloads, bin]
        bar.active = "Dia"
        bar.battery = ("Battery", 85, false)
        bar.refresh()
        bar.updateReadings(["Warp": AppUsage(cpu: 25, bytes: 1024, memory: 5000, previous: nil)])
        draw(bar, 0, 0)
        let top = CGFloat(h) - 10
        let x = CGFloat(w) - 177
        let weather = WeatherGlass(frame: R(x: 0, y: 0, width: 194, height: 128))
        weather.update()
        draw(ClockFace(frame: R(x: 0, y: 0, width: 154, height: 154)), x, top - 154)
        draw(weather, x - 20, top - 285)
        draw(CalendarLeaf(frame: R(x: 0, y: 0, width: 154, height: 156)), x, top - 445)
        let meters = Meters(frame: R(x: 0, y: 0, width: 196, height: 146))
        meters.cpu = 0.28
        meters.ram = 0.67
        draw(meters, x - 16, top - 580)
        let internet = Item("Internet Explorer", "browser", "")
        for (i, item) in [bin, computer, documents, internet, settings].enumerated() {
            let shortcut = Shortcut(frame: R(x: 0, y: 0, width: 132, height: 84))
            shortcut.item = item
            draw(shortcut, 6, top - CGFloat((i + 1) * 89))
        }
    }
    try rep.representation(using: .png, properties: [:])!.write(
        to: base.appendingPathComponent("desktop-\(w).png"))
}
