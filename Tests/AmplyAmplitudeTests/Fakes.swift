import Foundation
@testable import AmplyAmplitude

/// Every call the plugin made into Amply, in order.
final class RecordingSink: AmplySink {
    enum Call {
        case track(name: String, properties: [String: Any], asSets: Bool)
        case setUserId(String?)
        case setProperties([String: Any])
        case setSet(String, [String])
        case addToSet(String, [String])
        case removeFromSet(String, [String])
        case remove(String)
    }

    private let lock = NSLock()
    private var recorded: [Call] = []

    var calls: [Call] {
        lock.lock()
        defer { lock.unlock() }
        return recorded
    }

    var tracked: [(name: String, properties: [String: Any], asSets: Bool)] {
        calls.compactMap {
            if case let .track(name, properties, asSets) = $0 { return (name, properties, asSets) }
            return nil
        }
    }

    var userIds: [String?] {
        calls.compactMap {
            if case let .setUserId(userId) = $0 { return .some(userId) }
            return nil
        }
    }

    /// A readable one-line form for each call, for order-sensitive assertions.
    var summary: [String] {
        calls.map { call in
            switch call {
            case let .track(name, _, _): return "track \(name)"
            case let .setUserId(userId): return "setUserId \(userId ?? "nil")"
            case let .setProperties(properties): return "set \(properties.keys.sorted())"
            case let .setSet(key, values): return "setSet \(key) \(values)"
            case let .addToSet(key, values): return "add \(key) \(values)"
            case let .removeFromSet(key, values): return "removeFromSet \(key) \(values)"
            case let .remove(key): return "remove \(key)"
            }
        }
    }

    private func record(_ call: Call) {
        lock.lock()
        recorded.append(call)
        lock.unlock()
    }

    func trackForwarded(source: String, eventName: String, properties: [String: Any], forwardArraysAsSets: Bool) {
        precondition(source == "amplitude")
        record(.track(name: eventName, properties: properties, asSets: forwardArraysAsSets))
    }

    func setUserId(_ userId: String?) { record(.setUserId(userId)) }
    func setCustomProperties(_ properties: [String: Any]) { record(.setProperties(properties)) }
    func setCustomPropertySet(key: String, values: [String]) { record(.setSet(key, values)) }
    func addToCustomPropertySet(key: String, values: [String]) { record(.addToSet(key, values)) }
    func removeFromCustomPropertySet(key: String, values: [String]) { record(.removeFromSet(key, values)) }
    func removeCustomProperty(key: String) { record(.remove(key)) }
}

final class FakeAmplitudeState: AmplitudeState {
    var currentUserId: String?
    var isOptedOut = false
}

final class RecordingLog {
    private(set) var lines: [(PluginLog.Level, String)] = []

    var warnings: [String] { lines.filter { $0.0 == .warning }.map { $0.1 } }
    var notes: [String] { lines.filter { $0.0 == .debug }.map { $0.1 } }

    func makeLog(isDebug: Bool) -> PluginLog {
        PluginLog(isDebug: isDebug) { [weak self] level, message in self?.lines.append((level, message)) }
    }
}

struct TestError: Error {}

/// A core wired to fakes, with helpers that build events the way Amplitude delivers them.
final class Harness {
    let sink = RecordingSink()
    let state = FakeAmplitudeState()
    let log = RecordingLog()
    let core: ForwardingCore

    init(_ options: AmplyAmplitudeOptions = AmplyAmplitudeOptions()) {
        core = ForwardingCore(sink: sink, state: state, options: options, log: log.makeLog(isDebug: options.debug))
    }

    /// An event as Amplitude stamps it: with its current user id unless told otherwise.
    func track(_ name: String, _ properties: [String: Any?] = [:], userId: String?? = .none, deviceId: String? = nil) {
        core.handle(IncomingEvent(
            eventType: name,
            eventProperties: properties,
            userProperties: nil,
            userId: userId ?? state.currentUserId,
            timestamp: 1_700_000_000_000,
            deviceId: deviceId
        ))
    }

    func identify(_ userProperties: [String: Any?]) {
        core.handle(IncomingEvent(
            eventType: "$identify",
            eventProperties: [:],
            userProperties: userProperties,
            userId: state.currentUserId,
            timestamp: nil
        ))
    }
}

func regex(_ pattern: String) -> NSRegularExpression {
    // swiftlint:disable:next force_try
    try! NSRegularExpression(pattern: pattern)
}
