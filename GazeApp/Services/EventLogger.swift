import Foundation

/// Writes a CSV event log to disk.
/// All timestamps are milliseconds elapsed since `markStart()` was called.
class EventLogger {

    private let url: URL
    private var lines: [String] = []
    private var recordingStart: Date = Date()

    init(url: URL, header: String) {
        self.url = url
        lines.append(header)
    }

    /// Call this immediately when camera recording begins — sets the time origin.
    func markStart() {
        recordingStart = Date()
    }

    /// Milliseconds elapsed since `markStart()`.
    func elapsedMs() -> Int {
        Int(Date().timeIntervalSince(recordingStart) * 1000)
    }

    /// Append a pre-formatted CSV row.
    func log(_ row: String) {
        lines.append(row)
    }

    /// Write all rows to disk. Safe to call multiple times.
    func save() {
        let content = lines.joined(separator: "\n")
        try? content.write(to: url, atomically: true, encoding: .utf8)
    }
}
