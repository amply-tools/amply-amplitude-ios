import Foundation
import os.log

/// Warnings once per plugin, debug notes only when asked for. Both prefixed `[Amply]`.
final class PluginLog {
    enum Level {
        case warning
        case debug
    }

    typealias Emit = (Level, String) -> Void

    private let isDebug: Bool
    private let emit: Emit
    private let lock = NSLock()
    private var issuedWarnings = Set<String>()

    init(isDebug: Bool, emit: @escaping Emit = PluginLog.systemLog) {
        self.isDebug = isDebug
        self.emit = emit
    }

    func warnOnce(_ key: String, _ message: String) {
        lock.lock()
        let isFirst = issuedWarnings.insert(key).inserted
        lock.unlock()
        if isFirst {
            emit(.warning, "[Amply] \(message)")
        }
    }

    func note(_ message: @autoclosure () -> String) {
        guard isDebug else { return }
        emit(.debug, "[Amply] \(message())")
    }

    private static let osLog = OSLog(subsystem: "tools.amply.amplitude", category: "Amply")

    /// `.default` rather than `.debug` for notes: they are asked for with `debug: true`, and a
    /// `.debug` entry is dropped by Console unless the reader turns debug messages on.
    static func systemLog(_ level: Level, _ message: String) {
        let type: OSLogType = level == .warning ? .error : .default
        os_log("%{public}@", log: osLog, type: type, message)
    }
}
