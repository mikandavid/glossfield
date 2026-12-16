import AppKit

class Desktop: NSObject, NSApplicationDelegate {
    private let soundWatch = SpeakerObserver()
    private let sampler = AppSampler()
    private var showUsage = !pref.bool(forKey: "HideAppUsage")
    private var screenAwake = true
    private var sessionActive = true
    private func sampleApps() {
        guard showUsage, screenAwake, sessionActive, onDesktop, strip?.isVisible == true else { return }
        sampler.poll { [weak self] values in
            guard let self = self, self.showUsage, self.screenAwake, self.sessionActive, self.onDesktop,
                self.strip?.isVisible == true
            else { return }
            self.bar.updateReadings(values)
        }
    }
    @objc private func samplingState(_ note: Notification) {
        switch note.name {
        case NSWorkspace.screensDidSleepNotification: screenAwake = false
        case NSWorkspace.screensDidWakeNotification: screenAwake = true
        case NSWorkspace.sessionDidResignActiveNotification: sessionActive = false
        case NSWorkspace.sessionDidBecomeActiveNotification: sessionActive = true
        default: return
        }
        sampler.reset()
        bar.updateReadings([:])
        if screenAwake && sessionActive { refreshApps() }
    }
    var bar = Taskbar(frame: .zero)
    let start = StartMenu()
    var strip: Panel!
    var menu: Panel!
    var panels = [Panel]()
    var gadgets = [NSView]()
    var links = [Shortcut]()
    var extras = [Item]()
    var dockPins = pinned()
    var startMonitor: Any?
    var popup: PopupWindow?
    var popupMonitor: Any?
    var cadence: Timer?
    var pending: DispatchWorkItem?
    var covered = false
    var isExposed: Bool {
        !covered && gadgets.contains { $0.window?.occlusionState.contains(.visible) == true }
    }
    // Glass windows can cover the entire gadget column without AppKit marking it occluded.
    // Read only screen rectangles, never window titles or pixels.
    func coveredColumn() -> Bool {
        guard let screen = NSScreen.screens.first, !gadgets.isEmpty else { return true }
        guard gadgets.contains(where: { $0.window?.occlusionState.contains(.visible) == true }) else {
            return true
        }
        let column = gadgets.compactMap { $0.window?.frame }.reduce(R.null) { $0.union($1) }
        let target = R(
            x: column.minX + 6, y: screen.frame.maxY - column.maxY + 6, width: column.width - 12,
            height: column.height - 12)
        let info =
            CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]] ?? []
        for v in info {
            guard (v[kCGWindowLayer as String] as? Int) == 0,
                (v[kCGWindowAlpha as String] as? Double ?? 1) > 0.88,
                let dict = v[kCGWindowBounds as String] as? NSDictionary,
                let r = CGRect(dictionaryRepresentation: dict)
            else { continue }
            if r.contains(target) { return true }
        }
        return false
    }
    @objc func visibility(_ note: Notification) {
        guard let w = note.object as? NSWindow, panels.contains(where: { $0 === w }) else { return }
        pending?.cancel()
        let job = DispatchWorkItem { [weak self] in self?.reschedule() }
        pending = job
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12, execute: job)
    }
    func reschedule() {
        cadence?.invalidate()
        covered = coveredColumn()
        guard onDesktop else { return }
        let live = isExposed || revealUntil != .distantPast
        let now = Date().timeIntervalSince1970
        let period: TimeInterval = live ? 1 : 6
        let delay = period - now.truncatingRemainder(dividingBy: period) + 0.02
        let t = Timer(fire: Date().addingTimeInterval(delay), interval: period, repeats: true) {
            [weak self] _ in self?.timer()
        }
        t.tolerance = live ? 0.1 : 0.6
        cadence = t
        RunLoop.main.add(t, forMode: .common)
        if isExposed {
            for g in gadgets where g.window?.occlusionState.contains(.visible) == true {
                (g as? WeatherGlass)?.update()
                g.needsDisplay = true
            }
        }
    }
    var lastMinute = ""
    var full = true
    var revealUntil = Date.distantPast
    var localClick: Any?
    var onDesktop = true
    var tickCount = 0
    var screenFrame = R.zero
    var safeFrame = R.zero
    var useGadgets: Bool { !pref.bool(forKey: "HideGadgets") }
    var useShortcuts: Bool { !pref.bool(forKey: "HideShortcuts") }
    func applicationDidFinishLaunching(_ note: Notification) {
        soundWatch.start { [weak self] muted in self?.bar.updateSpeaker(muted) }
        bar.onAction = { [weak self] in self?.action($0) }
        bar.onOptions = { [weak self] in self?.options($0, $1) }
        start.dismiss = { [weak self] in self?.closeMenu() }
        start.option = { [weak self] in self?.startOption($0) }
        let n = ws.notificationCenter
        for name in [
            NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification,
            NSWorkspace.didActivateApplicationNotification, NSWorkspace.didUnhideApplicationNotification,
            NSWorkspace.didHideApplicationNotification,
        ] {
            n.addObserver(self, selector: #selector(refreshApps), name: name, object: nil)
        }
        for name in [
            NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didWakeNotification,
            NSWorkspace.screensDidWakeNotification,
        ] {
            n.addObserver(self, selector: #selector(layoutSoon), name: name, object: nil)
        }
        for name in [
            NSWorkspace.screensDidSleepNotification, NSWorkspace.screensDidWakeNotification,
            NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.sessionDidBecomeActiveNotification,
        ] {
            n.addObserver(self, selector: #selector(samplingState(_:)), name: name, object: nil)
        }
        NotificationCenter.default.addObserver(
            self, selector: #selector(layoutSoon), name: NSApplication.didChangeScreenParametersNotification,
            object: nil)
        localClick = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) {
            [weak self] e in
            if let self = self, let popup = self.popup, e.window != popup,
                e.window?.level.rawValue ?? 0 <= self.strip.level.rawValue + 2
            {
                let same =
                    e.window == self.strip
                    && self.bar.hit(self.bar.convert(e.locationInWindow, from: nil)) == self.bar.popupItem
                if !same || e.type == .rightMouseDown { self.hidePopup() }
            }
            if let self = self, self.menu?.isVisible == true, e.window != self.menu {
                if e.window != self.strip || self.bar.hit(self.bar.inside) != self.bar.orb {
                    self.closeMenu()
                }
            }
            return e
        }
        layout()
        timer()
        NotificationCenter.default.addObserver(
            self, selector: #selector(visibility), name: NSWindow.didChangeOcclusionStateNotification,
            object: nil)
        reschedule()
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if strip?.isVisible == true {
            toggleStart()
        } else {
            revealUntil = .distantPast
            layout()
        }
        return true
    }
    @objc func layoutSoon() {
        closeMenu()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) { [weak self] in self?.layout() }
    }
    func layout() {
        hidePopup()
        guard let s = NSScreen.screens.first else { return }
        let f = s.frame
        let v = s.visibleFrame
        screenFrame = f
        safeFrame = v
        for panel in panels {
            panel.orderOut(nil)
            panel.contentView = nil
            panel.close()
        }
        panels = []
        links = []
        gadgets = []
        closeMenu()
        bar.dismissName()
        strip?.close()
        menu?.close()
        let h = v.minY - f.minY
        onDesktop = h >= 36 && h < 145 && v.maxY < f.maxY
        let reservedHeight = max(38, min(h, 130))
        let area = R(x: f.minX, y: f.minY, width: f.width, height: reservedHeight)
        strip = Panel(area, level: Int(CGWindowLevelForKey(.dockWindow)) + 1, bar)
        menu = Panel(
            R(x: f.minX + 2, y: f.minY + reservedHeight - 2, width: 448, height: 540),
            level: Int(CGWindowLevelForKey(.dockWindow)) + 2, start)
        strip.isOpaque = true
        strip.backgroundColor = color(0x183a59)
        menu.hasShadow = true
        guard onDesktop else {
            cadence?.invalidate()
            sampler.track([:])
            bar.updateReadings([:])
            return
        }
        let desktop = Int(CGWindowLevelForKey(.desktopIconWindow)) + 3
        func widget(_ view: NSView, _ frame: R, _ tip: String) {
            let p = Panel(frame, level: desktop, view)
            view.toolTip = tip
            p.orderFrontRegardless()
            panels.append(p)
        }
        if useGadgets && v.height >= 585 {
            let x = f.maxX - 178
            let top = v.maxY - min(118, max(6, v.height - 590))
            let time = ClockFace()
            let date = CalendarLeaf()
            let meters = Meters()
            let weather = WeatherGlass()
            widget(time, R(x: x, y: top - 154, width: 154, height: 154), "Clock")
            widget(weather, R(x: x - 20, y: top - 285, width: 194, height: 128), "Weather")
            widget(date, R(x: x, y: top - 445, width: 154, height: 156), "Calendar")
            widget(meters, R(x: x - 9, y: top - 577, width: 172, height: 128), "Activity Monitor")
            meters.bounds = R(x: 0, y: 0, width: 196, height: 146)
            gadgets = [time, date, meters, weather]
            meters.tick()
            weather.update()
        }
        if useShortcuts {
            let list = [bin, computer, documents, browser, settings]
            let step = min(89, floor((v.height - 33) / G(list.count)))
            for (i, item) in list.enumerated() where step > 61 {
                let shortcut = Shortcut()
                shortcut.item = item
                links.append(shortcut)
                widget(
                    shortcut,
                    R(x: f.minX + 6, y: v.maxY - 9 - step * G(i + 1), width: 132, height: min(step, 84)),
                    item.path == "trash" ? "Open the Mac Bin" : item.path)
            }
        }
        dockPins = pinned()
        start.favorites = dockPins
        full = UserDefaults(suiteName: "com.apple.dock")?.bool(forKey: "trash-full") ?? false
        refreshApps()
        syncBar()
        sampleApps()
        reschedule()
    }
    func syncBar() {
        guard onDesktop, let strip = strip else { return }
        if Date() < revealUntil {
            if strip.isVisible {
                bar.dismissName()
                strip.orderOut(nil)
            }
        } else if !strip.isVisible {
            if revealUntil != .distantPast {
                let point = NSEvent.mouseLocation
                if strip.frame.insetBy(dx: 0, dy: -26).contains(point) || NSEvent.pressedMouseButtons != 0 {
                    return
                }
            }
            let wasNative = revealUntil != .distantPast
            revealUntil = .distantPast
            strip.orderFrontRegardless()
            if wasNative { reschedule() }
        }
    }
    func native() {
        hidePopup()
        closeMenu()
        revealUntil = Date().addingTimeInterval(5)
        syncBar()
        reschedule()
    }
    @objc func refreshApps() {
        guard onDesktop else { return }
        let current = ws.runningApplications.filter { $0.activationPolicy == .regular && !$0.isTerminated }
        let ids = Set(current.compactMap { $0.bundleIdentifier })
        if showUsage {
            var roots = [pid_t: String]()
            for app in current where app.processIdentifier > 1 {
                if let id = app.bundleIdentifier { roots[app.processIdentifier] = id }
            }
            sampler.track(roots)
        }
        let pinIDs = Set(dockPins.map { $0.id })
        extras = extras.filter { ids.contains($0.id) && !pinIDs.contains($0.id) }
        for a in current {
            guard let url = a.bundleURL, let id = a.bundleIdentifier, !pinIDs.contains(id),
                !extras.contains(where: { $0.id == id })
            else { continue }
            extras.append(Item(url, id: id))
        }
        var tasks = dockPins + extras
        for i in tasks.indices { tasks[i].running = ids.contains(tasks[i].id) }
        var trash = bin
        trash.art = full ? "full" : "empty"
        let next = tasks + [downloads, trash]
        let previous = bar.active
        bar.active = ws.frontmostApplication?.bundleIdentifier ?? ""
        if bar.items != next && bar.popupItem != nil && bar.popupItem != bar.sound { hidePopup() }
        if bar.items != next || bar.frames[bar.desktop]?.maxX != bar.bounds.width
            || bar.frames[bar.desktop]?.height != bar.bounds.height
        {
            bar.dismissName()
            bar.items = next
            bar.refresh()
        } else if previous != bar.active {
            for (i, app) in next.enumerated()
            where !app.id.isEmpty && (app.id == previous || app.id == bar.active) {
                if let r = bar.frames[i] { bar.setNeedsDisplay(r) }
            }
        }
        if let v = links.first, v.item.art != trash.art {
            v.item = trash
            v.needsDisplay = true
        }
    }
    func timer() {
        guard let s = NSScreen.screens.first else { return }
        if s.frame != screenFrame || s.visibleFrame != safeFrame { layout() }
        guard onDesktop else { return }
        syncBar()
        sampleApps()
        tickCount += 1
        if (covered || tickCount % 5 == 0) && coveredColumn() != covered { reschedule() }
        for g in gadgets where !covered && g.window?.occlusionState.contains(.visible) == true {
            if let m = g as? Meters {
                if tickCount % 5 == 0 { m.tick() }
            } else if g is ClockFace {
                g.needsDisplay = true
            }
        }
        if tickCount % 10 == 0 || (!isExposed && tickCount % 2 == 0) {
            let dock = UserDefaults(suiteName: "com.apple.dock")
            let filled = dock?.bool(forKey: "trash-full") ?? false
            let pins = pinned()
            if filled != full || pins.map({ $0.path }) != dockPins.map({ $0.path }) {
                full = filled
                dockPins = pins
                start.favorites = pins
                refreshApps()
            }
        }
        let minute = String(Int(Date().timeIntervalSince1970) / 60)
        if lastMinute != minute {
            lastMinute = minute
            bar.battery = power()
            bar.names[bar.energy] = bar.battery.0
            bar.names[bar.date] = dateString("EEEE, d MMMM yyyy")
            bar.setNeedsDisplay(R(x: bar.bounds.width - 209, y: 0, width: 209, height: bar.bounds.height))
            for v in gadgets {
                if isExposed && v is CalendarLeaf { v.needsDisplay = true }
                if isExposed, let weather = v as? WeatherGlass,
                    weather.window?.occlusionState.contains(.visible) == true
                {
                    weather.update()
                    weather.needsDisplay = true
                }
            }
        }
    }
    func closeMenu() {
        if let monitor = startMonitor {
            NSEvent.removeMonitor(monitor)
            startMonitor = nil
        }
        menu?.orderOut(nil)
        bar.orbOpen = false
        bar.needsDisplay = true
    }
    func toggleStart() {
        hidePopup()
        if menu.isVisible {
            closeMenu()
            return
        }
        bar.dismissName()
        bar.orbOpen = true
        bar.needsDisplay = true
        menu.orderFrontRegardless()
        startMonitor = NSEvent.addGlobalMonitorForEvents(matching: [
            .leftMouseDown, .rightMouseDown, .otherMouseDown,
        ]) { [weak self] _ in self?.closeMenu() }
    }
    func action(_ n: Int) {
        if n == bar.orb {
            toggleStart()
            return
        }
        if n == bar.sound || (bar.items.indices.contains(n) && bar.items[n].path == downloads.path) {
            showPopup(n)
            return
        }
        hidePopup()
        closeMenu()
        switch n {
        case bar.chevron: native()
        case bar.date: appItem("Calendar").open()
        case bar.energy:
            ws.open(URL(string: "x-apple.systempreferences:com.apple.Battery-Settings.extension")!)
        case bar.desktop:
            let config = NSWorkspace.OpenConfiguration()
            config.arguments = ["1"]
            ws.openApplication(
                at: URL(fileURLWithPath: "/System/Applications/Mission Control.app"), configuration: config)
        default: break
        }
    }
    func startOption(_ i: Int) {
        switch i {
        case 0:
            let m = personalize()
            m.popUp(positioning: nil, at: P(x: 275, y: bar.bounds.maxY + 260), in: bar)
        case 1: native()
        default: confirmRestore()
        }
    }
    func entry(_ m: NSMenu, _ title: String, _ tag: Int, _ checked: Bool = false, _ art: String? = nil)
        -> NSMenuItem
    {
        let v = m.addItem(withTitle: title, action: #selector(choice(_:)), keyEquivalent: "")
        v.target = self
        v.tag = tag
        v.state = checked ? .on : .off
        if let art = art, let img = icon(art).copy() as? NSImage {
            img.size = NSSize(width: 20, height: 20)
            v.image = img
        }
        return v
    }
    func personalize() -> NSMenu {
        let menu = NSMenu()
        let current = NSScreen.screens.first.flatMap { ws.desktopImageURL(for: $0) }
        for (i, url) in wallpapers.enumerated() {
            let key = url.deletingPathExtension().lastPathComponent
            let title =
                [
                    "Bliss": "Windows XP • Bliss", "Harmony": "Windows 7 • Harmony",
                    "Nostalgia": "Bliss • Nostalgia",
                ][key] ?? key
            _ = entry(menu, title, 100 + i, current?.path == url.path)
        }

        menu.addItem(.separator())
        _ = entry(menu, "Desktop gadgets", 20, useGadgets)
        _ = entry(menu, "Desktop shortcuts", 21, useShortcuts)
        let indicators = entry(menu, "App resource indicators", 22, showUsage)
        indicators.toolTip =
            "Orange and red mark sustained CPU use. 100% is one core. Violet shows high RAM use. Hover for details."
        menu.addItem(.separator())
        _ = entry(menu, "Show Mac Dock", 31)
        _ = entry(menu, "Restore Mac Desktop…", 32)
        return menu
    }
    var selected: Item?
    func options(_ e: NSEvent, _ item: Item?) {
        hidePopup()
        closeMenu()
        bar.dismissName()
        selected = item
        let m = personalize()
        if bar.hit(bar.convert(e.locationInWindow, from: nil)) == bar.sound {
            let soundMenu = NSMenu()
            _ = entry(soundMenu, "Open Volume Mixer", 40)
            _ = entry(soundMenu, "Sound Settings…", 41)
            NSMenu.popUpContextMenu(soundMenu, with: e, for: bar)
            return
        }
        if let item = item {
            let v = NSMenuItem(title: "Open " + item.name, action: #selector(choice(_:)), keyEquivalent: "")
            v.target = self
            v.tag = 1
            m.insertItem(v, at: 0)
            var k = 1
            if item.running && item.id != finder.id {
                for (n, title) in ["Hide", "Quit"].enumerated() {
                    let action = NSMenuItem(
                        title: title + " " + item.name, action: #selector(choice(_:)), keyEquivalent: "")
                    action.target = self
                    action.tag = 2 + n
                    m.insertItem(action, at: k)
                    k += 1
                }
            }
            m.insertItem(.separator(), at: k)
        }
        NSMenu.popUpContextMenu(m, with: e, for: bar)
    }
    @objc func choice(_ sender: NSMenuItem) {
        switch sender.tag {
        case 1: selected?.open()
        case 2, 3:
            if let item = selected,
                let a = NSRunningApplication.runningApplications(withBundleIdentifier: item.id).first
            {
                if sender.tag == 2 { a.hide() } else { a.terminate() }
            }
        case 100...:
            if wallpapers.indices.contains(sender.tag - 100), !wallpaper(wallpapers[sender.tag - 100]) {
                NSSound.beep()
            }
        case 20:
            pref.set(useGadgets, forKey: "HideGadgets")
            layoutSoon()
        case 21:
            pref.set(useShortcuts, forKey: "HideShortcuts")
            layoutSoon()
        case 22:
            showUsage.toggle()
            pref.set(!showUsage, forKey: "HideAppUsage")
            if showUsage {
                refreshApps()
                sampleApps()
            } else {
                sampler.track([:])
                bar.updateReadings([:])
            }
        case 40: showPopup(bar.sound)
        case 41: ws.open(URL(string: "x-apple.systempreferences:com.apple.Sound-Settings.extension")!)
        case 31: native()
        case 32: confirmRestore()
        default: break
        }
    }
    @objc func confirmRestore() {
        closeMenu()
        let alert = NSAlert()
        alert.messageText = "Restore your Mac desktop?"
        alert.informativeText =
            "Remove Glossfield from login, restore unchanged Dock preferences and switch back from a Glossfield wallpaper. Keep your local artwork and app."
        alert.addButton(withTitle: "Restore Mac Desktop")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            guard let script = Bundle.main.url(forResource: "session", withExtension: "py") else { return }
            let job = Process()
            job.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
            job.arguments = [script.path, "restore"]
            do {
                try job.run()
                job.waitUntilExit()
                guard job.terminationStatus == 0 else { throw CocoaError(.fileWriteUnknown) }
                if !restorePicture() {
                    let message = NSAlert()
                    message.messageText =
                        "Revisit the original desktop and run glossfield uninstall to retry restoring the wallpaper."
                    message.runModal()
                }
                NSApp.terminate(nil)
            } catch { NSAlert(error: error).runModal() }
        }
    }
}
