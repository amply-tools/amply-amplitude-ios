import Foundation

/// What may reach Amply from an event. Amply's forwarding policy would drop the rest anyway; doing
/// it here keeps what crosses into the SDK to values it can read.
///
/// | in                                   | out                                     |
/// |--------------------------------------|-----------------------------------------|
/// | text, finite number, boolean         | as is (a boolean stays a boolean)       |
/// | date                                 | milliseconds since 1970                 |
/// | array of text, numbers, booleans     | array; numbers as text, `1` not `1.0`   |
/// | nil, `NSNull`, dictionary, NaN, ±inf, array with anything else | left out  |
enum ForwardedValues {
    static func properties(_ entries: [String: Any?]) -> [String: Any] {
        entries.reduce(into: [String: Any]()) { result, entry in
            if let value = value(entry.value) {
                result[entry.key] = value
            }
        }
    }

    static func value(_ raw: Any?) -> Any? {
        guard let value = unwrapped(raw) else { return nil }
        if let scalar = Scalar(value) {
            return flat(scalar)
        }
        guard dictionaryEntries(value) == nil, let items = arrayItems(value) else { return nil }
        let converted = items.map(arrayItem)
        guard converted.allSatisfy({ $0 != nil }) else { return nil }
        return converted.compactMap { $0 }
    }

    private static func flat(_ scalar: Scalar) -> Any? {
        switch scalar {
        case .text(let text): return text
        case .boolean(let flag): return flag
        case .number(let number): return number.doubleValue.isFinite ? number : nil
        case .date(let date): return DateMillis.of(date).map { NSNumber(value: $0) }
        }
    }

    private static func arrayItem(_ raw: Any?) -> Any? {
        guard let value = unwrapped(raw), let scalar = Scalar(value) else { return nil }
        switch scalar {
        case .text(let text): return text
        case .boolean(let flag): return flag
        case .number(let number): return NumberText.of(number)
        case .date(let date): return DateMillis.of(date).map { String($0) }
        }
    }
}

/// What may become an Amply custom property.
enum UserPropertyValues {
    static let maxKeyLength = 32
    static let maxTextLength = 255

    static func isKey(_ key: String) -> Bool {
        !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && key.utf16.count <= maxKeyLength
    }

    /// Text up to 255, a boolean or a finite number. Too long is refused, not cut: a cut value in
    /// targeting is worse than none.
    static func scalar(_ raw: Any?) -> Any? {
        guard let value = unwrapped(raw), let scalar = Scalar(value) else { return nil }
        switch scalar {
        case .text(let text): return text.utf16.count <= maxTextLength ? text : nil
        case .boolean(let flag): return flag
        case .number(let number): return number.doubleValue.isFinite ? number : nil
        case .date: return nil
        }
    }

    /// A list of text and finite numbers as a string set, numbers as text. Anything else in it
    /// costs the whole list.
    static func setItems(_ raw: Any?) -> [String]? {
        guard let value = unwrapped(raw), let items = arrayItems(value) else { return nil }
        let converted = items.map(setItem)
        guard converted.allSatisfy({ $0 != nil }) else { return nil }
        return converted.compactMap { $0 }
    }

    /// The operand of a list operation: a list, or one value standing for a list of one.
    static func setOperand(_ raw: Any?) -> [String]? {
        guard let value = unwrapped(raw) else { return nil }
        if arrayItems(value) != nil {
            return setItems(value)
        }
        return setItem(value).map { [$0] }
    }

    static func isList(_ raw: Any?) -> Bool {
        unwrapped(raw).map { arrayItems($0) != nil } ?? false
    }

    private static func setItem(_ raw: Any?) -> String? {
        guard let value = unwrapped(raw), let scalar = Scalar(value) else { return nil }
        switch scalar {
        case .text(let text): return text
        case .number(let number): return NumberText.of(number)
        case .boolean, .date: return nil
        }
    }
}
