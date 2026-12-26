import Foundation

/// Local diagnostics only. Keep the most recent events, never input reports.
final class Activity {
    let url = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Logs/MouseSleepGuard.log")
    private let date = ISO8601DateFormatter()

    func note(_ message: String) {
        let entry = "\(date.string(from: Date()))  \(message)\n"
        var log = (try? Data(contentsOf: url)) ?? Data()
        if log.count > 128 * 1024 {
            log = Data(log.suffix(64 * 1024).drop(while: { $0 != 10 }).dropFirst())
        }
        log.append(contentsOf: entry.utf8)
        try? log.write(to: url, options: .atomic)
    }
}
