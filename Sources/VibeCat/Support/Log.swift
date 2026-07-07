import Foundation
import os

/// Lightweight logging that goes to both stdout (for terminal runs) and the
/// unified log (for `open`-launched runs, viewable via `log stream`).
enum Log {
    private static let logger = Logger(subsystem: "com.ryzzzen.vibecat", category: "app")

    static func info(_ message: String) {
        // .notice (not .info) so messages persist to disk and show up in
        // `log show`, not just a live `log stream`.
        logger.notice("\(message, privacy: .public)")
        print("[VibeCat] \(message)")
    }

    static func error(_ message: String) {
        logger.error("\(message, privacy: .public)")
        print("[VibeCat] ERROR: \(message)")
    }
}
