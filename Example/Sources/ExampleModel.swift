import AmplitudeSwift
import AmplyAmplitude
import AmplySDK
import Foundation

/// One Amply, one Amplitude, the plugin between them, and what reached Amply.
final class ExampleModel: ObservableObject {
    struct RecentEvent: Identifiable {
        let id: Int
        let name: String
        let details: String
    }

    @Published private(set) var recentEvents: [RecentEvent] = []
    @Published private(set) var status = "starting"

    let config = ExampleConfig.load()
    let amply: Amply
    let amplitude: Amplitude

    private static let refreshDelay: TimeInterval = 1.5
    private static let recentLimit: Int32 = 30

    init() {
        amply = Amply(config: AmplyConfig(
            appId: config.appId,
            apiKeyPublic: config.apiKeyPublic,
            apiKeySecret: config.apiKeySecret,
            defaultConfig: nil,
            configBaseUrl: config.configBaseUrl,
            backendBaseUrl: config.backendBaseUrl
        ))
        amplitude = Amplitude(configuration: Configuration(
            apiKey: "example-amplitude-key",
            serverUrl: ExampleConfig.unreachable
        ))
        let noise = (try? NSRegularExpression(pattern: "^debug_")).map { [$0] } ?? []
        amplitude.add(plugin: AmplyAmplitudePlugin(amply: amply, options: AmplyAmplitudeOptions(
            events: NameLists(excludePatterns: noise),
            userProperties: .keys(["plan"]),
            forwardArraysAsSets: true,
            debug: true
        )))
        status = config.isFromFile ? "Amply keys from AmplyConfig.plist" : "placeholder keys, nothing leaves the device"
    }

    func trackPlanSelected() {
        amplitude.track(eventType: "Plan Selected", eventProperties: ["plan": "pro", "price": 9.99, "tags": ["a", "b"]])
        scheduleRefresh()
    }

    func trackDebugNoise() {
        amplitude.track(eventType: "debug_noise", eventProperties: ["tap": 1])
        scheduleRefresh()
    }

    func identifyPlan() {
        amplitude.identify(identify: Identify().set(property: "plan", value: "pro"))
        scheduleRefresh()
    }

    func setUserA() {
        amplitude.setUserId(userId: "user-A")
        scheduleRefresh()
    }

    /// The logout recipe: Amplitude first, then Amply, so Amply does not keep the old id when the
    /// app closes before its next event.
    func reset() {
        amplitude.reset()
        amply.setUserId(userId: nil)
        scheduleRefresh()
    }

    /// What `-autorun` does: the same taps a person would make, then one line in the log that an
    /// end-to-end check can wait for.
    func autorun() {
        setUserA()
        trackPlanSelected()
        trackDebugNoise()
        identifyPlan()
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.refreshDelay * 2) { [weak self] in
            self?.refresh { names in
                NSLog("[AmplyExample] autorun done, recent events: %@", names.joined(separator: ", "))
            }
        }
    }

    func refresh(completion: (([String]) -> Void)? = nil) {
        amply.getRecentEvents(limit: Self.recentLimit) { [weak self] events, error in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if let error = error {
                    self.status = "getRecentEvents failed: \(error.localizedDescription)"
                    return
                }
                let mapped = (events ?? []).enumerated().map { index, event in
                    RecentEvent(id: index, name: event.name, details: Self.describe(event))
                }
                self.recentEvents = mapped
                completion?(mapped.map(\.name))
            }
        }
    }

    private func scheduleRefresh() {
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.refreshDelay) { [weak self] in
            self?.refresh()
        }
    }

    private static func describe(_ event: EventInterface) -> String {
        let properties = event.properties
            .sorted { $0.key < $1.key }
            .map { "\($0.key)=\($0.value)" }
            .joined(separator: " ")
        return "\(event.type.name.lowercased()) \(properties)"
    }
}
