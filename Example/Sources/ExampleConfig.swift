import Foundation

/// Amply's keys and endpoints: `AmplyConfig.plist` in the bundle when present, otherwise
/// placeholders against an address nothing listens on, so the example never sends placeholder
/// keys to a real backend.
struct ExampleConfig {
    static let unreachable = "http://127.0.0.1:9"

    let appId: String
    let apiKeyPublic: String
    let apiKeySecret: String
    let configBaseUrl: String?
    let backendBaseUrl: String?
    let isFromFile: Bool

    static func load(bundle: Bundle = .main) -> ExampleConfig {
        guard let values = readPlist(bundle: bundle) else {
            return ExampleConfig(
                appId: "tools.amply.samples.amplitude",
                apiKeyPublic: "YOUR_API_KEY_PUBLIC",
                apiKeySecret: "YOUR_API_KEY_SECRET",
                configBaseUrl: unreachable,
                backendBaseUrl: unreachable,
                isFromFile: false
            )
        }
        return ExampleConfig(
            appId: values["appId"].flatMap(nonEmpty) ?? "tools.amply.samples.amplitude",
            apiKeyPublic: values["apiKeyPublic"] ?? "",
            apiKeySecret: values["apiKeySecret"] ?? "",
            configBaseUrl: values["configBaseUrl"].flatMap(nonEmpty),
            backendBaseUrl: values["backendBaseUrl"].flatMap(nonEmpty),
            isFromFile: true
        )
    }

    private static func readPlist(bundle: Bundle) -> [String: String]? {
        guard let url = bundle.url(forResource: "AmplyConfig", withExtension: "plist"),
              let data = try? Data(contentsOf: url),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else { return nil }
        return plist.compactMapValues { $0 as? String }
    }

    private static func nonEmpty(_ value: String) -> String? {
        value.isEmpty ? nil : value
    }
}
