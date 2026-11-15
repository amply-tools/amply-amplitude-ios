import Foundation

/// The event `filter` and `transform` look at: a copy, so nothing done to it reaches Amplitude or
/// its other destinations.
///
/// Dictionaries and arrays are copied into Swift ones down to ten levels; text, numbers, booleans,
/// dates and `NSNull` come along, anything else (class instances, deeper branches) is left out.
/// A missing value is `NSNull`. Autocaptured events arrive here already without their
/// `[Amplitude] ` prefix, in the name and in the property keys.
public struct AmplitudeEvent {
    public let eventType: String
    public let eventProperties: [String: Any]
    public let userProperties: [String: Any]
    public let userId: String?
    /// Milliseconds since 1970, as Amplitude stamped the event.
    public let timestamp: Int64?

    public init(
        eventType: String,
        eventProperties: [String: Any] = [:],
        userProperties: [String: Any] = [:],
        userId: String? = nil,
        timestamp: Int64? = nil
    ) {
        self.eventType = eventType
        self.eventProperties = eventProperties
        self.userProperties = userProperties
        self.userId = userId
        self.timestamp = timestamp
    }
}

/// A copy sharing no mutable object with the original. The depth limit also stops a container
/// that holds itself, and the budget stops a container shared many times over from being walked
/// exponentially often.
enum PlainCopy {
    static let maxDepth = 10
    static let maxValues = 1000

    static func dictionary(_ entries: [String: Any?]?) -> [String: Any] {
        var budget = maxValues
        return copyEntries((entries ?? [:]).map { ($0.key, $0.value) }, depth: 0, budget: &budget)
    }

    private static func copyEntries(_ entries: [(String, Any?)], depth: Int, budget: inout Int) -> [String: Any] {
        var copied: [String: Any] = [:]
        for (key, item) in entries {
            if let value = copy(item, depth: depth, budget: &budget) {
                copied[key] = value
            }
        }
        return copied
    }

    /// `nil` means the value is left out.
    private static func copy(_ raw: Any?, depth: Int, budget: inout Int) -> Any? {
        guard budget > 0 else { return nil }
        budget -= 1
        guard let value = unwrapped(raw), !(value is NSNull) else { return NSNull() }
        if let scalar = Scalar(value) {
            return copyScalar(scalar)
        }
        guard depth < maxDepth else { return nil }
        if let entries = dictionaryEntries(value) {
            return copyEntries(entries, depth: depth + 1, budget: &budget)
        }
        if let items = arrayItems(value) {
            return items.compactMap { copy($0, depth: depth + 1, budget: &budget) }
        }
        return nil
    }

    private static func copyScalar(_ scalar: Scalar) -> Any {
        switch scalar {
        case .text(let text): return String(text)
        case .boolean(let flag): return flag
        case .number(let number): return number
        case .date(let date): return date
        }
    }
}
