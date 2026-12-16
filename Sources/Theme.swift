import AppKit
import IOKit.ps

let ws = NSWorkspace.shared
let fm = FileManager.default
let home = fm.homeDirectoryForCurrentUser
typealias R = NSRect
typealias P = NSPoint
typealias C = NSColor
typealias G = CGFloat
func color(_ hex: Int, _ a: G = 1) -> C {
    C(
        srgbRed: G((hex >> 16) & 255) / 255, green: G((hex >> 8) & 255) / 255, blue: G(hex & 255) / 255,
        alpha: a)
}
func shape(_ r: R, _ rad: G = 0) -> NSBezierPath { NSBezierPath(roundedRect: r, xRadius: rad, yRadius: rad) }
func fill(_ r: R, _ c: C, _ rad: G = 0) {
    c.setFill()
    shape(r, rad).fill()
}
func edge(_ r: R, _ c: C, _ rad: G = 0, _ w: G = 1) {
    let p = shape(r.insetBy(dx: w / 2, dy: w / 2), rad)
    c.setStroke()
    p.lineWidth = w
    p.stroke()
}
func grad(_ r: R, _ colors: [C], _ rad: G = 0, _ angle: G = 90) {
    NSGradient(colors: colors)?.draw(in: shape(r, rad), angle: angle)
}
func line(_ a: P, _ b: P, _ c: C, _ width: G = 1) {
    let p = NSBezierPath()
    p.move(to: a)
    p.line(to: b)
    c.setStroke()
    p.lineWidth = width
    p.lineCapStyle = .round
    p.stroke()
}
func dropShade(_ radius: G = 3, _ dy: G = -1, _ opacity: G = 0.75) {
    let s = NSShadow()
    s.shadowColor = color(0, opacity)
    s.shadowOffset = NSSize(width: 0, height: dy)
    s.shadowBlurRadius = radius
    s.set()
}
func withPaint(_ block: () -> Void) {
    NSGraphicsContext.saveGraphicsState()
    block()
    NSGraphicsContext.restoreGraphicsState()
}
func font(_ size: G, _ bold: Bool = false) -> NSFont {
    NSFont(name: bold ? "Tahoma-Bold" : "Tahoma", size: size)
        ?? NSFont.systemFont(ofSize: size, weight: bold ? .bold : .regular)
}
func label(
    _ str: String, _ r: R, _ size: G, _ c: C = .white, _ bold: Bool = false,
    _ align: NSTextAlignment = .center, _ face: NSFont? = nil
) {
    let style = NSMutableParagraphStyle()
    style.alignment = align
    style.lineBreakMode = .byTruncatingTail
    let f = face ?? font(size, bold)
    let h = ceil(f.ascender - f.descender + f.leading) + 2
    (str as NSString).draw(
        in: R(x: r.minX, y: floor(r.midY - h / 2), width: r.width, height: h),
        withAttributes: [.foregroundColor: c, .font: f, .paragraphStyle: style])
}
func dateString(_ format: String) -> String {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_GB")
    f.dateFormat = format
    return f.string(from: Date())
}
// Keep the Dock-sized bitmap, including for large custom Finder icons.
let tileCache: NSCache<NSString, NSImage> = {
    let c = NSCache<NSString, NSImage>()
    c.countLimit = 38
    c.totalCostLimit = 1_900_000
    return c
}()
func smallIcon(_ source: NSImage, side: Int) -> NSImage {
    let size = NSSize(width: side, height: side)
    guard
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
        let ctx = NSGraphicsContext(bitmapImageRep: rep)
    else { return source }
    withPaint {
        NSGraphicsContext.current = ctx
        ctx.imageInterpolation = .high
        source.draw(in: R(origin: .zero, size: size))
    }
    let im = NSImage(size: size)
    im.addRepresentation(rep)
    im.cacheMode = .never
    return im
}
func icon(_ name: String) -> NSImage {
    if let image = tileCache.object(forKey: name as NSString) { return image }
    var image: NSImage?
    if name.hasPrefix("/") {
        image = name.hasSuffix(".app") ? ws.icon(forFile: name) : NSImage(contentsOfFile: name)
    } else {
        let local = pack.appendingPathComponent("Shell/" + name + ".png")
        if useClassic { image = NSImage(contentsOf: local) }
        if image == nil {
            image = NSImage(contentsOf: assets.appendingPathComponent("Shell/" + name + ".png"))
        }
    }
    let im = image ?? ws.icon(forFile: "/Applications")
    let side = name.hasPrefix("orb") ? 112 : 100
    let tile = smallIcon(im, side: side)
    tileCache.setObject(tile, forKey: name as NSString, cost: side * side * 4)
    return tile
}
func picture(_ name: String, _ r: R, _ opacity: G = 1) {
    NSGraphicsContext.current?.imageInterpolation = .high
    icon(name).draw(in: r, from: .zero, operation: .sourceOver, fraction: opacity)
}
struct Item: Equatable {
    var name: String
    var art: String
    var path: String
    var id: String = ""
    var running: Bool = false
    init(_ n: String, _ a: String, _ p: String, _ i: String = "") {
        name = n
        art = a
        path = p
        id = i
    }
    init(_ url: URL, id: String = "") {
        let n = url.deletingPathExtension().lastPathComponent
        self.init(n, appArtwork(id, n, url.path), url.path, id)
    }
    func open() {
        if path == "trash" {
            ws.open(
                [home.appendingPathComponent(".Trash", isDirectory: true)],
                withApplicationAt: URL(fileURLWithPath: finder.path),
                configuration: NSWorkspace.OpenConfiguration()
            ) { _, error in if let error = error { NSLog("Recycle Bin %@", error.localizedDescription) } }
            return
        }
        let url = URL(fileURLWithPath: path)
        if path.hasSuffix(".app") {
            ws.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration()) { _, error in
                if let error = error { NSLog("Launch error %@", error.localizedDescription) }
            }
        } else {
            ws.open(url)
        }
    }
}
let finder = Item(
    "Finder", appArtwork("com.apple.finder", "Finder", ""), "/System/Library/CoreServices/Finder.app",
    "com.apple.finder")
#if FIXTURES
    let downloads = Item("Downloads", "downloads", base.appendingPathComponent("samples").path)
#else
    let downloads = Item("Downloads", "downloads", home.appendingPathComponent("Downloads").path)
#endif
let settings = Item(
    "Control Panel", "settings", "/System/Applications/System Settings.app", "com.apple.systempreferences")
let computer = Item("Computer", "computer", "/")
let documents = Item("My Documents", "documents", home.appendingPathComponent("Documents").path)
let browser: Item = {
    if let url = ws.urlForApplication(toOpen: URL(string: "https://example.org")!) {
        let identifier = Bundle(url: url)?.bundleIdentifier ?? ""
        if useClassic { return Item("Internet Explorer", "browser", url.path, identifier) }
        return Item(url, id: identifier)
    }
    return Item(URL(fileURLWithPath: "/Applications/Safari.app"), id: "com.apple.Safari")
}()
let bin = Item("Recycle Bin", "full", "trash")
func appItem(_ name: String) -> Item { Item(URL(fileURLWithPath: "/System/Applications/\(name).app")) }
func pinned() -> [Item] {
    let defaults = UserDefaults(suiteName: "com.apple.dock")
    let tiles = defaults?.array(forKey: "persistent-apps") as? [[String: Any]] ?? []
    var seen = Set([finder.id])
    return [finder]
        + tiles.compactMap { tile in
            guard let data = tile["tile-data"] as? [String: Any],
                let file = data["file-data"] as? [String: Any], let str = file["_CFURLString"] as? String,
                let url = URL(string: str)
            else { return nil }
            guard url.isFileURL, url.pathExtension == "app", fm.fileExists(atPath: url.path) else {
                return nil
            }
            let id = data["bundle-identifier"] as? String ?? Bundle(url: url)?.bundleIdentifier ?? ""
            guard seen.insert(id.isEmpty ? url.path : id).inserted else { return nil }
            return Item(url, id: id)
        }
}
func power() -> (String, Int, Bool) {
    if let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
        let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef]
    {
        for source in list {
            if let d = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                let value = d["Current Capacity"] as? Int
            {
                let onAC = (d["Power Source State"] as? String) == "AC Power"
                return ("Battery \(value)%" + (onAC ? " • Plugged in" : ""), value, onAC)
            }
        }
    }
    return ("Power", 100, true)
}
class Panel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    init(_ rect: R, level: Int, _ view: NSView) {
        super.init(
            contentRect: rect, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false
        )
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isMovable = false
        animationBehavior = .none
        self.level = NSWindow.Level(rawValue: level)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        acceptsMouseMovedEvents = true
        contentView = view
    }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}
class Hover: NSView {
    var inside: P? {
        guard let window = window else { return nil }
        let p = convert(window.mouseLocationOutsideOfEventStream, from: nil)
        return bounds.contains(p) ? p : nil
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for a in trackingAreas { removeTrackingArea(a) }
        addTrackingArea(
            NSTrackingArea(
                rect: .zero, options: [.activeAlways, .inVisibleRect, .mouseEnteredAndExited, .mouseMoved],
                owner: self, userInfo: nil))
    }
    override func mouseMoved(with event: NSEvent) { needsDisplay = true }
    override func mouseEntered(with event: NSEvent) { needsDisplay = true }
    override func mouseExited(with event: NSEvent) { needsDisplay = true }
}
