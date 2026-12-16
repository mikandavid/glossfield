import AppKit

func sheen(_ r: R, withState: Int = 0) {
    let light = withState > 0
    grad(
        r,
        light
            ? [color(0xadeaff, 0.50), color(0x205d92, 0.62), color(0xbdeaff, 0.40)]
            : [color(0xc9f0ff, 0.26), color(0x1e3657, 0.26), color(0xd0eeff, 0.25)], 4)
    withPaint {
        shape(r.insetBy(dx: 1, dy: 1), 4).addClip()
        let ellipse = NSBezierPath(
            ovalIn: R(x: r.minX - r.width * 0.35, y: r.midY, width: r.width * 1.72, height: r.height * 1.4))
        NSGradient(colors: [color(0xffffff, 0.18), color(0xffffff, 0.05)])?.draw(in: ellipse, angle: 90)
        if light {
            let glow = NSBezierPath(ovalIn: R(x: r.minX - 9, y: r.minY - 25, width: r.width + 18, height: 57))
            NSGradient(colors: [color(0x96edff, 0.9), color(0x56bfff, 0.48), color(0x1ea4fa, 0)])?.draw(
                in: glow, relativeCenterPosition: .zero)
        }
    }
    edge(r, color(0x071624, 0.94), 4)
    edge(r.insetBy(dx: 1, dy: 1), color(0xf6ffff, light ? 0.85 : 0.51), 3, 0.85)
}
func drawGlass(_ r: R) {
    grad(r, [color(0x2c5e82), color(0x183a59), color(0x254967), color(0x40668b), color(0x567fa1)])
    withPaint {
        r.clip()
        let w = r.width
        for (start, width, alpha) in [
            (0.01, 0.110, 0.055), (0.14, 0.029, 0.062), (0.18, 0.006, 0.067), (0.31, 0.162, 0.059),
            (0.482, 0.042, 0.082), (0.74, 0.012, 0.055), (0.77, 0.06, 0.045), (0.905, 0.07, 0.047),
        ] {
            let x = w * start
            let p = NSBezierPath()
            p.move(to: P(x: x, y: 0))
            p.line(to: P(x: x + w * width, y: 0))
            p.line(to: P(x: x + w * width + 65, y: r.height))
            p.line(to: P(x: x + 65, y: r.height))
            p.close()
            NSGradient(colors: [color(0xc7efff, 0), color(0xffffff, alpha)])?.draw(in: p, angle: 32)
        }
        let p = NSBezierPath()
        p.move(to: P(x: 0, y: r.height * 0.50))
        p.curve(
            to: P(x: w, y: r.height * 0.58), controlPoint1: P(x: w * 0.25, y: r.height * 0.70),
            controlPoint2: P(x: w * 0.78, y: r.height * 0.43))
        p.line(to: P(x: w, y: r.height))
        p.line(to: P(x: 0, y: r.height))
        p.close()
        NSGradient(colors: [color(0xf2ffff, 0.11), color(0xc3ebff, 0.06)])?.draw(in: p, angle: 90)
    }
    fill(R(x: 0, y: r.maxY - 1, width: r.width, height: 1), color(0x071d34))
    fill(R(x: 0, y: r.maxY - 2, width: r.width, height: 1), color(0xd6f6ff, 0.88))
    fill(R(x: 0, y: 0, width: r.width, height: 1), color(0x172b43))
}
extension CPUActivity {
    var colors: [C] {
        switch self {
        case .quiet: return [color(0x79cbff), color(0xffffff)]
        case .working: return [color(0x23aeef), color(0x86eeff), color(0xffffff)]
        case .warm: return [color(0xf26709), color(0xff9a22), color(0xffdf83)]
        case .hot: return [color(0xe82e24), color(0xff5040), color(0xffada0)]
        }
    }
}
private let goldStrip = [color(0xffb000), color(0xfff16c), color(0xffffff)]
private func memoryLight(_ point: P, _ size: G) {
    let spot = R(x: point.x - size / 2, y: point.y - size / 2, width: size, height: size)
    fill(spot.insetBy(dx: -1, dy: -1), color(0x180c37), size)
    grad(spot, [color(0x8c43ee), color(0xd38aff), color(0xffebff)], size)
    edge(spot, color(0xeacaff), size, 0.65)
}
func drawActivity(_ box: R, _ front: Bool, _ usage: AppUsage?) {
    let tier = usage?.activity ?? .quiet
    // One lamp per signal, inside the glass. The frame carries active state
    // when the CPU strip has a color of its own.
    let memory = usage?.large == true
    let room = max(0, box.width - 10)
    let dot = memory ? min(5, room / 3) : 0
    let gap = memory ? min(5, room / 4) : 0
    let w = min(room - dot - gap, front && tier == .quiet ? 35 : G(19 + tier.rawValue * 8))
    let x = box.midX - (w + gap + dot) / 2
    let y = box.minY + 7.5
    if w >= 3 {
        let mark = R(x: x, y: y - 1.5, width: w, height: 3)
        fill(mark.insetBy(dx: -0.75, dy: -0.75), color(0x06121d), 2.25)
        grad(mark, front && tier == .quiet ? goldStrip : tier.colors, 1.5)
    }
    if dot >= 3 { memoryLight(P(x: x + w + gap + dot / 2, y: y), dot) }
}

class NamePlate: NSView {
    var usage: AppUsage?
    var text = ""
    var art: String?
    override func draw(_ dirtyRect: R) {
        if let art = art {
            let frame = bounds.insetBy(dx: 0, dy: 0)
            grad(frame, [color(0x24455c), color(0x81a8c7), color(0xaccfe8)], 6)
            edge(frame, color(0x132b40), 6)
            edge(frame.insetBy(dx: 1, dy: 1), color(0xd2ecff), 5)
            let inner = frame.insetBy(dx: 5, dy: 5)
            grad(inner, [color(0xd9ebf7), color(0xfafcff)], 3)
            edge(inner, color(0x1a3d59), 3)
            if let usage = usage {
                let left: G = 55
                let right = frame.width - 15
                let hasDetail = usage.processCount > 1
                let top = frame.maxY - 20
                picture(art, R(x: 13, y: top - 25, width: 34, height: 34))
                let count = hasDetail ? "\(usage.processCount) processes" : ""
                let reserve =
                    hasDetail
                    ? ceil((count as NSString).size(withAttributes: [.font: font(11)]).width) + 9 : 0
                label(
                    text, R(x: left, y: top - 10, width: right - left - reserve, height: 20), 14,
                    color(0x102e48), true, .left)
                if hasDetail {
                    label(
                        count, R(x: right - reserve, y: top - 9, width: reserve, height: 18), 11,
                        color(0x43627d), false, .right)
                }
                let y = top - 21
                let marker = R(x: left, y: y - 2, width: 13, height: 4)
                fill(marker.insetBy(dx: -0.75, dy: -0.75), color(0x193b55), 2.5)
                grad(marker, usage.activity.colors, 1.8)
                label(
                    "CPU " + usage.cpuText, R(x: left + 19, y: y - 10, width: 83, height: 20), 13,
                    color(0x0d2f49), true, .left)
                memoryLight(P(x: left + 112, y: y), 7)
                label(
                    "RAM " + usage.memoryText,
                    R(x: left + 123, y: y - 10, width: right - left - 121, height: 20), 13, color(0x0d2f49),
                    true, .left)
                if usage.showBusiest, let p = usage.busiest {
                    line(P(x: 13, y: 32), P(x: right, y: 32), color(0x92aec4), 0.7)
                    let amount = AppUsage.percent(p.percent)
                    let withPID = p.name + "  (PID " + String(p.pid) + ")"
                    let fits =
                        (withPID as NSString).size(withAttributes: [.font: font(12)]).width < frame.width
                        - 130
                    label("Top CPU", R(x: 14, y: 8, width: 54, height: 23), 11, color(0x43627d), false, .left)
                    label(
                        fits ? withPID : p.name, R(x: 68, y: 8, width: frame.width - 130, height: 23), 12,
                        color(0x163652), false, .left)
                    label(
                        amount, R(x: right - 49, y: 8, width: 50, height: 23), 12, color(0x163652), true,
                        .right)
                }
                return
            }
            let width = min(190, ceil((text as NSString).size(withAttributes: [.font: font(14)]).width))
            let x = floor(bounds.midX - (width + 36) / 2)
            picture(art, R(x: x, y: 10, width: 27, height: 27))
            label(
                text, R(x: x + 36, y: 0, width: width + 2, height: bounds.height), 14, color(0x0b243c), false,
                .left)
            return
        }
        let r = bounds.insetBy(dx: 2, dy: 2)
        grad(r, [color(0xdce9f5), color(0xfffefb)], 5)
        edge(r, color(0x243b51), 5)
        edge(r.insetBy(dx: 1, dy: 1), .white, 4)
        label(text, r, 14, color(0x0d1e2e))
    }
}
class Taskbar: Hover {
    private var hovered: Int?
    private var nameDelay: DispatchWorkItem?
    private var plate: Panel?
    func dismissName() {
        nameDelay?.cancel()
        nameDelay = nil
        plate?.orderOut(nil)
        hovered = nil
    }
    private func highlight(_ i: Int?) {
        guard i != hovered else { return }
        let previous = hovered
        dismissName()
        hovered = i
        for n in [previous, i].compactMap({ $0 }) { if let r = frames[n] { setNeedsDisplay(r) } }
        guard let i = i, !orbOpen, popupItem == nil, NSEvent.pressedMouseButtons == 0 else { return }
        let work = DispatchWorkItem { [weak self] in self?.showName(i) }
        nameDelay = work
        if items.indices.contains(i) {
            work.perform()
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.16, execute: work)
        }
    }
    private var readings = [String: AppUsage]()
    func updateReadings(_ next: [String: AppUsage]) {
        let old = readings
        readings = next
        for (i, item) in items.enumerated() where item.running {
            let from = old[item.id]
            let to = next[item.id]
            if (from?.activity ?? .quiet) != (to?.activity ?? .quiet)
                || (from?.large ?? false) != (to?.large ?? false), let r = frames[i]
            {
                setNeedsDisplay(R(x: r.minX, y: 0, width: r.width, height: 12))
            }
        }
        if let n = hovered, items.indices.contains(n), plate?.isVisible == true { showName(n) }
    }
    private func showName(_ i: Int) {
        guard i == hovered, hoverItem() == i, let strip = window, strip.isVisible, !orbOpen, popupItem == nil,
            NSEvent.pressedMouseButtons == 0, let name = names[i], let box = frames[i]
        else { return }
        let app = items.indices.contains(i)
        let reading = app && items[i].running ? readings[items[i].id] : nil
        let width: G =
            reading != nil
            ? 296 : app ? 258 : ceil((name as NSString).size(withAttributes: [.font: font(14)]).width) + 32
        let height: G = reading.map { $0.showBusiest ? 84 : 62 } ?? (app ? 47 : 35)
        let x = max(4, min(strip.frame.width - width - 4, box.midX - width / 2))
        let rect = R(
            x: strip.frame.minX + round(x), y: strip.frame.maxY + (app ? 0 : 4), width: width, height: height)
        let view = (plate?.contentView as? NamePlate) ?? NamePlate()
        view.text = name
        view.art = app ? items[i].art : nil
        view.usage = reading
        if plate == nil {
            let p = Panel(rect, level: strip.level.rawValue + 1, view)
            p.hasShadow = true
            p.ignoresMouseEvents = true
            plate = p
        } else if plate?.frame != rect {
            plate?.setFrame(rect, display: false)
        }
        view.needsDisplay = true
        if plate?.isVisible != true { plate?.orderFrontRegardless() }
    }
    private func hoverItem() -> Int? {
        if let n = hit(inside) { return n }
        if let pt = inside, let i = items.indices.dropLast().last, let r = frames[i], pt.x < r.minX,
            pt.x > r.minX - 15
        {
            return i
        }
        return nil
    }
    override func mouseMoved(with event: NSEvent) { highlight(hoverItem()) }
    override func mouseEntered(with event: NSEvent) { highlight(hoverItem()) }
    override func mouseExited(with event: NSEvent) {
        highlight(nil)
        needsDisplay = true
    }
    var items = [Item]()
    var active = ""
    var battery = power()
    var pushed: Int?
    var dropTarget: Int?
    var onAction: ((Int) -> Void)?
    var onOptions: ((NSEvent, Item?) -> Void)?
    var orbOpen = false
    var popupItem: Int?
    var soundMuted = false
    func updateSpeaker(_ muted: Bool) {
        if muted == soundMuted { return }
        soundMuted = muted
        if let r = frames[sound] { setNeedsDisplay(r) }
    }
    var names = [Int: String]()
    let orb = -1, chevron = -2, date = -3, energy = -4, sound = -5, desktop = -6
    var frames = [Int: R]()
    override init(frame: R) {
        super.init(frame: frame)
        registerForDraggedTypes(
            [.fileURL] + NSFilePromiseReceiver.readableDraggedTypes.map { NSPasteboard.PasteboardType($0) })
    }
    required init?(coder: NSCoder) { fatalError() }
    func refresh() {
        let w = bounds.width
        let h = bounds.height
        let startW = min(87, h + 11)
        let tray = w - 232
        frames = [
            orb: R(x: 0, y: 0, width: startW, height: h), chevron: R(x: tray, y: 0, width: 36, height: h),
            energy: R(x: tray + 36, y: 0, width: 36, height: h),
            sound: R(x: tray + 72, y: 0, width: 34, height: h),
            date: R(x: w - 126, y: 0, width: 106, height: h),
            desktop: R(x: w - 20, y: 0, width: 20, height: h),
        ]
        names = [
            orb: "Start", chevron: "Show the Mac Dock", energy: battery.0, sound: "Volume Mixer",
            date: dateString("EEEE, d MMMM yyyy"), desktop: "Show Desktop",
        ]
        let n = G(max(1, items.count))
        let step = max(1, min(65, floor((tray - 24 - startW) / n)))
        let groupWidth = step * n + 14
        var x = max(startW, min(floor((w - groupWidth) / 2), tray - groupWidth - 8))
        for (i, item) in items.enumerated() {
            if i == items.count - 2 { x += 14 }
            frames[i] = R(x: x, y: 0, width: step, height: h)
            names[i] = item.name
            x += step
        }
        needsDisplay = true
    }
    func hit(_ p: P?) -> Int? {
        guard let p = p else { return nil }
        return frames.first { $0.value.contains(p) }?.key
    }
    override func draw(_ dirtyRect: R) {
        let h = bounds.height
        guard let start = frames[orb] else { return }
        let hot = dropTarget ?? popupItem ?? hit(inside)
        drawGlass(bounds)
        let s = min(74, h - 2)
        if start.intersects(dirtyRect) {
            withPaint {
                dropShade(4, -1, 0.6)
                let pressed = orbOpen || pushed == orb
                let state = pressed ? "orb-pressed" : hot == orb ? "orb-hover" : "orb"
                let diameter = useClassic ? s : (pressed ? s - 5 : hot == orb ? s : s - 2)
                picture(
                    useClassic ? state : "orb",
                    R(
                        x: floor(start.midX - diameter / 2), y: floor((h - diameter) / 2), width: diameter,
                        height: diameter))
            }
        }
        for (i, item) in items.enumerated() {
            guard let box = frames[i], dirtyRect.intersects(box) else { continue }
            if i == items.count - 2 {
                for (offset, tone) in [(-8.0, 0x0d293e), (-7, 0xa0c7d7)] {
                    grad(
                        R(x: box.minX + offset, y: 3, width: 1, height: h - 6),
                        [color(tone, 0), color(tone, 0.93), color(tone, 0)])
                }
            }
            let front = item.running && !active.isEmpty && item.id == active
            guard box.width >= 4 else { continue }
            let cell = box.insetBy(dx: 0.6, dy: 1.55)
            if front {
                grad(
                    cell,
                    [color(0x935100), color(0xb8770c), color(0x60451d), color(0x967138), color(0xe4b461)], 5)
                edge(cell, color(0x582e00), 5, 1.1)
                edge(cell.insetBy(dx: 1.1, dy: 1.1), color(0xffebad), 4, 1.5)
            } else if item.running || hot == i {
                sheen(cell, withState: hot == i ? 1 : 0)
            }
            let baseline: G = item.running ? 11 : 4
            let size = floor(min(48, h * 0.795, box.width * 0.86, h - baseline - 4))
            let lift: G = (item.name == "Preview" || item.name == "QuickTime Player") ? round(size * 0.11) : 0
            let y = min(h - size - 3, max(baseline, floor((h - size) / 2) + lift)) + (pushed == i ? -1 : 0)
            withPaint {
                dropShade(2, -1, 0.55)
                picture(item.art, R(x: floor(box.midX - size / 2), y: y, width: size, height: size))
            }
            if item.running { drawActivity(box, front, readings[item.id]) }
        }
        if dirtyRect.maxX < bounds.width - 232 { return }
        guard let a = frames[chevron], let b = frames[energy], let c = frames[sound], let d = frames[date],
            let e = frames[desktop]
        else { return }
        if let n = hot, n < orb, let r = frames[n] { sheen(r.insetBy(dx: 0, dy: 2), withState: 1) }
        let y = round(h / 2)
        withPaint {
            dropShade(1, -1, 0.8)
            line(P(x: a.midX - 5, y: y - 2), P(x: a.midX, y: y + 3), .white, 1.9)
            line(P(x: a.midX, y: y + 3), P(x: a.midX + 5, y: y - 2), .white, 1.9)
            let cell = R(x: b.midX - 11, y: y - 6, width: 21, height: 12)
            edge(cell, .white, 2, 1.5)
            fill(R(x: b.midX + 11, y: y - 3, width: 2, height: 6), .white, 1)
            fill(
                R(x: cell.minX + 2.5, y: y - 3.5, width: 16 * G(battery.1) / 100, height: 7),
                battery.1 < 15 ? color(0xff6547) : battery.2 ? color(0x9cff69) : .white, 0.7)
            let speaker = NSBezierPath()
            for (i, p) in [(-11.0, -3.3), (-7, -3.3), (-2, -8), (-2, 8), (-7, 3.3), (-11, 3.3)].enumerated() {
                let v = P(x: c.midX + p.0, y: y + p.1)
                if i == 0 { speaker.move(to: v) } else { speaker.line(to: v) }
            }
            C.white.setFill()
            speaker.close()
            speaker.fill()
            if soundMuted {
                line(P(x: c.midX + 2, y: y - 3.5), P(x: c.midX + 9, y: y + 3.5), .white, 1.9)
                line(P(x: c.midX + 2, y: y + 3.5), P(x: c.midX + 9, y: y - 3.5), .white, 1.9)
            } else {
                for r in [5.0, 8.5, 12] {
                    let arc = NSBezierPath()
                    arc.appendArc(
                        withCenter: P(x: c.midX - 1, y: y), radius: r, startAngle: -43, endAngle: 43)
                    C.white.setStroke()
                    arc.lineWidth = 1.5
                    arc.stroke()
                }
            }
            let fs: G = h < 50 ? 12 : 14
            label(dateString("HH:mm"), R(x: d.minX, y: y, width: d.width, height: 20), fs)
            label(dateString("dd.MM.yyyy"), R(x: d.minX, y: y - 20, width: d.width, height: 20), fs)
        }
        grad(e, [color(0xffffff, 0.15), color(0xffffff, 0.02), color(0xffffff, 0.27)], 0, 70)
        edge(e, color(0x031929, 0.9))
        edge(e.insetBy(dx: 1, dy: 1), color(0xd6f1ff, 0.7), 0, 0.7)
    }
    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control) {
            rightMouseDown(with: event)
            return
        }
        dismissName()
        pushed = hit(convert(event.locationInWindow, from: nil))
        needsDisplay = true
    }
    override func mouseUp(with event: NSEvent) {
        defer {
            pushed = nil
            needsDisplay = true
        }
        guard let n = hit(convert(event.locationInWindow, from: nil)), n == pushed else { return }
        if items.indices.contains(n) && items[n].path != downloads.path {
            items[n].open()
        } else {
            onAction?(n)
        }
    }
    override func rightMouseDown(with event: NSEvent) {
        dismissName()
        let n = hit(convert(event.locationInWindow, from: nil)) ?? -1
        onOptions?(event, items.indices.contains(n) ? items[n] : nil)
    }
    private var spring: DispatchWorkItem?
    private func clearDrag() {
        spring?.cancel()
        spring = nil
        if let n = dropTarget, let r = frames[n] { setNeedsDisplay(r) }
        dropTarget = nil
    }
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        dismissName()
        return draggingUpdated(sender)
    }
    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        let n = hit(convert(sender.draggingLocation, from: nil))
        if dropTarget != n {
            clearDrag()
            if let i = n, items.indices.contains(i) {
                let app = items[i]
                if app.path.hasSuffix(".app") || app.path == "trash" || app.path == downloads.path {
                    dropTarget = i
                    if let r = frames[i] { setNeedsDisplay(r) }
                    if app.running && !app.id.isEmpty {
                        let work = DispatchWorkItem { [weak self] in
                            guard let self = self, self.dropTarget == i, self.items.indices.contains(i),
                                self.items[i].id == app.id,
                                self.hit(self.inside) == i, NSEvent.pressedMouseButtons != 0,
                                let target = NSRunningApplication.runningApplications(
                                    withBundleIdentifier: app.id
                                ).first
                            else { return }
                            target.unhide()
                            target.activate(options: [])
                        }
                        spring = work
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.62, execute: work)
                    }
                }
            }
        }
        guard let i = dropTarget, items.indices.contains(i) else { return [] }
        let allowed = sender.draggingSourceOperationMask
        if items[i].path == "trash" { return allowed.contains(.move) ? .move : [] }
        if allowed.contains(.copy) { return .copy }
        return allowed.contains(.generic) ? .generic : []
    }
    override func draggingExited(_ sender: NSDraggingInfo?) { clearDrag() }
    override func draggingEnded(_ sender: NSDraggingInfo) { clearDrag() }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        defer { clearDrag() }
        guard let i = dropTarget, items.indices.contains(i),
            hit(convert(sender.draggingLocation, from: nil)) == i
        else { return false }
        return FileDrop.take(sender.draggingPasteboard, for: items[i])
    }
}
