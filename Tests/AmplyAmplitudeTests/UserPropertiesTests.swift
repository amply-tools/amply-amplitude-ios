import XCTest
@testable import AmplyAmplitude

final class UserPropertiesTests: XCTestCase {
    private let everything = AmplyAmplitudeOptions(userProperties: .lists(NameLists()), debug: true)

    func testNothingIsCopiedByDefault() {
        let harness = Harness()

        harness.identify(["$set": ["plan": "pro"]])

        XCTAssertTrue(harness.sink.calls.isEmpty)
    }

    func testSetCopiesScalarsInOneCall() {
        let harness = Harness(everything)

        harness.identify(["$set": ["plan": "pro", "age": 30, "vip": true]])

        guard case let .setProperties(properties)? = harness.sink.calls.first else {
            return XCTFail("expected setCustomProperties, got \(harness.sink.summary)")
        }
        XCTAssertEqual(harness.sink.calls.count, 1)
        XCTAssertEqual(properties["plan"] as? String, "pro")
        XCTAssertEqual(properties["age"] as? Int, 30)
        XCTAssertEqual(properties["vip"] as? Bool, true)
    }

    func testSetListBecomesAStringSet() {
        let harness = Harness(everything)

        harness.identify(["$set": ["tags": ["a", 1, 2.5] as [Any]]])

        XCTAssertEqual(harness.sink.summary, ["setSet tags [\"a\", \"1\", \"2.5\"]"])
    }

    func testListWithAnythingElseIsNotCopiedAndNoted() {
        let harness = Harness(everything)

        harness.identify(["$set": ["tags": ["a", true] as [Any]]])

        XCTAssertTrue(harness.sink.calls.isEmpty)
        XCTAssertEqual(harness.log.notes.first, "[Amply] skipped $set tags: every list item must be text or a number")
    }

    func testUnsetRemoves() {
        let harness = Harness(everything)

        harness.identify(["$unset": ["plan": "-"]])

        XCTAssertEqual(harness.sink.summary, ["remove plan"])
    }

    func testListOperationsAddOrRemoveFromTheSet() {
        let harness = Harness(everything)

        harness.identify([
            "$append": ["a": "x"],
            "$prepend": ["b": ["y", 2] as [Any]],
            "$preInsert": ["c": "z"],
            "$postInsert": ["d": 3],
            "$remove": ["e": ["w"]]
        ])

        XCTAssertEqual(harness.sink.summary, [
            "add a [\"x\"]",
            "add b [\"y\", \"2\"]",
            "add c [\"z\"]",
            "add d [\"3\"]",
            "removeFromSet e [\"w\"]"
        ])
    }

    func testSetOnceAddAndClearAllAreIgnored() {
        let harness = Harness(everything)

        harness.identify(["$setOnce": ["a": "x"], "$add": ["n": 1], "$clearAll": "-"])

        XCTAssertTrue(harness.sink.calls.isEmpty)
    }

    func testLimits() {
        let harness = Harness(everything)
        let longKey = String(repeating: "k", count: 33)
        let longText = String(repeating: "v", count: 256)

        harness.identify(["$set": [
            longKey: "x",
            " ": "x",
            "text255": String(repeating: "v", count: 255),
            "text256": longText,
            "nan": Double.nan,
            "inf": -Double.infinity,
            "null": NSNull(),
            "dict": ["a": 1],
            "date": Date()
        ]])

        guard case let .setProperties(properties)? = harness.sink.calls.first else {
            return XCTFail("expected setCustomProperties, got \(harness.sink.summary)")
        }
        XCTAssertEqual(properties.keys.sorted(), ["text255"])
    }

    func testKeysSelection() {
        let harness = Harness(AmplyAmplitudeOptions(userProperties: .keys(["plan"])))

        harness.identify(["$set": ["plan": "pro", "email": "a@b.c"], "$unset": ["email": "-"]])

        XCTAssertEqual(harness.sink.summary, ["set [\"plan\"]"])
    }

    func testListsSelectionWithPatterns() {
        let lists = NameLists(includePatterns: [regex("^plan")], exclude: ["plan_secret"])
        let harness = Harness(AmplyAmplitudeOptions(userProperties: .lists(lists)))

        harness.identify(["$set": ["plan": "pro", "plan_tier": "gold", "plan_secret": "x", "email": "a@b.c"]])

        XCTAssertEqual(harness.sink.summary, ["set [\"plan\", \"plan_tier\"]"])
    }

    func testMatchingSeesConvertedValues() {
        var seen: [String: Any] = [:]
        let options = AmplyAmplitudeOptions(userProperties: .matching { key, value in
            seen[key] = value
            return key != "email"
        })
        let harness = Harness(options)

        harness.identify(["$set": ["tags": [1, "a"] as [Any], "email": "a@b.c"]])

        XCTAssertEqual(seen["tags"] as? [String], ["1", "a"])
        XCTAssertEqual(harness.sink.summary, ["setSet tags [\"1\", \"a\"]"])
    }

    func testThrowingMatchingSkipsTheKeyAndWarnsOnce() {
        let harness = Harness(AmplyAmplitudeOptions(userProperties: .matching { key, _ in
            if key == "bad" { throw TestError() }
            return true
        }))

        harness.identify(["$set": ["bad": 1, "good": 2]])
        harness.identify(["$set": ["bad": 1]])

        XCTAssertEqual(harness.sink.summary, ["set [\"good\"]"])
        XCTAssertEqual(harness.log.warnings, ["[Amply] userProperties threw, keys it failed on are not copied"])
    }

    func testNoteNeverNamesAKeyTheHostDidNotAskFor() {
        let harness = Harness(AmplyAmplitudeOptions(userProperties: .keys(["plan"]), debug: true))

        harness.identify(["$set": ["other": ["a", NSNull()] as [Any]]])

        XCTAssertTrue(harness.log.notes.allSatisfy { !$0.contains("other") })
    }

    func testUserPropertiesOnPlainEventsAreNotCopied() {
        let harness = Harness(everything)

        harness.core.handle(IncomingEvent(
            eventType: "Purchase",
            eventProperties: [:],
            userProperties: ["$set": ["plan": "pro"]],
            userId: nil,
            timestamp: nil
        ))

        XCTAssertEqual(harness.sink.summary, ["track Purchase"])
    }
}
