import AppKit
import AudioToolbox
import CoreAudio

enum HAL {
    static let sys = AudioObjectID(kAudioObjectSystemObject)
    static func value<T>(
        _ obj: AudioObjectID, _ prop: UInt32, _ def: T, _ scope: UInt32 = kAudioObjectPropertyScopeGlobal,
        _ channel: UInt32 = 0
    ) -> T {
        var a = AudioObjectPropertyAddress(mSelector: prop, mScope: scope, mElement: channel)
        var res = def
        var size = UInt32(MemoryLayout<T>.size)
        let err = withUnsafeMutablePointer(to: &res) {
            AudioObjectGetPropertyData(obj, &a, 0, nil, &size, $0)
        }
        return err == 0 ? res : def
    }
    static func string(_ obj: UInt32, _ prop: UInt32) -> String {
        guard let x = value(obj, prop, Optional<Unmanaged<CFString>>.none) else { return "" }
        return x.takeRetainedValue() as String
    }
    static func list(_ selector: UInt32) -> [UInt32] {
        var a = AudioObjectPropertyAddress(
            mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: 0)
        var bytes: UInt32 = 0
        if AudioObjectGetPropertyDataSize(sys, &a, 0, nil, &bytes) != 0 || bytes == 0 { return [] }
        var ids = [UInt32](repeating: 0, count: Int(bytes / 4))
        return AudioObjectGetPropertyData(sys, &a, 0, nil, &bytes, &ids) == 0 ? ids : []
    }
    static func device(_ out: Bool) -> UInt32 {
        value(
            sys, out ? kAudioHardwarePropertyDefaultOutputDevice : kAudioHardwarePropertyDefaultInputDevice,
            UInt32(0))
    }
    static func canSet(
        _ id: UInt32, _ k: UInt32, _ scope: UInt32 = kAudioObjectPropertyScopeGlobal, _ ch: UInt32 = 0
    ) -> Bool {
        var a = AudioObjectPropertyAddress(mSelector: k, mScope: scope, mElement: ch)
        var ok: DarwinBoolean = false
        return AudioObjectHasProperty(id, &a) && AudioObjectIsPropertySettable(id, &a, &ok) == 0
            && ok.boolValue
    }
    @discardableResult
    static func set<T>(
        _ id: UInt32, _ key: UInt32, _ val: T, _ scope: UInt32 = kAudioObjectPropertyScopeGlobal,
        _ ch: UInt32 = 0
    ) -> Bool {
        var v = val
        var a = AudioObjectPropertyAddress(mSelector: key, mScope: scope, mElement: ch)
        return withUnsafePointer(to: &v) {
            AudioObjectSetPropertyData(id, &a, 0, nil, UInt32(MemoryLayout<T>.size), $0) == 0
        }
    }
    static func available(_ out: Bool) -> [(UInt32, String)] {
        let scope = out ? kAudioObjectPropertyScopeOutput : kAudioObjectPropertyScopeInput
        return list(kAudioHardwarePropertyDevices).compactMap { id in
            var a = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyStreams, mScope: scope, mElement: 0)
            var bytes: UInt32 = 0
            guard AudioObjectGetPropertyDataSize(id, &a, 0, nil, &bytes) == 0, bytes > 0,
                value(id, kAudioDevicePropertyDeviceIsAlive, UInt32(0)) != 0,
                value(id, kAudioDevicePropertyIsHidden, UInt32(0)) == 0
            else { return nil }
            return (id, string(id, kAudioObjectPropertyName))
        }
    }
    struct Level {
        var id: UInt32
        var scope: UInt32
        var name: String
        var amount: Double
        var mute: Bool
        var canMute: Bool
        var volumeKey: UInt32
        var canAdjust: Bool { volumeKey != 0 }
        init(_ out: Bool) {
            id = HAL.device(out)
            scope = out ? kAudioObjectPropertyScopeOutput : kAudioObjectPropertyScopeInput
            name = HAL.string(id, kAudioObjectPropertyName)
            if name.isEmpty { name = out ? "No output device" : "No input device" }
            let main = kAudioDevicePropertyVolumeScalar
            let virtual = kAudioHardwareServiceDeviceProperty_VirtualMainVolume
            volumeKey = HAL.canSet(id, main, scope) ? main : (HAL.canSet(id, virtual, scope) ? virtual : 0)
            let raw = HAL.value(id, volumeKey == 0 ? main : volumeKey, Float(1), scope)
            amount = raw.isFinite ? min(1, max(0, Double(raw))) : 0
            mute = HAL.value(id, kAudioDevicePropertyMute, UInt32(0), scope) == 1
            canMute = HAL.canSet(id, kAudioDevicePropertyMute, scope)
        }
        func apply(_ amount: Double?, _ muted: Bool?) -> Bool {
            guard id == HAL.device(scope == kAudioObjectPropertyScopeOutput) else { return false }
            if let v = amount, canAdjust, !HAL.set(id, volumeKey, Float(v), scope) { return false }
            if let m = muted, canMute, !HAL.set(id, kAudioDevicePropertyMute, UInt32(m ? 1 : 0), scope) {
                return false
            }
            return true
        }
    }
    static let queue = DispatchQueue(label: "io.github.glossfield.desktop.Sound", qos: .userInitiated)
}

// The user's existing mixer owns the audio routing. No audio stream in Glossfield.
enum AppLevels {
    static let domain = "com.vorssaint.utils"
    static let key = "appVolumes" as CFString
    static func setting(_ k: String) -> Any? { CFPreferencesCopyAppValue(k as CFString, domain as CFString) }
    static func levels() -> [String: NSNumber] { setting("appVolumes") as? [String: NSNumber] ?? [:] }
    static func enabled() -> Bool {
        pref.bool(forKey: "VorssaintIntegration")
            && !NSRunningApplication.runningApplications(withBundleIdentifier: domain).isEmpty
            && setting("featureAvailable.mixer") as? Bool == true
            && setting("appVolumesArePositions") as? Bool == true
    }
    static func save(_ id: String, _ val: Double) -> Bool {
        guard enabled(), !id.isEmpty else { return false }
        CFPreferencesAppSynchronize(domain as CFString)
        let raw = setting("appVolumes")
        guard raw == nil || raw is [String: NSNumber] else { return false }
        var dict = levels()
        if abs(val - 1) < 0.001 {
            dict.removeValue(forKey: id)
        } else {
            dict[id] = NSNumber(value: min(2, max(0, val)))
        }
        CFPreferencesSetAppValue(key, dict as CFDictionary, domain as CFString)
        guard CFPreferencesAppSynchronize(domain as CFString) else { return false }
        guard let executable = Bundle.main.url(forAuxiliaryExecutable: "ConfirmLevel") else { return true }
        let p = Process()
        p.executableURL = executable
        p.arguments = [id, String(val)]
        do { try p.run() } catch { return false }
        p.waitUntilExit()
        return p.terminationStatus == 0
    }
    static func apps() -> [Item] {
        guard enabled() else { return [] }
        var all = [String: Item]()
        var playing = Set<String>()
        let hidden = setting("mixerHiddenApps") as? [String: Any] ?? [:]
        let allow = setting("mixerCallAppVolumeEnabled") as? [String] ?? []
        let protected = [
            "com.apple.logic", "com.apple.garageband", "com.apple.mainstage", "com.ableton.", "com.avid.",
            "com.cockos.", "com.steinberg.", "com.presonus.", "com.bitwig.", "com.image-line.", "com.motu.",
            "us.zoom.", "com.fender.studioapp",
        ]
        let running = ws.runningApplications.filter { $0.activationPolicy == .regular && !$0.isTerminated }
        for o in HAL.list(kAudioHardwarePropertyProcessObjectList) {
            let pid = HAL.value(o, kAudioProcessPropertyPID, pid_t(0))
            guard pid > 0 else { continue }
            let proc = NSRunningApplication(processIdentifier: pid)
            guard
                let app = running.first(where: { $0.processIdentifier == pid })
                    ?? running.first(where: { a in
                        guard let dir = a.bundleURL?.path else { return false }
                        return proc?.bundleURL?.path.hasPrefix(dir + "/") == true
                    }), let id = app.bundleIdentifier, let url = app.bundleURL, hidden[id] == nil
            else { continue }
            let key = id.lowercased()
            if protected.contains(where: { key.hasPrefix($0) }) { continue }
            if (key.hasPrefix("com.microsoft.teams") || key.hasPrefix("com.hnc.discord"))
                && !allow.contains(key)
            {
                continue
            }
            all[id] = Item(url, id: id)
            if HAL.value(o, kAudioProcessPropertyIsRunningOutput, UInt32(0)) != 0 { playing.insert(id) }
        }
        if setting("mixerShowFinder") as? Bool != false { all[finder.id] = finder }
        return all.values.sorted { a, b in
            if playing.contains(a.id) != playing.contains(b.id) { return playing.contains(a.id) }
            if a.id == finder.id || b.id == finder.id { return b.id == finder.id && a.id != b.id }
            return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
        }
    }
}

final class MixerView: PopupContent {
    private var levels = [HAL.Level]()
    var onMute: ((Bool) -> Void)?
    private var apps = [Item]()
    private var volumes = [String: Double]()
    private var saved = [String: Double]()
    private var timer: Timer?
    private var live = false, reading = false
    private var adjusting: Int?
    private var offset = 0
    private var dirtyMessage = ""
    private var outputs = [(UInt32, String)](), inputs = [(UInt32, String)]()
    private var tabWidth: G { floor((bounds.width - 36) / 5) }
    private var visible: Int { min(3, apps.count - offset) }
    private var insetX: G { floor((bounds.width - tabWidth * G(2 + visible) - 16) / 2) }
    init(width: G) { super.init(frame: R(x: 0, y: 0, width: width, height: 303)) }
    required init?(coder: NSCoder) { fatalError() }
    override func begin() {
        live = true
        read()
        let t = Timer.scheduledTimer(withTimeInterval: 1.15, repeats: true) { [weak self] _ in self?.read() }
        t.tolerance = 0.15
        timer = t
    }
    override func finish() {
        live = false
        timer?.invalidate()
        timer = nil
    }
    private func read() {
        guard live, !reading, adjusting == nil else { return }
        reading = true
        HAL.queue.async { [weak self] in
            let l = [HAL.Level(true), HAL.Level(false)]
            let out = HAL.available(true)
            let mic = HAL.available(false)
            let current = AppLevels.apps()
            let amounts =
                current.isEmpty ? [:] : AppLevels.levels().mapValues { min(2, max(0, $0.doubleValue)) }
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                self.reading = false
                guard self.live, self.adjusting == nil else { return }
                self.levels = l
                self.onMute?(l[0].mute || l[0].amount == 0)
                self.outputs = out
                self.inputs = mic
                self.volumes = amounts
                let newIDs = Set(current.map { $0.id })
                self.apps =
                    self.apps.filter { newIDs.contains($0.id) } + current.filter { !self.apps.contains($0) }
                self.offset = min(self.offset, max(0, self.apps.count - 3))
                self.needsDisplay = true
            }
        }
    }
    private func at(_ i: Int) -> Item { apps[offset + i - 2] }
    private func center(_ i: Int) -> G { insetX + (G(i) + 0.5) * tabWidth + (i >= 2 ? 16 : 0) }
    private func track(_ i: Int) -> R { R(x: floor(center(i) - 16), y: 64, width: 32, height: 126) }
    private func amount(_ i: Int) -> Double {
        if i < 2 { return levels[i].mute ? 0 : levels[i].amount }
        return volumes[at(i).id] ?? 1
    }
    private func enabled(_ i: Int) -> Bool { i >= 2 || levels[i].canAdjust }
    private func deviceRect(_ i: Int) -> R {
        let w = floor((bounds.width - 54) * 0.5)
        return R(x: 12 + G(i) * (w + 7), y: bounds.height - 46, width: w, height: 32)
    }
    private var more: R { R(x: bounds.width - 35, y: bounds.height - 46, width: 26, height: 32) }
    private func speaker(_ p: P, _ mic: Bool, _ muted: Bool) {
        let c = muted ? color(0xfb6954) : C.white
        if mic {
            grad(
                R(x: p.x - 5, y: p.y - 3, width: 10, height: 18), [color(0x899aa4), c, color(0xb9c7d4)], 5, 0)
            let arc = NSBezierPath()
            arc.move(to: P(x: p.x - 9, y: p.y + 4))
            arc.line(to: P(x: p.x - 9, y: p.y + 1))
            arc.appendArc(withCenter: P(x: p.x, y: p.y + 1), radius: 9, startAngle: 180, endAngle: 360)
            arc.line(to: P(x: p.x + 9, y: p.y + 4))
            arc.lineWidth = 2
            c.setStroke()
            arc.stroke()
            line(P(x: p.x, y: p.y - 8), P(x: p.x, y: p.y - 13), c, 2)
            line(P(x: p.x - 5, y: p.y - 13), P(x: p.x + 5, y: p.y - 13), c, 2)
        } else {
            let path = NSBezierPath()
            for (i, d) in [(-14.0, -5.0), (-8, -5), (-1, -12), (-1, 12), (-8, 5), (-14, 5)].enumerated() {
                let v = P(x: p.x + d.0, y: p.y + d.1)
                if i > 0 { path.line(to: v) } else { path.move(to: v) }
            }
            path.close()
            NSGradient(colors: [color(0x7d8fa1), c, color(0xc9d9e3)])?.draw(in: path, angle: 90)
            if !muted {
                for r in [5.0, 9.5, 14] {
                    let arc = NSBezierPath()
                    arc.appendArc(withCenter: p, radius: r, startAngle: -43, endAngle: 43)
                    C.white.setStroke()
                    arc.lineWidth = 1.8
                    arc.stroke()
                }
            }
        }
        if muted { line(P(x: p.x - 13, y: p.y + 13), P(x: p.x + 13, y: p.y - 13), color(0xff6558), 3) }
    }
    override func draw(_ dirtyRect: R) {
        let outer = bounds.insetBy(dx: 1, dy: 1)
        grad(outer, [color(0x355f7c), color(0x759cba), color(0xe6f7ff)], 10)
        edge(outer, color(0x112f41), 10)
        edge(outer.insetBy(dx: 1, dy: 1), color(0xebf8ff), 9)
        let card = outer.insetBy(dx: 5, dy: 5)
        grad(card, [color(0x0e2132), color(0x183248), color(0x2a4660)], 6)
        edge(card, color(0x001526), 6)
        guard levels.count == 2 else {
            label("Opening Volume Mixer…", bounds, 15)
            return
        }
        let pt = inside ?? P(x: -100, y: -100)
        for i in 0...1 {
            let d = deviceRect(i)
            grad(
                d, d.contains(pt) ? [color(0xc0eaff), .white] : [color(0xc7d8e6), color(0xeaf0f6), .white], 5)
            edge(d, color(0x051728), 5)
            let a = i == 0 ? "Out" : "In"
            label(a, R(x: d.minX + 4, y: d.minY, width: 28, height: d.height), 11, color(0x34617b), true)
            label(
                levels[i].name, R(x: d.minX + 37, y: d.minY, width: d.width - 59, height: d.height), 13,
                color(0x112943), true, .left)
            label("▾", R(x: d.maxX - 20, y: d.minY, width: 17, height: d.height), 15, color(0x17304b))
        }
        picture("settings", more.insetBy(dx: 1, dy: 4), more.contains(pt) ? 1 : 0.86)
        if visible > 0 {
            let x = (center(1) + center(2)) / 2
            line(P(x: x, y: 35), P(x: x, y: 244), color(0x93bed9, 0.42), 1)
        }
        for i in 0..<(2 + visible) {
            let r = track(i)
            let x = center(i)
            let over = R(x: x - tabWidth / 2, y: 33, width: tabWidth, height: 216).contains(pt)
            if over {
                fill(
                    R(x: x - tabWidth / 2 + 2, y: 36, width: tabWidth - 4, height: 213),
                    color(0xe2f8ff, 0.09), 7)
            }
            let val = amount(i)
            if i < 2 {
                speaker(P(x: x, y: 223), i == 1, val == 0)
            } else {
                withPaint {
                    dropShade(2, -1)
                    picture(at(i).art, R(x: x - 18, y: 205, width: 36, height: 36), val == 0 ? 0.48 : 1)
                }
            }
            label(
                i == 0
                    ? "Output"
                    : i == 1 ? "Mic" : (at(i).name == "QuickTime Player" ? "QuickTime" : at(i).name),
                R(x: x - tabWidth / 2 + 3, y: 39, width: tabWidth - 6, height: 20), 12, .white, true)
            let value = enabled(i) ? "\(Int(round(100*val)))%" : "Fixed"
            label(
                value, R(x: x - 33, y: 9, width: 66, height: 26), 14,
                val == 0 ? color(0xff8979) : color(0xceefff), true)
            grad(r, [color(0x081522), color(0x344c65)], 14, 0)
            edge(r, color(0x020e19), 14)
            let inner = r.insetBy(dx: 2, dy: 2)
            withPaint {
                shape(inner, 13).addClip()
                let level = inner.height * G(val) / (i >= 2 ? 2 : 1)
                let fillRect = R(x: inner.minX, y: inner.minY, width: inner.width, height: level)
                if enabled(i) && level > 0 {
                    grad(
                        fillRect,
                        i == 1
                            ? [color(0x24834e), color(0x87ed78), color(0xd0ffc4)]
                            : [color(0x1265b8), color(0x3fc3fd), color(0xdaf9ff)])
                    fill(R(x: inner.minX, y: fillRect.maxY - 2, width: inner.width, height: 2), .white)
                }
                grad(
                    inner,
                    [
                        color(0xffffff, 0.02), color(0xffffff, 0.24), color(0xffffff, 0.03),
                        color(0x001323, 0.14),
                    ], 0, 0)
            }
            edge(inner, color(0xeaf9ff, 0.34), 13)
            if i >= 2 { line(P(x: r.maxX + 3, y: r.midY), P(x: r.maxX + 8, y: r.midY), color(0xbfe7ff), 1.6) }
        }
        if apps.count > 3 {
            label("‹", R(x: 7, y: 107, width: 16, height: 43), 20, offset > 0 ? .white : color(0x688393))
            label(
                "›", R(x: bounds.width - 23, y: 107, width: 16, height: 43), 20,
                offset + 3 < apps.count ? .white : color(0x688393))
        }
        if !dirtyMessage.isEmpty {
            fill(R(x: 13, y: 8, width: bounds.width - 26, height: 28), color(0x8c362e), 5)
            label(dirtyMessage, R(x: 13, y: 8, width: bounds.width - 26, height: 28), 12)
        }
    }
    private var menuOut = true
    private func deviceMenu(_ out: Bool) {
        menuOut = out
        let menu = NSMenu()
        for (id, name) in (out ? outputs : inputs) {
            let it = menu.addItem(withTitle: name, action: #selector(selectDevice(_:)), keyEquivalent: "")
            it.tag = Int(id)
            it.target = self
            it.state = (levels[out ? 0 : 1].id == id ? .on : .off)
        }
        let box = deviceRect(out ? 0 : 1)
        menu.popUp(positioning: nil, at: P(x: box.minX, y: box.minY), in: self)
    }
    @objc private func selectDevice(_ item: NSMenuItem) {
        let key =
            menuOut ? kAudioHardwarePropertyDefaultOutputDevice : kAudioHardwarePropertyDefaultInputDevice
        let id = UInt32(item.tag)
        HAL.queue.async { [weak self] in
            let ok = HAL.set(HAL.sys, key, id)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { [weak self] in
                self?.result(ok)
                self?.read()
            }
        }
    }
    private func result(_ ok: Bool) {
        if !ok {
            dirtyMessage = "Couldn’t change that control. Check Sound Settings."
            needsDisplay = true
        }
    }
    private func change(_ i: Int, _ v: Double, _ commit: Bool, _ muteOnly: Bool = false) {
        if i < 2 {
            let level = levels[i]
            let muted = v <= 0.001
            if muteOnly && level.canMute && (muted || level.amount > 0) {
                levels[i].mute = muted
            } else if level.canAdjust {
                if !muted || !level.canMute { levels[i].amount = v }
                levels[i].mute = muted && level.canMute
            } else {
                return
            }
            if i == 0 { onMute?(muted) }
            let delta = levels[i].amount
            let changeVolume = level.amount != delta
            let changeMute = level.canMute && level.mute != muted
            if changeVolume || changeMute {
                HAL.queue.async { [weak self] in
                    let ok = level.apply(changeVolume ? delta : nil, changeMute ? muted : nil)
                    if !ok { DispatchQueue.main.async { self?.result(false) } }
                }
            }
        } else {
            let id = at(i).id
            volumes[id] = v
            if commit {
                HAL.queue.async { [weak self] in
                    let ok = AppLevels.save(id, v)
                    if !ok { DispatchQueue.main.async { self?.result(false) } }
                }
            }
        }
        needsDisplay = true
    }
    private func scrub(_ p: P, _ commit: Bool) {
        guard let i = adjusting, enabled(i) else { return }
        let r = track(i).insetBy(dx: 2, dy: 2)
        let v = max(0, min(1, (p.y - r.minY) / r.height)) * (i >= 2 ? 2 : 1)
        change(i, i >= 2 && abs(v - 1) < 0.045 ? 1 : Double(v), commit)
    }
    override func mouseDown(with event: NSEvent) {
        guard levels.count == 2 else { return }
        let p = convert(event.locationInWindow, from: nil)
        dirtyMessage = ""
        for i in 0...1 where deviceRect(i).contains(p) {
            deviceMenu(i == 0)
            return
        }
        if more.contains(p) {
            dismiss?()
            ws.open(URL(string: "x-apple.systempreferences:com.apple.Sound-Settings.extension")!)
            return
        }
        if apps.count > 3 && (p.x < 24 || p.x > bounds.width - 24) {
            offset = max(0, min(apps.count - 3, offset + (p.x < 24 ? -1 : 1)))
            needsDisplay = true
            return
        }
        for i in 0..<(2 + visible) where abs(p.x - center(i)) < tabWidth / 2 {
            if track(i).insetBy(dx: -10, dy: -4).contains(p) {
                if event.clickCount > 1 && i >= 2 {
                    change(i, 1, true)
                    return
                }
                adjusting = i
                scrub(p, false)
            } else if p.y > 198 && p.y < 248 {
                let key = i < 2 ? levels[i].name : at(i).id
                let was = amount(i)
                if was > 0 { saved[key] = was }
                let back = saved[key] ?? (i < 2 ? max(0.06, levels[i].amount) : 1)
                change(i, was > 0 ? 0 : back, true, true)
            }
            return
        }
    }
    override func mouseDragged(with event: NSEvent) {
        scrub(convert(event.locationInWindow, from: nil), false)
    }
    override func mouseUp(with event: NSEvent) {
        scrub(convert(event.locationInWindow, from: nil), true)
        adjusting = nil
    }
}

// Keep the tray in sync without polling audio devices between clicks.
final class SpeakerObserver {
    private var output: UInt32 = 0
    private var deliver: ((Bool) -> Void)?
    private lazy var listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.refresh() }
    private func listen(_ object: UInt32, _ key: UInt32, _ scope: UInt32, _ add: Bool) {
        guard object != 0 else { return }
        var a = AudioObjectPropertyAddress(mSelector: key, mScope: scope, mElement: 0)
        if add {
            _ = AudioObjectAddPropertyListenerBlock(object, &a, HAL.queue, listener)
        } else {
            _ = AudioObjectRemovePropertyListenerBlock(object, &a, HAL.queue, listener)
        }
    }
    func start(_ update: @escaping (Bool) -> Void) {
        HAL.queue.async { [weak self] in
            guard let self = self else { return }
            self.deliver = update
            self.listen(
                HAL.sys, kAudioHardwarePropertyDefaultOutputDevice, kAudioObjectPropertyScopeGlobal, true)
            self.refresh()
        }
    }
    private func refresh() {
        let level = HAL.Level(true)
        if output != level.id {
            for key in [kAudioDevicePropertyMute, kAudioDevicePropertyVolumeScalar] {
                listen(output, key, kAudioObjectPropertyScopeOutput, false)
                listen(level.id, key, kAudioObjectPropertyScopeOutput, true)
            }
            output = level.id
        }
        let muted = level.mute || level.amount == 0
        DispatchQueue.main.async { [deliver] in deliver?(muted) }
    }
}
