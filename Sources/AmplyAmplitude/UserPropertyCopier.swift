import Foundation

/// Copies the user properties of a `$identify` into Amply's custom properties.
///
/// | operation                                          | Amply                                   |
/// |----------------------------------------------------|-----------------------------------------|
/// | `$set`                                             | scalar → `setCustomProperties`, list → string set |
/// | `$unset`                                           | `removeCustomProperty`                  |
/// | `$append`, `$prepend`, `$preInsert`, `$postInsert` | `addToCustomPropertySet`                |
/// | `$remove`                                          | `removeFromCustomPropertySet`           |
/// | `$setOnce`, `$add`, `$clearAll`                    | nothing                                 |
///
/// A string set has no order, so the inserts at either end are all an add. `$clearAll` would wipe
/// what Amply owns.
struct UserPropertyCopier {
    private struct Selection {
        /// Whether this key goes along with this value, asked only with a value that can be copied.
        let allows: (String, Any) -> Bool
        /// Asked before the value is known, so a note never names a key the host did not ask for.
        let mayCopy: (String) -> Bool
    }

    private static let setMutations: [(operation: String, isAdd: Bool)] = [
        ("$append", true), ("$prepend", true), ("$preInsert", true), ("$postInsert", true), ("$remove", false)
    ]

    private let selection: Selection
    private let log: PluginLog

    init(_ userProperties: UserProperties, log: PluginLog) {
        self.selection = Self.selection(for: userProperties, log: log)
        self.log = log
    }

    func copy(_ userProperties: [String: Any?]?, to sink: AmplySink) {
        guard let userProperties = userProperties else { return }
        copySet(Self.entries(userProperties["$set"] ?? nil), to: sink)
        let unset = Self.entries(userProperties["$unset"] ?? nil)
            .filter { UserPropertyValues.isKey($0.0) && selection.allows($0.0, unwrapped($0.1) ?? NSNull()) }
        unset.forEach { sink.removeCustomProperty(key: $0.0) }
        for (operation, isAdd) in Self.setMutations {
            let copied = copyable(Self.entries(userProperties[operation] ?? nil), operation: operation, UserPropertyValues.setOperand)
            for (key, values) in copied {
                if isAdd {
                    sink.addToCustomPropertySet(key: key, values: values)
                } else {
                    sink.removeFromCustomPropertySet(key: key, values: values)
                }
            }
        }
    }

    private func copySet(_ entries: [(String, Any?)], to sink: AmplySink) {
        let scalars = copyable(entries.filter { !UserPropertyValues.isList($0.1) }, operation: "$set", UserPropertyValues.scalar)
        let lists = copyable(entries.filter { UserPropertyValues.isList($0.1) }, operation: "$set", UserPropertyValues.setItems)
        if !scalars.isEmpty {
            sink.setCustomProperties(Dictionary(scalars, uniquingKeysWith: { _, last in last }))
        }
        lists.forEach { sink.setCustomPropertySet(key: $0.0, values: $0.1) }
    }

    /// The entries that may cross, each value already in the form it crosses in.
    private func copyable<T>(_ entries: [(String, Any?)], operation: String, _ toValue: (Any?) -> T?) -> [(String, T)] {
        entries.compactMap { key, raw in
            guard UserPropertyValues.isKey(key) else { return nil }
            guard let value = toValue(raw) else {
                noteSkipped(key, raw, operation: operation)
                return nil
            }
            return selection.allows(key, value) ? (key, value) : nil
        }
    }

    private func noteSkipped(_ key: String, _ raw: Any?, operation: String) {
        let isList = UserPropertyValues.isList(raw)
        guard isList || operation != "$set", selection.mayCopy(key) else { return }
        let reason = isList ? "every list item must be text or a number" : "value must be text, a number or a list of them"
        log.note("skipped \(operation) \(key): \(reason)")
    }

    /// Sorted by key, so Amply sees the same order for the same identify.
    private static func entries(_ operand: Any?) -> [(String, Any?)] {
        guard let value = unwrapped(operand), let entries = dictionaryEntries(value) else { return [] }
        return entries.sorted { $0.0 < $1.0 }
    }

    private static func selection(for userProperties: UserProperties, log: PluginLog) -> Selection {
        switch userProperties {
        case .none:
            return Selection(allows: { _, _ in false }, mayCopy: { _ in false })
        case .keys(let keys):
            return Selection(allows: { key, _ in keys.contains(key) }, mayCopy: { keys.contains($0) })
        case .lists(let lists):
            return Selection(allows: { key, _ in lists.allows(key) }, mayCopy: { lists.allows($0) })
        case .matching(let predicate):
            let allows: (String, Any) -> Bool = { key, value in
                do {
                    return try predicate(key, value)
                } catch {
                    log.warnOnce("user-properties", "userProperties threw, keys it failed on are not copied")
                    return false
                }
            }
            // A predicate cannot answer without the value, and it never sees one that cannot be copied.
            return Selection(allows: allows, mayCopy: { _ in true })
        }
    }
}
