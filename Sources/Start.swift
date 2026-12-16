import AppKit

class StartMenu: Hover {
    var actions = [(R, () -> Void)]()
    var dismiss: (() -> Void)?
    var option: ((Int) -> Void)?
    var favorites = pinned()
    let links = [
        Item(NSFullUserName().components(separatedBy: " ").first ?? "Home", "user", home.path), documents,
        downloads, Item("Pictures", "pictures", home.appendingPathComponent("Pictures").path),
        Item("Music", "music", home.appendingPathComponent("Music").path), computer, settings, bin,
    ]
    override func draw(_ dirtyRect: R) {
        actions = []
        let r = R(x: 0, y: 0, width: 440, height: 504)
        withPaint {
            dropShade(6, -2, 0.65)
            grad(
                r,
                [color(0x0d293e, 0.98), color(0x245276, 0.98), color(0x19364f, 0.97), color(0x5683a6, 0.97)],
                8)
        }
        edge(r, color(0x09223b), 8)
        edge(r.insetBy(dx: 1, dy: 1), color(0xe4f6ff, 0.72), 7)
        let left = R(x: 8, y: 8, width: 256, height: 488)
        fill(left, color(0xffffff), 5)
        edge(left, color(0x163146), 5)
        func row(_ rect: R, _ action: @escaping () -> Void, _ side: Bool = false) {
            actions.append((rect, action))
            if let p = inside, rect.contains(p) {
                if side {
                    sheen(rect, withState: 1)
                } else {
                    grad(rect, [color(0xcbebff), color(0xf1faff)], 3)
                    edge(rect, color(0x7fbbdd), 3)
                    edge(rect.insetBy(dx: 1, dy: 1), .white, 3)
                }
            }
        }
        let leftItems = Array(favorites.prefix(9))
        for (i, item) in leftItems.enumerated() {
            let frame = R(x: 13, y: 442 - G(i) * 47, width: 246, height: 46)
            row(frame, { item.open() })
            picture(item.art, R(x: 20, y: frame.minY + 5, width: 36, height: 36))
            label(
                item.name, R(x: 65, y: frame.minY, width: 190, height: 46), 14, color(0x11151c), false, .left)
        }
        fill(R(x: 20, y: 60, width: 228, height: 1), color(0xd2d8de))
        let all = R(x: 13, y: 13, width: 246, height: 43)
        row(all, { ws.open(URL(fileURLWithPath: "/Applications")) })
        label("▶", R(x: 20, y: 12, width: 28, height: 45), 13, color(0x2d3f51))
        label("All Programs", R(x: 53, y: 13, width: 195, height: 43), 14, color(0x141820), true, .left)
        let avatar = R(x: 313, y: 458, width: 76, height: 76)
        withPaint {
            dropShade(5, -2, 0.65)
            grad(avatar, [color(0x739ab7), .white, color(0x204366), .white], 9)
            edge(avatar, color(0x0a2740), 9)
            let inner = avatar.insetBy(dx: 5, dy: 5)
            grad(inner, [color(0x84e7fb), color(0x248ad3), color(0x061e49)], 5)
            picture("user", inner.insetBy(dx: 2, dy: 2))
            edge(inner, color(0x233d56), 5)
        }
        for (i, item) in links.enumerated() {
            let frame = R(x: 271, y: 404 - G(i) * 41 - (i >= 5 ? 10 : 0), width: 161, height: 39)
            row(frame, { item.open() }, true)
            withPaint {
                dropShade(2, -1)
                label(item.name, frame.insetBy(dx: 10, dy: 0), 14, .white, i == 0, .left)
            }
            if i == 4 { fill(R(x: 280, y: frame.minY - 7, width: 141, height: 1), color(0xa6c8df, 0.7)) }
        }
        for (i, title) in ["Personalize", "Show Mac Dock", "Restore Mac…"].enumerated() {
            let frame = R(x: 271, y: 71 - G(i) * 31, width: 161, height: 30)
            row(frame, { [weak self] in self?.option?(i) }, true)
            if i == 2 { sheen(frame) }
            label(title, frame.insetBy(dx: 10, dy: 0), 13, .white, false, i == 2 ? .center : .left)
        }
    }
    override func mouseUp(with event: NSEvent) {
        guard let p = inside, let action = actions.first(where: { $0.0.contains(p) })?.1 else { return }
        dismiss?()
        action()
    }
    override func rightMouseDown(with event: NSEvent) { dismiss?() }
}
