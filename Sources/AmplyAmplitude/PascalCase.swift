import Foundation

/// `"plan selected"`, `"plan_selected"`, `"plan-selected"` → `"PlanSelected"`. For apps that sent
/// PascalCase names to Amply before moving to the plugin:
/// `transform: { ForwardedEvent(name: pascalCaseEventName($0.eventType), properties: $0.eventProperties) }`.
public func pascalCaseEventName(_ name: String) -> String {
    name
        .components(separatedBy: wordSeparators)
        .filter { !$0.isEmpty }
        .map { $0.prefix(1).uppercased() + $0.dropFirst() }
        .joined()
}

private let wordSeparators = CharacterSet.whitespacesAndNewlines
    .union(CharacterSet(charactersIn: "_-."))
