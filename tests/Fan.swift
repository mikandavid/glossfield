// Run with tools/test in a GUI session. Uses only a temporary file.
import AppKit
import Quartz

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
app.finishLaunching()
let dest = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let folder = dest.appendingPathComponent("samples", isDirectory: true)
try fm.createDirectory(at: folder, withIntermediateDirectories: true)
try "Quick Look test only".write(
    to: folder.appendingPathComponent("Preview sample.txt"), atomically: true, encoding: .utf8)
precondition(downloads.path == folder.path, "Use tools/test with the isolated fixture")
let desktop = Desktop()
let f = NSScreen.screens.first!.frame
let frame = R(x: f.minX, y: f.minY + 64, width: f.width, height: 55)
desktop.screenFrame = f
desktop.safeFrame = R(x: f.minX, y: f.minY + 55, width: f.width, height: 360)
desktop.strip = Panel(frame, level: Int(CGWindowLevelForKey(.dockWindow)) + 1, desktop.bar)
desktop.bar.items = [downloads, bin]
desktop.bar.refresh()
desktop.showPopup(0)
func wait(_ t: TimeInterval) { RunLoop.main.run(until: Date().addingTimeInterval(t)) }
wait(0.5)
let panel = desktop.popup!
let fan = panel.contentView as! DownloadsFan
print("fan", panel.frame, panel.isKeyWindow, fan.pressureConfiguration?.pressureBehavior.rawValue ?? -1)
precondition(panel.isKeyWindow && fan.pressureConfiguration?.pressureBehavior == .primaryDeepClick)
for p in [P(x: 352, y: 37), P(x: 316, y: 37), P(x: 311, y: 65), P(x: 350, y: 70), P(x: 266, y: 37)] {
    let n = NSWindow.windowNumber(at: panel.convertPoint(toScreen: p), belowWindowWithWindowNumber: 0)
    print("hit", p, n, panel.windowNumber, n == panel.windowNumber ? "OK" : "CLICK-THROUGH")
    precondition(n == panel.windowNumber)
}
func event(_ type: NSEvent.EventType) -> NSEvent {
    NSEvent.mouseEvent(
        with: type, location: P(x: 316, y: 37), modifierFlags: [], timestamp: 0,
        windowNumber: panel.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
}
class LightClick: NSEvent { override var stage: Int { 1 } }
class DeepClick: NSEvent { override var stage: Int { 2 } }
fan.mouseDown(with: event(.leftMouseDown))
fan.pressureChange(with: LightClick())
precondition(panel.childWindows?.isEmpty != false)
fan.pressureChange(with: DeepClick())
fan.pressureChange(with: DeepClick())
wait(0.25)
func checkPreview() {
    let child = panel.childWindows!.first!
    let view = child.contentView as! QLPreviewView
    print(
        "preview", child.isVisible, child.frame, view.previewItem?.previewItemURL?.lastPathComponent ?? "nil")
    precondition(
        child.isVisible && view.previewItem?.previewItemURL?.lastPathComponent == "Preview sample.txt")
}
checkPreview()
fan.mouseUp(with: event(.leftMouseUp))
precondition(desktop.popup === panel)
func key(_ n: UInt16) -> NSEvent {
    NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: panel.windowNumber,
        context: nil, characters: " ", charactersIgnoringModifiers: " ", isARepeat: false, keyCode: n)!
}
fan.keyDown(with: key(53))
wait(0.05)
precondition(panel.childWindows?.isEmpty != false && desktop.popup === panel)
fan.quickLook(with: event(.leftMouseDown))
wait(0.1)
checkPreview()
fan.keyDown(with: key(49))
wait(0.05)
precondition(panel.childWindows?.isEmpty != false)
fan.mouseDown(with: event(.leftMouseDown))
fan.keyDown(with: key(49))
wait(0.1)
checkPreview()
fan.mouseUp(with: event(.leftMouseUp))
fan.keyDown(with: key(53))
fan.keyDown(with: key(53))
precondition(desktop.popup == nil)
print("Preview and dismissal OK")
