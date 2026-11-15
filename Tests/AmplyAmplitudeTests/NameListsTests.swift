import XCTest
@testable import AmplyAmplitude

final class NameListsTests: XCTestCase {
    func testNoIncludeAllowsEverything() {
        XCTAssertTrue(NameLists().allows("Anything"))
    }

    func testEmptyIncludeAllowsNothing() {
        XCTAssertFalse(NameLists(include: []).allows("Anything"))
        XCTAssertFalse(NameLists(includePatterns: []).allows("Anything"))
    }

    func testIncludeByNameOrPattern() {
        let lists = NameLists(include: ["Purchase"], includePatterns: [regex("^Plan ")])

        XCTAssertTrue(lists.allows("Purchase"))
        XCTAssertTrue(lists.allows("Plan Selected"))
        XCTAssertFalse(lists.allows("Purchase Started"))
        XCTAssertFalse(lists.allows("Screen"))
    }

    func testPatternMatchesAnywhereInTheName() {
        let lists = NameLists(includePatterns: [regex("lect")])

        XCTAssertTrue(lists.allows("Plan Selected"))
    }

    func testExcludeWinsOverInclude() {
        let lists = NameLists(include: ["A", "B"], exclude: ["B"])

        XCTAssertTrue(lists.allows("A"))
        XCTAssertFalse(lists.allows("B"))
    }

    func testExcludePatternWinsOverIncludePattern() {
        let lists = NameLists(includePatterns: [regex("^debug")], excludePatterns: [regex("_noise$")])

        XCTAssertTrue(lists.allows("debug_tap"))
        XCTAssertFalse(lists.allows("debug_noise"))
    }

    func testPascalCaseEventName() {
        XCTAssertEqual(pascalCaseEventName("plan selected"), "PlanSelected")
        XCTAssertEqual(pascalCaseEventName("plan_selected"), "PlanSelected")
        XCTAssertEqual(pascalCaseEventName("plan-selected.now"), "PlanSelectedNow")
        XCTAssertEqual(pascalCaseEventName("  already PascalCase  "), "AlreadyPascalCase")
        XCTAssertEqual(pascalCaseEventName(""), "")
    }
}
