import Foundation

/// A small text log shared by every process. It is how problems get reported.
enum EventLog {
    enum Source: String {
        case app, monitor, shieldConfiguration, shieldAction, widgets

        static var current: Source {
            let suffix = Bundle.main.bundleIdentifier?.split(separator: ".").last.map(String.init) ?? ""
            switch suffix {
            case "monitor": return .monitor
            case "shieldconfiguration": return .shieldConfiguration
            case "shieldaction": return .shieldAction
            case "widgets": return .widgets
            default: return .app
            }
        }
    }

    private static let maximumBytes = 200_000
    private static var url: URL { AppGroup.containerURL.appendingPathComponent("events.log") }

    static func write(_ message: String, source: Source = .current) {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        let line = "\(formatter.string(from: Date())) [\(source.rawValue)] \(message)\n"
        FileLock.withLock("events", timeout: 1) {
            append(Data(line.utf8))
        }
    }

    /// Oldest first, one event per line.
    static func read() -> String {
        guard let data = try? Data(contentsOf: url) else {
            return ""
        }
        return String(decoding: data, as: UTF8.self)
    }

    static func clear() {
        FileLock.withLock("events", timeout: 1) {
            _ = try? FileManager.default.removeItem(at: url)
        }
    }

    private static func append(_ data: Data) {
        guard let handle = try? FileHandle(forWritingTo: url) else {
            try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            return
        }
        defer { try? handle.close() }
        guard let end = try? handle.seekToEnd() else {
            return
        }
        try? handle.write(contentsOf: data)
        if end + UInt64(data.count) > UInt64(maximumBytes) {
            trim()
        }
    }

    /// Keeps the newer half, from a line boundary.
    private static func trim() {
        guard let data = try? Data(contentsOf: url) else {
            return
        }
        var tail = data.suffix(maximumBytes / 2)
        if let newline = tail.firstIndex(of: UInt8(ascii: "\n")) {
            tail = tail.suffix(from: tail.index(after: newline))
        }
        try? Data(tail).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}
