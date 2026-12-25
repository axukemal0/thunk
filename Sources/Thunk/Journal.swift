import Foundation

enum Journal {
    static let file = URL.libraryDirectory.appending(path: "Logs/Thunk/thunk.log")
    private static let queue = DispatchQueue(label: "thunk.journal")
    private static let lock = NSLock()
    private static var pulse = ProcessInfo.processInfo.systemUptime
    private static var watching = false

    static func note(_ text: String) {
        let line = Date.now.formatted(.iso8601.time(includingFractionalSeconds: true)) + " " + text + "\n"
        queue.async {
            let files = FileManager.default
            try? files.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            if let size = try? files.attributesOfItem(atPath: file.path)[.size] as? Int, size > 400_000 { try? files.removeItem(at: file) }
            if !files.fileExists(atPath: file.path) { files.createFile(atPath: file.path, contents: nil) }
            guard let handle = try? FileHandle(forWritingTo: file) else { return }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: Data(line.utf8))
            try? handle.close()
        }
    }

    static func watchForStalls() {
        guard !watching else { return }
        watching = true
        RunLoop.main.add(Timer(timeInterval: 0.25, repeats: true) { _ in
            lock.withLock { pulse = ProcessInfo.processInfo.systemUptime }
        }, forMode: .common)
        let thread = Thread {
            var stalled = 0.0
            while true {
                Thread.sleep(forTimeInterval: 0.5)
                let gap = ProcessInfo.processInfo.systemUptime - lock.withLock { pulse }
                if gap > 1 {
                    if stalled == 0 { note("STALL started") }
                    stalled = gap
                } else if stalled > 0 {
                    note(String(format: "STALL ended after %.1f s", stalled))
                    stalled = 0
                }
            }
        }
        thread.qualityOfService = .utility
        thread.start()
    }
}
