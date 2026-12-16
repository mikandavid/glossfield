import AppKit

func circle(_ x: G, _ y: G, _ r: G) -> NSBezierPath {
    NSBezierPath(ovalIn: R(x: x - r, y: y - r, width: r * 2, height: r * 2))
}
func disc(_ x: G, _ y: G, _ r: G, _ colors: [Int], _ angle: G = 90) {
    NSGradient(colors: colors.map { color($0) })?.draw(in: circle(x, y, r), angle: angle)
}
func radial(_ x: G, _ y: G, _ r: G, _ colors: [Int]) {
    NSGradient(colors: colors.map { color($0) })?.draw(
        in: circle(x, y, r), relativeCenterPosition: P(x: -0.12, y: 0.22))
}
func point(_ x: G, _ y: G, _ radius: G, _ degree: G) -> P {
    let a = degree * .pi / 180
    return P(x: x + radius * sin(a), y: y + radius * cos(a))
}
func glass(_ x: G, _ y: G, _ r: G) {
    withPaint {
        circle(x, y, r).addClip()
        let p = NSBezierPath(ovalIn: R(x: x - 1.6 * r, y: y - 0.09 * r, width: r * 3.2, height: r * 1.6))
        NSGradient(colors: [color(0xffffff, 0.22), color(0xffffff, 0.025), color(0xffffff, 0.55)])?.draw(
            in: p, angle: 90)
    }
}
func rim(_ x: G, _ y: G, _ r: G) {
    withPaint {
        dropShade(5, -3, 0.65)
        disc(x, y, r, [0x141d2a, 0xeaf0f3])
    }
    disc(x, y, r - 1.1, [0x667488, 0xedf2f6, 0x89949e, 0x3e4a5a, 0xd7e3eb, 0xffffff], 67)
    disc(x, y, r * 0.934, [0xeff4f8, 0x627082, 0x121f2b], 80)
    disc(x, y, r * 0.903, [0x172637, 0x1e2d38])
}
class ClockFace: Hover {
    override func draw(_ dirtyRect: R) {
        let x = bounds.midX
        let y = bounds.midY + 1
        let r = min(x, y) - 9
        rim(x, y, r)
        radial(x, y, r * 0.896, [0xffffff, 0xf5f8fc, 0xdce5ec, 0xc0cbd8])
        for i in 0..<60 {
            let a = G(i) * 6
            line(
                point(x, y, r * 0.849, a), point(x, y, r * (i % 5 == 0 ? 0.756 : 0.812), a),
                color(i % 5 == 0 ? 0x152536 : 0x5e7181), i % 5 == 0 ? 2 : 0.8)
            if i % 5 == 0 {
                let p = point(x, y, r * 0.61, a)
                label(
                    i == 0 ? "12" : String(i / 5), R(x: p.x - 16, y: p.y - 11, width: 32, height: 22),
                    r * 0.215, color(0x192331), false, .center, NSFont(name: "Arial", size: r * 0.222))
            }
        }
        let d = Calendar.current.dateComponents([.hour, .minute, .second], from: Date())
        let second = G(d.second ?? 0) * 6
        let minute = G(d.minute ?? 0) * 6 + second / 60
        let hour = G((d.hour ?? 0) % 12) * 30 + minute / 12
        withPaint {
            dropShade(2, -1, 0.42)
            for (a, len, width) in [(hour, 0.46, 4.2), (minute, 0.71, 2.9)] {
                line(point(x, y, -7, a), point(x, y, r * len, a), color(0x1b2b3b), width)
                line(point(x, y, 7, a), point(x, y, r * len - 3, a), color(0x607a93), width * 0.36)
            }
            line(point(x, y, -r * 0.24, second), point(x, y, r * 0.78, second), color(0xc6180d), 1.25)
            disc(x, y, 4.3, [0x761001, 0xf13618])
            disc(x, y, 2.4, [0xbfc6d1, 0xffffff])
        }
        glass(x, y, r * 0.89)
    }
    override func mouseUp(with event: NSEvent) { if inside != nil { appItem("Clock").open() } }
}
class CalendarLeaf: Hover {
    override func draw(_ dirtyRect: R) {
        let b = bounds.insetBy(dx: 12, dy: 11)
        withPaint {
            dropShade(5, -3, 0.7)
            grad(b, [color(0x8e4308), color(0xef8d23)], 8)
        }
        for i in 0..<4 {
            let s = G(i)
            let sheet = R(
                x: b.minX + 4 - s, y: b.minY + 1 + s * 1.8, width: b.width - 8 + s * 2, height: b.height - 9)
            grad(sheet, [color(0x974509), color(0xffde80), color(0xfa8015)], 6)
            edge(sheet, color(0x763300, 0.75), 6, 0.8)
        }
        let page = R(x: b.minX, y: b.minY + 7, width: b.width, height: b.height - 7)
        grad(page, [color(0xe66103), color(0xf88607), color(0xffac20), color(0xf87600)], 6)
        withPaint {
            shape(page, 6).addClip()
            grad(
                R(x: page.minX, y: page.maxY - 32, width: page.width, height: 32),
                [color(0xb43500), color(0xed5201), color(0xff8927)], 0)
            fill(R(x: page.minX, y: page.maxY - 33, width: page.width, height: 1), color(0xffde85))
            for x in [page.minX + 12, page.maxX - 12] {
                disc(x, page.maxY - 15, 3.8, [0x71310b, 0xffbd66])
                disc(x, page.maxY - 15, 2.9, [0x818893, 0xfaffff])
            }
            grad(
                R(x: page.minX, y: page.midY, width: page.width, height: page.height / 2),
                [color(0xffffff, 0.03), color(0xffffff, 0.17)])
        }
        edge(page, color(0x903600), 6)
        edge(page.insetBy(dx: 1, dy: 1), color(0xffe6a3, 0.85), 5)
        withPaint {
            dropShade(2, -1, 0.48)
            label(
                dateString("EEEE"), R(x: page.minX, y: page.maxY - 31, width: page.width, height: 31), 16,
                .white, true)
            label(
                dateString("d"),
                R(x: page.minX, y: page.minY + 24, width: page.width, height: page.height - 53), 70, .white,
                false, .center, NSFont(name: "Arial", size: 63))
            label(
                dateString("MMMM yyyy"), R(x: page.minX, y: page.minY + 3, width: page.width, height: 26), 14,
                .white)
        }
    }
    override func mouseUp(with event: NSEvent) { if inside != nil { appItem("Calendar").open() } }
}
class Meters: Hover {
    var cpu: G = 0, ram: G = 0
    var prev: (UInt32, UInt32)?
    func tick() {
        var t = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: t) / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &t) { p in
            p.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        if result == KERN_SUCCESS {
            let (user, system, idle, nice) = t.cpu_ticks
            let sum = user &+ system &+ idle &+ nice
            if let prev = prev, sum != prev.0 {
                cpu = min(1, max(0, 1 - G(idle &- prev.1) / G(sum &- prev.0)))
            }
            self.prev = (sum, idle)
        }
        var stats = vm_statistics64()
        count = mach_msg_type_number_t(MemoryLayout.size(ofValue: stats) / MemoryLayout<integer_t>.size)
        let rc = withUnsafeMutablePointer(to: &stats) { p in
            p.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        if rc == KERN_SUCCESS {
            let pages =
                G(stats.internal_page_count) + G(stats.wire_count) + G(stats.compressor_page_count)
                - G(stats.purgeable_count)
            ram = max(0, min(1, pages * G(vm_kernel_page_size) / G(ProcessInfo.processInfo.physicalMemory)))
        }
        needsDisplay = true
    }
    func gauge(_ x: G, _ y: G, _ r: G, _ value: G, _ title: String) {
        rim(x, y, r)
        radial(x, y, r * 0.89, [0x444b54, 0x242a34, 0x0c1219])
        for i in 0...40 {
            let a = G(i) * 6 - 120
            line(
                point(x, y, r * 0.81, a), point(x, y, r * (i % 4 == 0 ? 0.68 : 0.765), a),
                i > 33 ? color(0xff5a26) : color(0xf3f8fc), i % 4 == 0 ? 1.65 : 0.72)
        }
        label(
            title, R(x: x - r / 2, y: y + r * 0.24 - 8, width: r, height: 16), r * 0.18, color(0xd2dbe5), true
        )
        let a = 240 * value - 120
        withPaint {
            dropShade(2, -1, 0.85)
            line(point(x, y, -r * 0.18, a), point(x, y, r * 0.728, a), color(0xff4a15), 2.6)
            line(point(x, y, 0, a), point(x, y, r * 0.7, a), color(0xffc167), 0.7)
            disc(x, y, r * 0.104, [0x202734, 0xe3eef4])
            disc(x, y, r * 0.071, [0x1e2732, 0x596068])
        }
        let slot = R(x: x - r * 0.445, y: y - r * 0.55, width: r * 0.89, height: r * 0.36)
        fill(slot, color(0x090c13), 2)
        edge(slot, color(0x80868a), 2, 0.65)
        label("\(Int(round(value*100)))%", slot, r * 0.235, color(0xf4f8fa))
        glass(x, y, r * 0.877)
    }
    override func draw(_ dirtyRect: R) {
        gauge(69, 75, 59, cpu, "CPU")
        gauge(142, 51, 43, ram, "RAM")
    }
    override func mouseUp(with event: NSEvent) {
        if inside != nil { appItem("Utilities/Activity Monitor").open() }
    }
}
class Shortcut: Hover {
    var item = computer
    var selected = false
    override func draw(_ dirtyRect: R) {
        if inside != nil || selected {
            fill(bounds.insetBy(dx: 2, dy: 2), color(0xc6ecff, selected ? 0.38 : 0.18), 3)
            edge(bounds.insetBy(dx: 2, dy: 2), color(0xe1f8ff, 0.76), 3)
        }
        let size: G = min(49, bounds.height - 32)
        withPaint {
            dropShade(3, -1, 0.42)
            picture(item.art, R(x: floor(bounds.midX - size / 2), y: 26, width: size, height: size))
        }
        if item.id == browser.id {
            picture("shortcut", R(x: bounds.midX - size / 2, y: 26, width: 17, height: 17))
        }
        let text = R(x: 0, y: 4, width: bounds.width, height: 22)
        withPaint {
            dropShade(3, -1, 1)
            label(item.name, text, 14)
        }
        withPaint {
            dropShade(1, -1, 0.95)
            label(item.name, text, 14)
        }
    }
    override func mouseDown(with event: NSEvent) {
        selected = true
        needsDisplay = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.85) { [weak self] in
            self?.selected = false
            self?.needsDisplay = true
        }
        if event.clickCount == 2 { item.open() }
    }
    override func rightMouseDown(with event: NSEvent) {
        let m = NSMenu()
        let button = m.addItem(withTitle: "Open \(item.name)", action: #selector(launch), keyEquivalent: "")
        button.target = self
        NSMenu.popUpContextMenu(m, with: event, for: self)
    }
    @objc func launch() { item.open() }
}
