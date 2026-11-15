import AmplitudeSwift
import AmplySDK
import Foundation

/// An Amplitude destination that sends what the app already tracks into Amply, on the device:
///
/// ```swift
/// amplitude.add(plugin: AmplyAmplitudePlugin(amply: amply))
/// ```
///
/// Add it once per Amplitude instance, after creating `Amply`. Events reach Amply in the order
/// Amplitude processes them. The plugin never changes or drops an event on Amplitude's side, and
/// nothing it does can fail Amplitude: it always hands the event back as it came.
///
/// To log out, call `amplitude.reset()` and then `amply.setUserId(userId: nil)`, so Amply does not
/// keep the old id when the app closes before its next event.
public final class AmplyAmplitudePlugin: DestinationPlugin {
    private let core: ForwardingCore
    private let state: LiveAmplitudeState

    public convenience init(amply: Amply, options: AmplyAmplitudeOptions = AmplyAmplitudeOptions()) {
        self.init(sink: AmplyFacadeSink(amply: amply), options: options)
    }

    init(sink: AmplySink, options: AmplyAmplitudeOptions, log: PluginLog? = nil) {
        let state = LiveAmplitudeState()
        self.state = state
        self.core = ForwardingCore(
            sink: sink,
            state: state,
            options: options,
            log: log ?? PluginLog(isDebug: options.debug)
        )
        super.init()
    }

    public override func setup(amplitude: Amplitude) {
        super.setup(amplitude: amplitude)
        state.amplitude = amplitude
    }

    public override func track(event: BaseEvent) -> BaseEvent? {
        core.handle(Self.incoming(event))
        return event
    }

    public override func identify(event: IdentifyEvent) -> IdentifyEvent? {
        core.handle(Self.incoming(event))
        return event
    }

    /// Revenue is an event like any other for Amply (`revenue_amount`), as it is on Amplitude's
    /// other SDKs, where it reaches destinations through `track`.
    public override func revenue(event: RevenueEvent) -> RevenueEvent? {
        core.handle(Self.incoming(event))
        return event
    }

    public override func onUserIdChanged(_ userId: String?) {
        super.onUserIdChanged(userId)
        core.userIdChanged()
    }

    private static func incoming(_ event: BaseEvent) -> IncomingEvent {
        IncomingEvent(
            eventType: event.eventType,
            eventProperties: event.eventProperties ?? [:],
            userProperties: event.userProperties,
            userId: event.userId,
            timestamp: event.timestamp,
            deviceId: event.deviceId
        )
    }
}
