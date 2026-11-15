import Foundation

/// One flat value as the plugin sees it, whatever Swift or Objective-C type it came in.
enum Scalar {
    case text(String)
    case boolean(Bool)
    case number(NSNumber)
    case date(Date)

    /// `nil` for anything that is not text, a boolean, a number or a date: containers, `NSNull`,
    /// class instances. Booleans are told apart from numbers by their Core Foundation type, so an
    /// `NSNumber` holding `true` stays a boolean and a `1` stays a number.
    init?(_ value: Any) {
        if let text = value as? String {
            self = .text(text)
        } else if let date = value as? Date {
            self = .date(date)
        } else if let number = value as? NSNumber {
            self = CFGetTypeID(number) == CFBooleanGetTypeID() ? .boolean(number.boolValue) : .number(number)
        } else {
            return nil
        }
    }
}

/// `Any?` values in Amplitude's dictionaries can hold a nested `Optional` boxed in `Any`. This
/// takes the value out, or answers `nil` for a missing one.
func unwrapped(_ value: Any?) -> Any? {
    guard let value = value else { return nil }
    let mirror = Mirror(reflecting: value)
    guard mirror.displayStyle == .optional else { return value }
    return mirror.children.first.flatMap { unwrapped($0.value) }
}

/// Entries of a dictionary-like value, `nil` when it is not one. Keys that are not text are left out.
func dictionaryEntries(_ value: Any) -> [(String, Any?)]? {
    if let dictionary = value as? [String: Any?] {
        return dictionary.map { ($0.key, $0.value) }
    }
    guard let dictionary = value as? NSDictionary else { return nil }
    return dictionary.compactMap { key, item in (key as? String).map { ($0, item) } }
}

/// Items of an array-like value, `nil` when it is not one. Text is not an array here.
func arrayItems(_ value: Any) -> [Any?]? {
    guard !(value is String) else { return nil }
    if let array = value as? [Any?] {
        return array
    }
    return (value as? NSArray).map { $0.map { $0 } }
}

enum NumberText {
    /// Integral doubles below this convert through `Int64` without overflow.
    private static let integralLimit = 9.0e18

    /// A finite number as text, `1` rather than `1.0`, `1.5` as `1.5`. `nil` for NaN and infinities.
    static func of(_ number: NSNumber) -> String? {
        let double = number.doubleValue
        guard double.isFinite else { return nil }
        if isIntegerType(number) {
            return number.stringValue
        }
        if double == double.rounded(), abs(double) < integralLimit {
            return String(Int64(double))
        }
        return "\(double)"
    }

    private static func isIntegerType(_ number: NSNumber) -> Bool {
        let integerTypes: Set<String> = ["c", "C", "s", "S", "i", "I", "l", "L", "q", "Q"]
        return integerTypes.contains(String(cString: number.objCType))
    }
}

enum DateMillis {
    /// Milliseconds since 1970, truncated as Amplitude does. `nil` for a date too far to represent.
    static func of(_ date: Date) -> Int64? {
        let millis = date.timeIntervalSince1970 * 1000
        guard millis.isFinite, abs(millis) < 9.0e18 else { return nil }
        return Int64(millis)
    }
}
