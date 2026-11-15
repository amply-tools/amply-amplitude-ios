import XCTest
@testable import AmplyAmplitude

final class PipelineTests: XCTestCase {
    func testForwardsEventWithNameAndPropertiesUnderAmplitudeSource() {
        let harness = Harness()

        harness.track("Plan Selected", ["plan": "pro", "price": 9.99])

        XCTAssertEqual(harness.sink.tracked.count, 1)
        XCTAssertEqual(harness.sink.tracked.first?.name, "Plan Selected")
        XCTAssertEqual(harness.sink.tracked.first?.properties["plan"] as? String, "pro")
        XCTAssertEqual(harness.sink.tracked.first?.properties["price"] as? Double, 9.99)
        XCTAssertEqual(harness.sink.tracked.first?.asSets, false)
    }

    func testForwardArraysAsSetsUsesTheSetForm() {
        let harness = Harness(AmplyAmplitudeOptions(forwardArraysAsSets: true))

        harness.track("Tagged", ["tags": ["a", "b"]])

        XCTAssertEqual(harness.sink.tracked.first?.asSets, true)
        XCTAssertEqual(harness.sink.tracked.first?.properties["tags"] as? [String], ["a", "b"])
    }

    func testOptOutStopsEventsIdentityAndUserProperties() {
        let harness = Harness(AmplyAmplitudeOptions(userProperties: .keys(["plan"])))
        harness.state.isOptedOut = true
        harness.state.currentUserId = "user-A"

        harness.track("Plan Selected")
        harness.identify(["$set": ["plan": "pro"]])

        XCTAssertTrue(harness.sink.calls.isEmpty)
    }

    func testServiceEventsAreNotForwarded() {
        let harness = Harness()

        for name in ["$identify", "$groupidentify", "session_start", "session_end"] {
            harness.track(name, ["x": 1])
        }

        XCTAssertTrue(harness.sink.tracked.isEmpty)
    }

    func testEventsIncludeListKeepsOnlyListedNames() {
        let harness = Harness(AmplyAmplitudeOptions(events: NameLists(include: ["Purchase"])))

        harness.track("Purchase")
        harness.track("Screen")

        XCTAssertEqual(harness.sink.tracked.map(\.name), ["Purchase"])
    }

    func testEventsExcludePatternDropsMatchingNames() {
        let harness = Harness(AmplyAmplitudeOptions(events: NameLists(excludePatterns: [regex("^debug_")])))

        harness.track("debug_noise")
        harness.track("Plan Selected")

        XCTAssertEqual(harness.sink.tracked.map(\.name), ["Plan Selected"])
    }

    func testEventPropertiesListPicksKeysAsAmplitudeHasThem() {
        let lists = NameLists(exclude: ["email"], excludePatterns: [regex("^internal_")])
        let harness = Harness(AmplyAmplitudeOptions(eventProperties: lists))

        harness.track("Signup", ["plan": "pro", "email": "a@b.c", "internal_id": 7])

        XCTAssertEqual(harness.sink.tracked.first?.properties.keys.sorted(), ["plan"])
    }

    func testAutocapturedEventsStayOutByDefault() {
        let harness = Harness()

        harness.track("[Amplitude] Screen Viewed", ["[Amplitude] Screen Name": "Home"])

        XCTAssertTrue(harness.sink.tracked.isEmpty)
    }

    func testListedAutocapturedEventLosesPrefixInNameAndKeys() {
        let harness = Harness(AmplyAmplitudeOptions(autocapture: ["[Amplitude] Screen Viewed"]))

        harness.track("[Amplitude] Screen Viewed", ["[Amplitude] Screen Name": "Home", "custom": 1])

        XCTAssertEqual(harness.sink.tracked.first?.name, "Screen Viewed")
        XCTAssertEqual(harness.sink.tracked.first?.properties["Screen Name"] as? String, "Home")
        XCTAssertEqual(harness.sink.tracked.first?.properties["custom"] as? Int, 1)
    }

    func testListsSeeTheNameBeforeThePrefixIsStripped() {
        let options = AmplyAmplitudeOptions(
            events: NameLists(include: ["[Amplitude] Screen Viewed"]),
            eventProperties: NameLists(include: ["[Amplitude] Screen Name"]),
            autocapture: ["[Amplitude] Screen Viewed"]
        )
        let harness = Harness(options)

        harness.track("[Amplitude] Screen Viewed", ["[Amplitude] Screen Name": "Home", "other": 1])

        XCTAssertEqual(harness.sink.tracked.first?.name, "Screen Viewed")
        XCTAssertEqual(harness.sink.tracked.first?.properties.keys.sorted(), ["Screen Name"])
    }

    func testFilterSeesAStrippedCopyAndOnlyTrueLetsThrough() {
        var seen: [AmplitudeEvent] = []
        let options = AmplyAmplitudeOptions(
            filter: { event in
                seen.append(event)
                return event.eventProperties["keep"] as? Bool == true
            },
            autocapture: ["[Amplitude] Screen Viewed"]
        )
        let harness = Harness(options)
        harness.state.currentUserId = "user-A"

        harness.track("[Amplitude] Screen Viewed", ["[Amplitude] Screen Name": "Home", "keep": true])
        harness.track("Other", ["keep": false])

        XCTAssertEqual(harness.sink.tracked.map(\.name), ["Screen Viewed"])
        XCTAssertEqual(seen.first?.eventType, "Screen Viewed")
        XCTAssertEqual(seen.first?.eventProperties["Screen Name"] as? String, "Home")
        XCTAssertEqual(seen.first?.userId, "user-A")
        XCTAssertEqual(seen.first?.timestamp, 1_700_000_000_000)
    }

    func testThrowingFilterDropsTheEventAndWarnsOnce() {
        let harness = Harness(AmplyAmplitudeOptions(filter: { _ in throw TestError() }))

        harness.track("A")
        harness.track("B")

        XCTAssertTrue(harness.sink.tracked.isEmpty)
        XCTAssertEqual(harness.log.warnings.count, 1)
        XCTAssertTrue(harness.log.warnings.first?.hasPrefix("[Amply] filter threw") == true)
    }

    func testTransformRenamesAndReplacesProperties() {
        let options = AmplyAmplitudeOptions(transform: { event in
            ForwardedEvent(name: pascalCaseEventName(event.eventType), properties: ["tier": event.eventProperties["plan"] ?? ""])
        })
        let harness = Harness(options)

        harness.track("plan selected", ["plan": "pro", "secret": "x"])

        XCTAssertEqual(harness.sink.tracked.first?.name, "PlanSelected")
        XCTAssertEqual(harness.sink.tracked.first?.properties.keys.sorted(), ["tier"])
        XCTAssertEqual(harness.sink.tracked.first?.properties["tier"] as? String, "pro")
    }

    func testTransformReturningNilDropsTheEvent() {
        let harness = Harness(AmplyAmplitudeOptions(transform: { _ in nil }))

        harness.track("A")

        XCTAssertTrue(harness.sink.tracked.isEmpty)
        XCTAssertTrue(harness.log.warnings.isEmpty)
    }

    func testThrowingTransformDropsTheEventAndWarnsOnce() {
        let harness = Harness(AmplyAmplitudeOptions(transform: { _ in throw TestError() }))

        harness.track("A")
        harness.track("B")

        XCTAssertTrue(harness.sink.tracked.isEmpty)
        XCTAssertEqual(harness.log.warnings, ["[Amply] transform threw, events it failed on are not forwarded"])
    }

    func testTransformPropertiesGoThroughValueConversion() {
        let options = AmplyAmplitudeOptions(transform: { _ in
            ForwardedEvent(name: "X", properties: ["ok": 1, "nested": ["a": 1], "nan": Double.nan])
        })
        let harness = Harness(options)

        harness.track("A")

        XCTAssertEqual(harness.sink.tracked.first?.properties.keys.sorted(), ["ok"])
    }

    func testEditsToTheCopyDoNotReachTheForwardedEvent() {
        let nested = NSMutableDictionary(dictionary: ["inner": "before"])
        var captured: AmplitudeEvent?
        let harness = Harness(AmplyAmplitudeOptions(filter: { event in
            captured = event
            return true
        }))

        harness.track("A", ["nested": nested])
        nested["inner"] = "after"

        let copied = captured?.eventProperties["nested"] as? [String: Any]
        XCTAssertEqual(copied?["inner"] as? String, "before")
    }

    func testDebugNotesSayWhatWasSkippedAndWhy() {
        let options = AmplyAmplitudeOptions(events: NameLists(exclude: ["Noise"]), debug: true)
        let harness = Harness(options)

        harness.track("Noise")
        harness.track("[Amplitude] Element Clicked")
        harness.track("session_start")

        XCTAssertEqual(harness.log.notes, [
            "[Amply] skipped Noise: events list",
            "[Amply] skipped [Amplitude] Element Clicked: not listed in autocapture",
            "[Amply] skipped session_start: Amplitude service event"
        ])
    }

    func testNoNotesWithoutDebug() {
        let harness = Harness(AmplyAmplitudeOptions(events: NameLists(exclude: ["Noise"])))

        harness.track("Noise")

        XCTAssertTrue(harness.log.lines.isEmpty)
    }
}
