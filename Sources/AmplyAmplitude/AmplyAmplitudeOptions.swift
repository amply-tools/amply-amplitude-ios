import Foundation

/// What `AmplyAmplitudePlugin` forwards to Amply and how. Every option has a default, so
/// `AmplyAmplitudeOptions()` forwards every event the app tracks, with its properties, and follows
/// Amplitude's user id.
public struct AmplyAmplitudeOptions {
    /// Which events go to Amply, by name as Amplitude has it. `nil`: all of them.
    public let events: NameLists?
    /// Which event properties go along, by key as Amplitude has it. `nil`: all of them.
    public let eventProperties: NameLists?
    /// Whether an event goes to Amply, asked after the lists. Only `true` lets it through; an
    /// error thrown here drops the event.
    public let filter: ((AmplitudeEvent) throws -> Bool)?
    /// Renames or cleans an event. `nil` from it drops the event, and so does an error.
    public let transform: ((AmplitudeEvent) throws -> ForwardedEvent?)?
    /// Amplitude's own autocaptured events to forward, by their full name, e.g.
    /// `"[Amplitude] Screen Viewed"`. They arrive without the `[Amplitude] ` prefix. None by default.
    public let autocapture: Set<String>
    /// Follow Amplitude's user id with `Amply.setUserId`. On by default.
    public let syncUserId: Bool
    /// Which of Amplitude's user properties to copy into Amply's custom properties. None by default.
    public let userProperties: UserProperties
    /// Forward list properties as string sets (numbers as text, `1` not `1.0`), so campaigns can
    /// ask whether a list contains a value. Off by default: a list arrives as one `"a,b,c"` text.
    public let forwardArraysAsSets: Bool
    /// Log what was skipped and why, prefixed `[Amply]`.
    public let debug: Bool

    public init(
        events: NameLists? = nil,
        eventProperties: NameLists? = nil,
        filter: ((AmplitudeEvent) throws -> Bool)? = nil,
        transform: ((AmplitudeEvent) throws -> ForwardedEvent?)? = nil,
        autocapture: Set<String> = [],
        syncUserId: Bool = true,
        userProperties: UserProperties = .none,
        forwardArraysAsSets: Bool = false,
        debug: Bool = false
    ) {
        self.events = events
        self.eventProperties = eventProperties
        self.filter = filter
        self.transform = transform
        self.autocapture = autocapture
        self.syncUserId = syncUserId
        self.userProperties = userProperties
        self.forwardArraysAsSets = forwardArraysAsSets
        self.debug = debug
    }
}

/// Which of Amplitude's user properties become Amply custom properties.
public enum UserProperties {
    /// Copy none. The default.
    case none
    /// Copy exactly these keys.
    case keys(Set<String>)
    /// Copy the keys these lists let through. `NameLists()` copies every key.
    case lists(NameLists)
    /// Copy a key when this returns `true`. It sees the value as it would be copied: text, a
    /// number or a boolean, or `[String]` for a list. An error thrown here skips the key.
    case matching((String, Any) throws -> Bool)
}

/// What `transform` returns: the event as it should reach Amply.
public struct ForwardedEvent {
    public let name: String
    public let properties: [String: Any]

    public init(name: String, properties: [String: Any] = [:]) {
        self.name = name
        self.properties = properties
    }
}
