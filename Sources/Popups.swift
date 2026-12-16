import AppKit
import Quartz
import QuickLookThumbnailing
import UniformTypeIdentifiers

final class PopupWindow: Panel {
    override var canBecomeKey: Bool { true }
    var cancel: (() -> Void)?
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { cancel?() } else { super.keyDown(with: event) }
    }
    override func cancelOperation(_ sender: Any?) { cancel?() }
}
class PopupContent: Hover {
    var dismiss: (() -> Void)?
    func begin() {}
    func finish() {}
    override var acceptsFirstResponder: Bool { true }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { dismiss?() } else { super.keyDown(with: event) }
    }
}
extension Desktop {
    func hidePopup() {
        if let m = popupMonitor {
            NSEvent.removeMonitor(m)
            popupMonitor = nil
        }
        guard let p = popup else { return }
        popup = nil
        (p.contentView as? PopupContent)?.finish()
        p.orderOut(nil)
        bar.popupItem = nil
        bar.dismissName()
        bar.needsDisplay = true
    }
    func showPopup(_ n: Int) {
        if popup != nil && bar.popupItem == n {
            hidePopup()
            return
        }
        closeMenu()
        hidePopup()
        guard let box = bar.frames[n] else { return }
        let view: PopupContent
        let isFan = n != bar.sound
        if isFan {
            view = DownloadsFan(height: safeFrame.height - 24)
        } else {
            let mixer = MixerView(width: min(screenFrame.width - 22, 510))
            mixer.onMute = { [weak self] quiet in self?.bar.updateSpeaker(quiet) }
            view = mixer
        }
        let width = view.frame.width
        let x = strip.frame.minX + box.midX - (isFan ? DownloadsFan.origin : width * 0.78)
        let r = R(
            x: min(max(screenFrame.minX + 8, x), screenFrame.maxX - width - 8),
            y: strip.frame.maxY + (isFan ? 2 : 6), width: width, height: view.frame.height)
        let p = PopupWindow(r, level: strip.level.rawValue + 3, view)
        view.dismiss = { [weak self] in self?.hidePopup() }
        p.cancel = view.dismiss
        p.hasShadow = !isFan
        // WindowServer hit-tests nonopaque panels by pixel alpha. Even the
        // gaps between a tag and its icon must belong to this window.
        if isFan { p.backgroundColor = C(white: 0, alpha: 0.01) }
        popup = p
        bar.popupItem = n
        bar.dismissName()
        bar.needsDisplay = true
        p.makeKeyAndOrderFront(nil)
        p.makeFirstResponder(view)
        popupMonitor = NSEvent.addGlobalMonitorForEvents(matching: [
            .leftMouseDown, .rightMouseDown, .otherMouseDown,
        ]) { [weak self] _ in self?.hidePopup() }
        view.begin()
    }
}

private struct Download {
    let url: URL
    let when: Date
    let folder: Bool
}
// An accessory panel can be key without its app being active. Keep keyboard
// focus on the fan and host native Quick Look above it, not behind the Dock.
private final class FanPreview: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
final class DownloadsFan: PopupContent, NSDraggingSource {
    static let origin: G = 352
    private var files = [Download]()
    private var previews = [Int: NSImage]()
    private var requests = [QLThumbnailGenerator.Request]()
    private var rows = [Int: R]()
    private var focus: Int?
    private var down: P?
    private var preview: FanPreview?
    private var live = false
    private var info = "Loading Downloads…"
    private let count: Int
    private let step: G = 66
    private var offset = 0
    private var wheel: G = 0
    private var version = 0
    private var animation: Timer?
    private var progress: G = 1
    init(height: G) {
        count = max(3, min(11, Int((height - 78) / 66)))
        super.init(frame: R(x: 0, y: 0, width: 504, height: 66 * G(count + 1) + 9))
        pressureConfiguration = NSPressureConfiguration(pressureBehavior: .primaryDeepClick)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func begin() {
        live = true
        let folder = URL(fileURLWithPath: downloads.path)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let keys: Set<URLResourceKey> = [
                .addedToDirectoryDateKey, .creationDateKey, .isDirectoryKey, .isPackageKey,
            ]
            var entries = [Download]()
            var message = "Downloads is empty"
            do {
                let paths = try FileManager.default.contentsOfDirectory(
                    at: folder, includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles])
                for path in paths {
                    guard
                        !["crdownload", "download", "part", "partial", "opdownload"].contains(
                            path.pathExtension.lowercased())
                    else { continue }
                    let v = try? path.resourceValues(forKeys: keys)
                    entries.append(
                        Download(
                            url: path, when: v?.addedToDirectoryDate ?? v?.creationDate ?? .distantPast,
                            folder: v?.isDirectory == true && v?.isPackage != true))
                }
                entries.sort { a, b in
                    a.when != b.when
                        ? a.when > b.when
                        : a.url.lastPathComponent.localizedStandardCompare(b.url.lastPathComponent)
                            == .orderedAscending
                }
            } catch { message = "Downloads access is unavailable" }
            DispatchQueue.main.async { [weak self, entries, message] in
                guard let self = self, self.live else { return }
                self.files = entries
                self.info = message
                self.loadVisible()
                if !entries.isEmpty && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                    self.progress = 0.1
                    let t = ProcessInfo.processInfo.systemUptime
                    self.animation = Timer.scheduledTimer(withTimeInterval: 1 / 60, repeats: true) {
                        [weak self] timer in
                        guard let self = self, self.live else {
                            timer.invalidate()
                            return
                        }
                        let u = min(1, (ProcessInfo.processInfo.systemUptime - t) / 0.15)
                        self.progress = 1 - pow(1 - u, 3)
                        self.needsDisplay = true
                        if u >= 1 {
                            timer.invalidate()
                            self.animation = nil
                        }
                    }
                }
            }
        }
    }
    private func loadVisible() {
        version += 1
        let current = version
        requests.forEach { QLThumbnailGenerator.shared.cancel($0) }
        requests = []
        previews.removeAll(keepingCapacity: true)
        needsDisplay = true
        for i in offset..<min(files.count, offset + count) {
            let item = files[i]
            if item.folder {
                previews[i] = icon("documents")
                continue
            }
            let url = item.url
            let basic = ws.icon(for: UTType(filenameExtension: url.pathExtension) ?? .data)
            previews[i] = smallIcon(basic, side: 106)
            guard
                ["jpg", "jpeg", "png", "pdf", "heic", "webp", "gif", "mov", "mp4", "tiff", "tif"].contains(
                    url.pathExtension.lowercased())
            else { continue }
            let req = QLThumbnailGenerator.Request(
                fileAt: url, size: NSSize(width: 57, height: 57), scale: 2, representationTypes: .thumbnail)
            requests.append(req)
            QLThumbnailGenerator.shared.generateBestRepresentation(for: req) { [weak self] rep, _ in
                guard let rep = rep else { return }
                DispatchQueue.main.async { [weak self] in
                    guard let self = self, self.live, self.version == current else { return }
                    self.previews[i] = rep.nsImage
                    if let b = self.rows[i] { self.setNeedsDisplay(b.insetBy(dx: -10, dy: -4)) }
                }
            }
        }
    }
    override func finish() {
        closePreview()
        live = false
        animation?.invalidate()
        animation = nil
        requests.forEach { QLThumbnailGenerator.shared.cancel($0) }
        requests = []
        previews.removeAll()
    }
    private func hit(_ p: P) -> Int? { rows.first { $0.value.contains(p) }?.key }
    override func draw(_ dirtyRect: R) {
        rows.removeAll(keepingCapacity: true)
        let n = min(files.count - offset, count)
        let cursor = inside
        for j in (0...max(1, n)).reversed() {
            let more = j == max(n, 1)
            let i = more ? -1 : offset + j
            let text = more ? "Open in Finder" : n == 0 ? info : files[i].url.lastPathComponent
            let f = G(j) * progress
            let x = (Self.origin + 0.86 * f * f).rounded()
            let y = (37 + step * f).rounded()
            let tw = min(
                296, ceil((text as NSString).size(withAttributes: [.font: font(14, more)]).width) + 24)
            let tag = R(x: x - 40 - tw, y: y - 15, width: tw, height: 30)
            let rect = R(x: tag.minX - 4, y: y - 32, width: tw + 78, height: 64)
            if more || n > 0 { rows[i] = rect }
            let hot = (cursor.map { rect.contains($0) } ?? false) || (i == focus && focus != nil)
            withPaint {
                dropShade(4, -2, 0.65)
                grad(
                    tag,
                    hot
                        ? [color(0x075488), color(0x207fbe), color(0x60b5e5)]
                        : [color(0x0d1d2e, 0.96), color(0x35485d, 0.97)], 7)
                edge(tag, color(0x021626), 7)
                edge(tag.insetBy(dx: 1, dy: 1), color(0xcbefff, hot ? 0.9 : 0.36), 6)
            }
            label(text, tag.insetBy(dx: 10, dy: 0), 14, .white, more)
            let image = more ? icon("explorer") : previews[i] ?? icon("downloads")
            let scale = min(56 / image.size.width, 56 / image.size.height)
            let w = image.size.width * scale
            let h = image.size.height * scale
            withPaint {
                dropShade(4, -2, 0.65)
                let t = NSAffineTransform()
                t.translateX(by: x, yBy: y)
                t.rotate(byDegrees: -min(13, 1.3 * f))
                t.concat()
                if hot { fill(R(x: -31, y: -31, width: 62, height: 62), color(0x4ea0d9, 0.68), 8) }
                let rr = R(x: -w / 2, y: -h / 2, width: w, height: h)
                if !more && n > 0 && abs(w - h) > 1 { fill(rr.insetBy(dx: -2, dy: -2), .white, 1.5) }
                NSGraphicsContext.current?.imageInterpolation = .high
                image.draw(in: rr)
            }
        }
    }
    private func closePreview() {
        guard let panel = preview else { return }
        preview = nil
        panel.parent?.removeChildWindow(panel)
        panel.close()
    }
    private func showPreview(_ index: Int?) {
        guard let i = index, files.indices.contains(i), let row = rows[i],
            let parent = window, let screen = parent.screen
        else { return }
        // Consume this press before Quick Look starts: release must not open
        // the file, and further pressure/drag events must not start a drag.
        focus = nil
        down = nil
        needsDisplay = true
        let url = files[i].url
        if let panel = preview, panel.isVisible, panel.representedURL == url { return }
        closePreview()
        let area = screen.visibleFrame.insetBy(dx: 12, dy: 12)
        let anchor = parent.convertToScreen(convert(row, to: nil))
        let left = anchor.minX - area.minX - 12
        let right = area.maxX - anchor.maxX - 12
        let w = min(680, area.width, max(340, left, right))
        let h = min(510, area.height)
        let x = left >= right ? anchor.minX - w - 12 : anchor.maxX + 12
        let frame = R(
            x: min(max(area.minX, x), area.maxX - w),
            y: min(max(area.minY, anchor.midY - h / 2), area.maxY - h), width: w, height: h)
        let panel = FanPreview(
            contentRect: .zero, styleMask: [.titled, .closable, .nonactivatingPanel], backing: .buffered,
            defer: false)
        panel.setFrame(frame, display: false)
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.title = url.lastPathComponent
        panel.representedURL = url
        panel.level = NSWindow.Level(rawValue: parent.level.rawValue + 1)
        guard
            let view = QLPreviewView(
                frame: R(origin: .zero, size: panel.contentRect(forFrameRect: frame).size), style: .normal)
        else { return }
        panel.contentView = view
        view.previewItem = url as NSURL
        preview = panel
        parent.addChildWindow(panel, ordered: .above)
    }
    override func pressureChange(with event: NSEvent) {
        if event.stage == 2 { showPreview(focus) }
    }
    override func quickLook(with event: NSEvent) {
        showPreview(focus ?? hit(convert(event.locationInWindow, from: nil)))
    }
    override func keyDown(with event: NSEvent) {
        if (event.keyCode == 53 || event.keyCode == 49) && preview?.isVisible == true {
            closePreview()
        } else if event.keyCode == 49 {
            showPreview(focus ?? inside.flatMap(hit))
        } else {
            super.keyDown(with: event)
        }
    }
    override func mouseMoved(with event: NSEvent) { if focus == nil { needsDisplay = true } }
    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        closePreview()
        focus = hit(p)
        down = p
        needsDisplay = true
        if focus == nil { dismiss?() }
    }
    override func mouseUp(with event: NSEvent) {
        defer {
            focus = nil
            down = nil
            needsDisplay = true
        }
        guard let i = focus, hit(convert(event.locationInWindow, from: nil)) == i else { return }
        let url = files.indices.contains(i) ? files[i].url : URL(fileURLWithPath: downloads.path)
        dismiss?()
        if event.modifierFlags.contains(.command) && i >= 0 {
            ws.activateFileViewerSelecting([url])
        } else {
            ws.open(url)
        }
    }
    override func mouseDragged(with event: NSEvent) {
        guard let i = focus, files.indices.contains(i), let d = down, let row = rows[i] else { return }
        let p = convert(event.locationInWindow, from: nil)
        guard hypot(p.x - d.x, p.y - d.y) > 4 else { return }
        let item = NSDraggingItem(pasteboardWriter: files[i].url as NSURL)
        let x = row.maxX - 34
        item.setDraggingFrame(
            R(x: (abs(x - p.x) < 42 ? x : p.x) - 27, y: p.y - 27, width: 54, height: 54),
            contents: previews[i] ?? icon("downloads"))
        focus = nil
        down = nil
        let session = beginDraggingSession(with: [item], event: event, source: self)
        session.animatesToStartingPositionsOnCancelOrFail = false
        window?.orderOut(nil)
    }
    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext)
        -> NSDragOperation
    { [.copy, .link, .generic] }
    func draggingSession(
        _ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation
    ) { dismiss?() }
    override func scrollWheel(with event: NSEvent) {
        guard files.count > count, focus == nil else { return }
        wheel += event.scrollingDeltaY * (event.hasPreciseScrollingDeltas ? 1 : 32)
        guard abs(wheel) > 22 else { return }
        let next = max(0, min(files.count - count, offset + (wheel < 0 ? 1 : -1)))
        wheel = 0
        if next != offset {
            offset = next
            loadVisible()
        }
    }
}
