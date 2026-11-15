import Foundation

/// An Amplitude event as the core reads it, detached from Amplitude's types.
struct IncomingEvent {
    let eventType: String
    let eventProperties: [String: Any?]
    let userProperties: [String: Any?]?
    let userId: String?
    let timestamp: Int64?
    var deviceId: String? = nil
}

/// The whole adapter, talking to Amply and Amplitude only through `AmplySink` and
/// `AmplitudeState`. Steps, in order:
///
/// 0. opt-out: nothing at all;
/// 1. identity (`IdentitySync`), for service events too;
/// 2. `$identify`, `$groupidentify`, `session_start`, `session_end` are not events, and
///    `$identify` copies user properties;
/// 3. the `events` / `eventProperties` lists, on names as Amplitude has them;
/// 3b. autocaptured `[Amplitude] ` events only when listed in `autocapture`, then without the prefix;
/// 4. `filter`; 5. `transform`; 6. `trackForwarded`.
final class ForwardingCore {
    static let source = "amplitude"
    static let autocapturePrefix = "[Amplitude] "
    static let serviceEvents: Set<String> = ["$identify", "$groupidentify", "session_start", "session_end"]

    private let sink: AmplySink
    private let state: AmplitudeState
    private let options: AmplyAmplitudeOptions
    private let log: PluginLog
    private let identity = IdentitySync()
    private let userPropertyCopier: UserPropertyCopier

    init(sink: AmplySink, state: AmplitudeState, options: AmplyAmplitudeOptions, log: PluginLog) {
        self.sink = sink
        self.state = state
        self.options = options
        self.log = log
        self.userPropertyCopier = UserPropertyCopier(options.userProperties, log: log)
    }

    func userIdChanged() {
        identity.userIdChanged()
    }

    func handle(_ event: IncomingEvent) {
        // Amplitude checks opt-out at `track`; a destination sees the event later.
        guard !state.isOptedOut else { return }
        syncIdentity(event)
        if Self.serviceEvents.contains(event.eventType) {
            if event.eventType == "$identify" {
                userPropertyCopier.copy(event.userProperties, to: sink)
            }
            log.note("skipped \(event.eventType): Amplitude service event")
            return
        }
        guard let outgoing = outgoing(event) else { return }
        sink.trackForwarded(
            source: Self.source,
            eventName: outgoing.name,
            properties: outgoing.properties,
            forwardArraysAsSets: options.forwardArraysAsSets
        )
        log.note("forwarded \(outgoing.name) with \(outgoing.properties.keys.sorted())")
    }

    private func syncIdentity(_ event: IncomingEvent) {
        guard options.syncUserId else { return }
        switch identity.reconcile(
            eventUserId: event.userId,
            currentUserId: state.currentUserId,
            eventDeviceId: event.deviceId
        ) {
        case .keep:
            break
        case .mismatch:
            if options.debug {
                log.warnOnce(
                    "user-id-mismatch",
                    "an event's userId differs from Amplitude's current user id, Amply's id stays as it is for it. "
                        + "If the app sets userId per event, pass syncUserId: false and call Amply.setUserId itself"
                )
            }
        case .deliver(let userId):
            sink.setUserId(userId)
        }
    }

    /// Steps 3–5. `nil`: the event stays out of Amply.
    private func outgoing(_ event: IncomingEvent) -> (name: String, properties: [String: Any])? {
        guard options.events?.allows(event.eventType) ?? true else {
            log.note("skipped \(event.eventType): events list")
            return nil
        }
        let listed = options.eventProperties.map { lists in event.eventProperties.filter { lists.allows($0.key) } }
            ?? event.eventProperties
        guard let admitted = admitAutocaptured(event.eventType, listed) else {
            log.note("skipped \(event.eventType): not listed in autocapture")
            return nil
        }
        guard options.filter != nil || options.transform != nil else {
            return (admitted.name, ForwardedValues.properties(admitted.properties))
        }
        let copy = AmplitudeEvent(
            eventType: admitted.name,
            eventProperties: PlainCopy.dictionary(admitted.properties),
            userProperties: PlainCopy.dictionary(event.userProperties),
            userId: event.userId,
            timestamp: event.timestamp
        )
        guard passesFilter(copy) else {
            log.note("skipped \(event.eventType): filter")
            return nil
        }
        guard let transformed = applyTransform(copy) else {
            log.note("skipped \(event.eventType): transform")
            return nil
        }
        return transformed
    }

    /// Step 3b. Amplitude's own events stay out unless asked for, and lose their prefix in the
    /// name and the keys. A key that collides after stripping keeps the autocaptured value.
    private func admitAutocaptured(_ name: String, _ properties: [String: Any?]) -> (name: String, properties: [String: Any?])? {
        let prefix = Self.autocapturePrefix
        guard name.hasPrefix(prefix) else { return (name, properties) }
        guard options.autocapture.contains(name) else { return nil }
        var stripped = properties.filter { !$0.key.hasPrefix(prefix) }
        for (key, value) in properties where key.hasPrefix(prefix) {
            stripped[String(key.dropFirst(prefix.count))] = value
        }
        return (String(name.dropFirst(prefix.count)), stripped)
    }

    /// Step 4: only a real `true` lets an event through.
    private func passesFilter(_ event: AmplitudeEvent) -> Bool {
        guard let filter = options.filter else { return true }
        do {
            return try filter(event)
        } catch {
            log.warnOnce("filter", "filter threw, events it failed on are not forwarded")
            return false
        }
    }

    /// Step 5: a transform that fails must not let the raw event through.
    private func applyTransform(_ event: AmplitudeEvent) -> (name: String, properties: [String: Any])? {
        guard let transform = options.transform else {
            return (event.eventType, ForwardedValues.properties(event.eventProperties.mapValues { $0 }))
        }
        do {
            guard let result = try transform(event) else { return nil }
            return (result.name, ForwardedValues.properties(result.properties.mapValues { $0 }))
        } catch {
            log.warnOnce("transform", "transform threw, events it failed on are not forwarded")
            return nil
        }
    }
}
