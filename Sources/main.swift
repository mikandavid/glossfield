import AppKit

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let arguments = CommandLine.arguments.dropFirst()
switch arguments.first {
case "--wallpaper":
    guard
        let url = wallpapers.first(where: { $0.deletingPathExtension().lastPathComponent == arguments.last }),
        wallpaper(url)
    else { exit(1) }
case "--restore-picture": exit(restorePicture() ? 0 : 1)
case "--check":
    guard !wallpapers.isEmpty, let screen = NSScreen.screens.first else { exit(1) }
    let height = screen.visibleFrame.minY - screen.frame.minY
    print("\(wallpapers.count) wallpapers • bottom inset \(Int(height)) pt • \(pinned().count) pins")
    if height < 36 || height >= 145 {
        print("Use a visible bottom Dock and leave full screen to show Glossfield.")
    }
case nil:
    let desktop = Desktop()
    app.delegate = desktop
    withExtendedLifetime(desktop) { app.run() }
default: exit(64)
}
