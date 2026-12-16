import AppKit

let agent = "io.github.glossfield.desktop"
#if FIXTURES
    let base = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
    let assets = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(
        "Resources")
#else
    let base = home.appendingPathComponent("Library/Application Support/Glossfield", isDirectory: true)
    let assets = Bundle.main.resourceURL ?? base
#endif
let pref = UserDefaults.standard
let pack = base.appendingPathComponent("Classic")
let hasClassic = fm.fileExists(atPath: pack.appendingPathComponent("catalog.json").path)
#if FIXTURES
    let useClassic = hasClassic
#else
    let useClassic = hasClassic && (pref.object(forKey: "UseClassic") as? Bool ?? true)
#endif
let wallpapers: [URL] = {
    var result = [URL]()
    let extensions: Set<String> = ["jpeg", "jpg", "png", "heic", "bmp"]
    for root in [pack, base, assets] {
        let folder = root.appendingPathComponent("Wallpapers")
        let items =
            (try? fm.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? []
        let images = items.filter { extensions.contains($0.pathExtension.lowercased()) }
        result.append(contentsOf: images.sorted { $0.lastPathComponent < $1.lastPathComponent })
    }
    return result
}()
private let previous = base.appendingPathComponent("PreviousWallpaper.plist")
private struct Background: Codable {
    let screen: UInt32
    let url: URL
    let applied: URL
}
private func display(_ s: NSScreen) -> UInt32 {
    (s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
}
private func savedBackground() -> Background? {
    guard let data = try? Data(contentsOf: previous) else { return nil }
    return try? PropertyListDecoder().decode(Background.self, from: data)
}
// Change only the primary display's current Space. Never overwrite another
// desktop's backup, or restore over a newer choice made in System Settings.
@discardableResult func wallpaper(_ url: URL) -> Bool {
    guard let screen = NSScreen.screens.first, let old = ws.desktopImageURL(for: screen) else { return false }
    if old.path == url.path { return true }
    let saved = savedBackground()
    if let saved = saved, saved.screen != display(screen) {
        NSLog("Restore the original display first")
        return false
    }
    let original = saved?.applied.path == old.path ? saved?.url ?? old : old
    let entry = Background(screen: display(screen), url: original, applied: url)
    do {
        try fm.createDirectory(at: base, withIntermediateDirectories: true)
        try PropertyListEncoder().encode(entry).write(to: previous, options: .atomic)
        do {
            try ws.setDesktopImageURL(
                url, for: screen,
                options: [
                    .allowClipping: true, .imageScaling: NSImageScaling.scaleProportionallyUpOrDown.rawValue,
                ])
        } catch {
            if let saved = saved {
                try PropertyListEncoder().encode(saved).write(to: previous, options: .atomic)
            } else {
                try? fm.removeItem(at: previous)
            }
            throw error
        }
        return true
    } catch {
        NSLog("Could not apply wallpaper: %@", error.localizedDescription)
        return false
    }
}
func restorePicture() -> Bool {
    guard fm.fileExists(atPath: previous.path) else { return true }
    guard let entry = savedBackground(),
        let screen = NSScreen.screens.first(where: { display($0) == entry.screen }),
        let current = ws.desktopImageURL(for: screen)
    else { return false }
    do {
        if current.path == entry.applied.path {
            try ws.setDesktopImageURL(entry.url, for: screen, options: [:])
        }
        try fm.removeItem(at: previous)
        return true
    } catch {
        NSLog("Wallpaper: %@", error.localizedDescription)
        return false
    }
}

private struct Catalog: Decodable {
    let names: [String: String]
    let bundles: [String: String]
}
// Paths in an index are relative to its own directory. Local overrides win;
// reloading them does not require changing the signed executable.
private let libraries: [(URL, Catalog)] = {
    var roots = [base.appendingPathComponent("Local")]
    if useClassic { roots.append(pack) }
    roots.append(base.appendingPathComponent("Icons"))
    return roots.compactMap { root in
        guard let data = try? Data(contentsOf: root.appendingPathComponent("catalog.json")),
            let index = try? JSONDecoder().decode(Catalog.self, from: data)
        else { return nil }
        return (root, index)
    }
}()
func appArtwork(_ id: String, _ name: String, _ path: String) -> String {
    for (root, index) in libraries {
        if let file = index.bundles[id.lowercased()] ?? index.names[name.lowercased()] {
            let url = root.appendingPathComponent(file).standardizedFileURL
            if url.path.hasPrefix(root.standardizedFileURL.path + "/"), fm.fileExists(atPath: url.path) {
                return url.path
            }
        }
    }
    return id == "com.apple.finder" ? "explorer" : path
}
