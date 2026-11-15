import AmplitudeSwift
import AmplySDK
import Foundation

/// Every call the plugin makes into Amply. Tests stand a recorder in for it.
protocol AmplySink: AnyObject {
    func trackForwarded(source: String, eventName: String, properties: [String: Any], forwardArraysAsSets: Bool)
    func setUserId(_ userId: String?)
    func setCustomProperties(_ properties: [String: Any])
    func setCustomPropertySet(key: String, values: [String])
    func addToCustomPropertySet(key: String, values: [String])
    func removeFromCustomPropertySet(key: String, values: [String])
    func removeCustomProperty(key: String)
}

/// What the plugin reads from Amplitude when an event arrives.
protocol AmplitudeState: AnyObject {
    var currentUserId: String? { get }
    var isOptedOut: Bool { get }
}

final class AmplyFacadeSink: AmplySink {
    private let amply: Amply

    init(amply: Amply) {
        self.amply = amply
    }

    /// The four-argument form only when asked for, so an app that never turns the option on keeps
    /// calling exactly what it called before the option existed.
    func trackForwarded(source: String, eventName: String, properties: [String: Any], forwardArraysAsSets: Bool) {
        if forwardArraysAsSets {
            amply.trackForwarded(source: source, eventName: eventName, properties: properties, forwardArraysAsSets: true)
        } else {
            amply.trackForwarded(source: source, eventName: eventName, properties: properties)
        }
    }

    func setUserId(_ userId: String?) {
        amply.setUserId(userId: userId)
    }

    func setCustomProperties(_ properties: [String: Any]) {
        amply.setCustomProperties(properties: properties)
    }

    func setCustomPropertySet(key: String, values: [String]) {
        amply.setCustomProperty(key: key, value: values)
    }

    func addToCustomPropertySet(key: String, values: [String]) {
        amply.addToCustomPropertySet(key: key, values: values)
    }

    func removeFromCustomPropertySet(key: String, values: [String]) {
        amply.removeFromCustomPropertySet(key: key, values: values)
    }

    func removeCustomProperty(key: String) {
        amply.removeCustomProperty(key: key)
    }
}

/// Held weakly, like Amplitude holds itself for its plugins. Before `setup` nothing has arrived
/// yet, so the defaults are never what decides an event.
final class LiveAmplitudeState: AmplitudeState {
    weak var amplitude: Amplitude?

    var currentUserId: String? { amplitude?.getUserId() }
    var isOptedOut: Bool { amplitude?.configuration.optOut ?? false }
}
