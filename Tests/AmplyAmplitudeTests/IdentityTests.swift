import XCTest
@testable import AmplyAmplitude

final class IdentityTests: XCTestCase {
    func testNothingKnownAndNoUserSendsNothing() {
        let harness = Harness()

        harness.track("A")

        XCTAssertTrue(harness.sink.userIds.isEmpty)
    }

    func testNewUserIsSentBeforeTheEventOnce() {
        let harness = Harness()
        harness.state.currentUserId = "user-A"

        harness.track("A")
        harness.track("B")

        XCTAssertEqual(harness.sink.summary, ["setUserId user-A", "track A", "track B"])
    }

    func testChangedUserIsSent() {
        let harness = Harness()
        harness.state.currentUserId = "user-A"
        harness.track("A")

        harness.state.currentUserId = "user-B"
        harness.track("B")

        XCTAssertEqual(harness.sink.userIds, ["user-A", "user-B"])
    }

    func testLogoutAfterKnownUserSendsNil() {
        let harness = Harness()
        harness.state.currentUserId = "user-A"
        harness.track("A")

        harness.state.currentUserId = nil
        harness.track("B")
        harness.track("C")

        XCTAssertEqual(harness.sink.userIds, ["user-A", nil])
    }

    func testLoginAfterLogoutSendsTheUser() {
        let harness = Harness()
        harness.state.currentUserId = "user-A"
        harness.track("A")
        harness.state.currentUserId = nil
        harness.track("B")

        harness.state.currentUserId = "user-B"
        harness.track("C")

        XCTAssertEqual(harness.sink.userIds, ["user-A", nil, "user-B"])
    }

    func testEmptyStringIsNobody() {
        let harness = Harness()
        harness.state.currentUserId = ""

        harness.track("A")

        XCTAssertTrue(harness.sink.userIds.isEmpty)
    }

    func testMismatchKeepsAmplyIdAndStillForwards() {
        let harness = Harness(AmplyAmplitudeOptions(debug: true))
        harness.state.currentUserId = "user-B"

        harness.track("A", userId: "user-A")
        harness.track("B", userId: "user-A")

        XCTAssertEqual(harness.sink.summary, ["track A", "track B"])
        XCTAssertEqual(harness.log.warnings.count, 1)
    }

    func testMismatchWarningOnlyInDebug() {
        let harness = Harness()
        harness.state.currentUserId = "user-B"

        harness.track("A", userId: "user-A")

        XCTAssertTrue(harness.log.warnings.isEmpty)
    }

    func testServiceEventsSyncIdentityToo() {
        let harness = Harness()
        harness.state.currentUserId = "user-A"

        harness.track("session_start")

        XCTAssertEqual(harness.sink.summary, ["setUserId user-A"])
    }

    func testChangedMarkRedeliversTheSameUserAfterLogoutAndLogin() {
        // reset() -> host calls amply.setUserId(nil) -> setUserId("user-A"), no event in between.
        let harness = Harness()
        harness.state.currentUserId = "user-A"
        harness.track("A")

        harness.core.userIdChanged()
        harness.core.userIdChanged()
        harness.track("B")
        harness.track("C")

        XCTAssertEqual(harness.sink.summary, ["setUserId user-A", "track A", "setUserId user-A", "track B", "track C"])
    }

    func testChangedMarkWaitsForAnEventThatPassesTheCheck() {
        let harness = Harness()
        harness.state.currentUserId = "user-A"
        harness.track("A")
        harness.core.userIdChanged()

        harness.track("Late", userId: "user-old")
        XCTAssertEqual(harness.sink.userIds, ["user-A"])

        harness.track("B")
        XCTAssertEqual(harness.sink.userIds, ["user-A", "user-A"])
    }

    func testChangedMarkAloneSendsNothing() {
        let harness = Harness()
        harness.state.currentUserId = "user-A"

        harness.core.userIdChanged()

        XCTAssertTrue(harness.sink.calls.isEmpty)
    }

    func testChangedMarkDeliversLogoutWhenNothingWasKnown() {
        let harness = Harness()

        harness.core.userIdChanged()
        harness.track("A")

        XCTAssertEqual(harness.sink.summary, ["setUserId nil", "track A"])
    }

    func testNewDeviceIdAfterResetRedeliversTheSameUser() {
        // Without the onUserIdChanged hook: reset() → host's Amply.setUserId(nil) → login as A again.
        let harness = Harness()
        harness.state.currentUserId = "user-A"
        harness.track("Before", deviceId: "device-1")
        harness.track("After", deviceId: "device-2")
        harness.track("Again", deviceId: "device-2")

        XCTAssertEqual(harness.sink.userIds, ["user-A", "user-A"])
    }

    func testEventWithoutDeviceIdLeavesTheMarkAlone() {
        let harness = Harness()
        harness.state.currentUserId = "user-A"
        harness.track("One", deviceId: "device-1")
        harness.track("Two", deviceId: nil)
        harness.track("Three", deviceId: "device-1")

        XCTAssertEqual(harness.sink.userIds, ["user-A"])
    }

    func testSyncUserIdFalseNeverTouchesTheId() {
        let harness = Harness(AmplyAmplitudeOptions(syncUserId: false))
        harness.state.currentUserId = "user-A"
        harness.core.userIdChanged()

        harness.track("A")
        harness.state.currentUserId = nil
        harness.track("B")

        XCTAssertTrue(harness.sink.userIds.isEmpty)
        XCTAssertEqual(harness.sink.tracked.count, 2)
    }
}
