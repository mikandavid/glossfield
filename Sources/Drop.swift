import AppKit

enum FileDrop {
    static func report(_ e: Error) {
        DispatchQueue.main.async { NSAlert(error: e).runModal() }
    }
    static func open(_ urls: [URL], _ item: Item) {
        if item.path == downloads.path {
            DispatchQueue.global(qos: .userInitiated).async {
                for src in urls {
                    let dst = URL(fileURLWithPath: item.path).appendingPathComponent(src.lastPathComponent)
                    if src.standardizedFileURL == dst.standardizedFileURL { continue }
                    do { try FileManager.default.copyItem(at: src, to: dst) } catch { report(error) }
                }
            }
        } else {
            ws.open(
                urls, withApplicationAt: URL(fileURLWithPath: item.path),
                configuration: NSWorkspace.OpenConfiguration()
            ) { _, error in
                if let error = error { report(error) }
            }
        }
    }

    // Reading a promised file can force the source app to render the capture.
    // Ask only at drop time and receive its file on a separate queue.
    static let queue: OperationQueue = {
        let q = OperationQueue()
        q.maxConcurrentOperationCount = 2
        q.qualityOfService = .userInitiated
        return q
    }()
    static func take(_ pb: NSPasteboard, for item: Item) -> Bool {
        let isBin = item.path == "trash"
        if !isBin, pb.canReadObject(forClasses: [NSFilePromiseReceiver.self], options: nil),
            let promises = pb.readObjects(forClasses: [NSFilePromiseReceiver.self], options: nil)
                as? [NSFilePromiseReceiver], !promises.isEmpty
        {
            for promise in promises {
                var folder = URL(fileURLWithPath: downloads.path)
                if item.path != downloads.path {
                    folder = FileManager.default.temporaryDirectory.appendingPathComponent(
                        "FileDrop-" + UUID().uuidString, isDirectory: true)
                    do { try fm.createDirectory(at: folder, withIntermediateDirectories: true) } catch {
                        report(error)
                        return false
                    }
                }
                promise.receivePromisedFiles(atDestination: folder, options: [:], operationQueue: queue) {
                    url, error in
                    if let error = error {
                        report(error)
                        return
                    }
                    if item.path != downloads.path { DispatchQueue.main.async { open([url], item) } }
                }
            }
            return true
        }
        guard
            let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])
                as? [URL], !urls.isEmpty
        else { return false }
        if isBin {
            let a = NSAlert()
            a.messageText = "Move \(urls.count) item\(urls.count==1 ? "":"s") to the Recycle Bin?"
            a.addButton(withTitle: "Move to Bin")
            a.addButton(withTitle: "Cancel")
            guard a.runModal() == NSApplication.ModalResponse.alertFirstButtonReturn else { return false }
            ws.recycle(urls) { _, e in if let e = e { report(e) } }
        } else {
            open(urls, item)
        }
        return true
    }
}
