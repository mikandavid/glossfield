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
case "--upgrade-picture":
    // v0.1.0 stored pictures inside the replaceable app. Move only an active
    // legacy selection over to Bliss. Never change a user's own wallpaper.
    let legacy = assets.appendingPathComponent("Wallpapers")
    if let screen = NSScreen.screens.first, let current = ws.desktopImageURL(for: screen),
        current.deletingLastPathComponent().path == legacy.path,
        ["Meadow.jpg", "Afterglow.jpg", "Moonrise.jpg"].contains(current.lastPathComponent),
        let bliss = wallpapers.first(where: { $0.lastPathComponent == "Bliss.jpg" })
    {
        exit(wallpaper(bliss) ? 0 : 1)
    }
case "--restore-picture": exit(restorePicture() ? 0 : 1)
case "--check":
    guard let screen = NSScreen.screens.first else { exit(1) }
    let height = screen.visibleFrame.minY - screen.frame.minY
    print(useClassic ? "Windows XP + Windows 7 icons" : "Local icons only")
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
