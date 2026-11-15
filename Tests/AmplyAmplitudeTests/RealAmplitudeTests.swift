import AmplitudeSwift
import XCTest
@testable import AmplyAmplitude

/// Drives a real `Amplitude` through `add(plugin:)`, so the plugin's overrides are proven to be the
/// ones Amplitude calls. Offline, with an unreachable server, so nothing is uploaded.
final class RealAmplitudeTests: XCTestCase {
    private var sink: RecordingSink!
    private var amplitude: Amplitude!

    override func setUp() {
        super.setUp()
        sink = RecordingSink()
        amplitude = Self.makeAmplitude()
    }

    override func tearDown() {
        amplitude = nil
        sink = nil
        super.tearDown()
    }

    private static func makeAmplitude() -> Amplitude {
        Amplitude(configuration: Configuration(
            apiKey: "test-api-key",
            flushQueueSize: 1_000,
            instanceName: "amply-plugin-test-\(UUID().uuidString)",
            serverUrl: "http://127.0.0.1:9",
            autocapture: [],
            offline: true
        ))
    }

    private func addPlugin(_ options: AmplyAmplitudeOptions = AmplyAmplitudeOptions()) {
        amplitude.add(plugin: AmplyAmplitudePlugin(sink: sink, options: options))
    }

    /// Amplitude hands events to destinations on its own queue.
    private func waitUntil(_ condition: @escaping () -> Bool, file: StaticString = #filePath, line: UInt = #line) {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in condition() }, object: nil)
        if XCTWaiter.wait(for: [expectation], timeout: 5) != .completed {
            XCTFail("timed out, the sink saw \(sink.summary)", file: file, line: line)
        }
    }

    func testTrackedEventReachesTheSink() {
        addPlugin()

        amplitude.track(eventType: "Plan Selected", eventProperties: ["plan": "pro", "price": 9.99, "tags": ["a", "b"]])

        waitUntil { !self.sink.tracked.isEmpty }
        let event = sink.tracked.first
        XCTAssertEqual(event?.name, "Plan Selected")
        XCTAssertEqual(event?.properties["plan"] as? String, "pro")
        XCTAssertEqual(event?.properties["price"] as? Double, 9.99)
        XCTAssertEqual(event?.properties["tags"] as? [String], ["a", "b"])
    }

    func testEventsArriveInOrderAndExcludedOnesStayOut() {
        addPlugin(AmplyAmplitudeOptions(events: NameLists(excludePatterns: [regex("^debug_")])))

        amplitude.track(eventType: "First")
        amplitude.track(eventType: "debug_noise")
        amplitude.track(eventType: "Second")

        waitUntil { self.sink.tracked.count >= 2 }
        XCTAssertEqual(sink.tracked.map(\.name), ["First", "Second"])
    }

    func testUserIdFollowsAmplitude() {
        addPlugin()

        amplitude.setUserId(userId: "user-A")
        amplitude.track(eventType: "Logged In")

        waitUntil { !self.sink.tracked.isEmpty }
        XCTAssertEqual(sink.summary, ["setUserId user-A", "track Logged In"])
    }

    func testResetThenSameUserIsDeliveredAgain() {
        addPlugin()
        amplitude.setUserId(userId: "user-A")
        amplitude.track(eventType: "A")
        waitUntil { self.sink.tracked.count == 1 }

        amplitude.reset()
        amplitude.setUserId(userId: "user-A")
        amplitude.track(eventType: "B")

        waitUntil { self.sink.tracked.count == 2 }
        XCTAssertEqual(sink.summary, ["setUserId user-A", "track A", "setUserId user-A", "track B"])
    }

    func testIdentifyCopiesUserPropertiesAndIsNotAnEvent() {
        addPlugin(AmplyAmplitudeOptions(userProperties: .keys(["plan"])))

        amplitude.identify(identify: Identify().set(property: "plan", value: "pro").set(property: "email", value: "a@b.c"))
        amplitude.track(eventType: "After")

        waitUntil { !self.sink.tracked.isEmpty }
        XCTAssertEqual(sink.summary, ["set [\"plan\"]", "track After"])
    }

    func testGroupIdentifyArrivesThroughTrackAndIsNotForwarded() {
        addPlugin()

        amplitude.groupIdentify(groupType: "org", groupName: "acme", groupProperties: ["seats": 5])
        amplitude.track(eventType: "After")

        waitUntil { !self.sink.tracked.isEmpty }
        XCTAssertEqual(sink.tracked.map(\.name), ["After"])
    }

    func testRevenueIsForwardedAsAnEvent() {
        addPlugin()
        let revenue = Revenue()
        revenue.price = 4.99
        revenue.productId = "pro"

        amplitude.revenue(revenue: revenue)

        waitUntil { !self.sink.tracked.isEmpty }
        XCTAssertEqual(sink.tracked.first?.name, "revenue_amount")
    }

    func testOptOutStopsForwarding() {
        addPlugin()
        amplitude.configuration.optOut = true

        amplitude.track(eventType: "Hidden")
        amplitude.configuration.optOut = false
        amplitude.track(eventType: "Visible")

        waitUntil { !self.sink.tracked.isEmpty }
        XCTAssertEqual(sink.tracked.map(\.name), ["Visible"])
    }

    func testTrackReturnsTheEventUntouched() {
        let plugin = AmplyAmplitudePlugin(sink: sink, options: AmplyAmplitudeOptions(
            transform: { _ in ForwardedEvent(name: "Renamed", properties: [:]) }
        ))
        let event = BaseEvent(eventType: "Original")
        event.eventProperties = ["a": 1]

        let returned = plugin.track(event: event)

        XCTAssertTrue(returned === event)
        XCTAssertEqual(returned?.eventType, "Original")
        XCTAssertEqual(returned?.eventProperties?["a"] as? Int, 1)
    }
}
