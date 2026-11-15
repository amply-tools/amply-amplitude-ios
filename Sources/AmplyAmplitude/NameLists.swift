import Foundation

/// "Only these" and "everything but these", for event names, property keys and user property keys.
///
/// With neither `include` nor `includePatterns`, every name is included; with either, only the
/// names they match (so an empty `include` lets nothing through). `exclude` and `excludePatterns`
/// win over both. A pattern matches when it is found anywhere in the name; anchor it with `^` and
/// `$` to match the whole name.
public struct NameLists {
    public let include: Set<String>?
    public let includePatterns: [NSRegularExpression]?
    public let exclude: Set<String>
    public let excludePatterns: [NSRegularExpression]

    public init(
        include: Set<String>? = nil,
        includePatterns: [NSRegularExpression]? = nil,
        exclude: Set<String> = [],
        excludePatterns: [NSRegularExpression] = []
    ) {
        self.include = include
        self.includePatterns = includePatterns
        self.exclude = exclude
        self.excludePatterns = excludePatterns
    }

    func allows(_ name: String) -> Bool {
        if include != nil || includePatterns != nil {
            let isIncluded = include?.contains(name) == true
                || includePatterns?.contains { Self.matches($0, name) } == true
            guard isIncluded else { return false }
        }
        let isExcluded = exclude.contains(name) || excludePatterns.contains { Self.matches($0, name) }
        return !isExcluded
    }

    private static func matches(_ pattern: NSRegularExpression, _ name: String) -> Bool {
        let range = NSRange(name.startIndex..<name.endIndex, in: name)
        return pattern.firstMatch(in: name, options: [], range: range) != nil
    }
}
