import XCTest
@testable import AmplyAmplitude

final class ValueConversionTests: XCTestCase {
    private func isBoolean(_ value: Any?) -> Bool {
        guard let number = value as? NSNumber else { return false }
        return CFGetTypeID(number) == CFBooleanGetTypeID()
    }

    func testTextAndFiniteNumbersPassAsTheyAre() {
        let out = ForwardedValues.properties(["s": "x", "i": 3, "d": 1.5, "n": NSNumber(value: 42)])

        XCTAssertEqual(out["s"] as? String, "x")
        XCTAssertEqual(out["i"] as? Int, 3)
        XCTAssertEqual(out["d"] as? Double, 1.5)
        XCTAssertEqual(out["n"] as? Int, 42)
        XCTAssertFalse(isBoolean(out["i"]))
        XCTAssertFalse(isBoolean(out["n"]))
    }

    func testBooleansStayBooleans() {
        let out = ForwardedValues.properties(["swift": true, "objc": NSNumber(value: false), "cf": kCFBooleanTrue as Any])

        XCTAssertTrue(isBoolean(out["swift"]))
        XCTAssertTrue(isBoolean(out["objc"]))
        XCTAssertTrue(isBoolean(out["cf"]))
        XCTAssertEqual(out["swift"] as? Bool, true)
        XCTAssertEqual(out["objc"] as? Bool, false)
    }

    func testOneIsANumberNotABoolean() {
        let out = ForwardedValues.properties(["one": NSNumber(value: 1)])

        XCTAssertFalse(isBoolean(out["one"]))
    }

    func testDateBecomesMilliseconds() {
        let out = ForwardedValues.properties(["at": Date(timeIntervalSince1970: 1_700_000_000.123)])

        XCTAssertEqual((out["at"] as? NSNumber)?.int64Value, 1_700_000_000_123)
    }

    func testArraysKeepTextAndBooleansAndNumbersBecomeText() {
        let out = ForwardedValues.properties(["list": ["a", 1, 1.0, 1.5, -2, true, NSNumber(value: 7)] as [Any]])
        let list = out["list"] as? [Any]

        XCTAssertEqual(list?.count, 7)
        XCTAssertEqual(list?[0] as? String, "a")
        XCTAssertEqual(list?[1] as? String, "1")
        XCTAssertEqual(list?[2] as? String, "1")
        XCTAssertEqual(list?[3] as? String, "1.5")
        XCTAssertEqual(list?[4] as? String, "-2")
        XCTAssertTrue(isBoolean(list?[5]))
        XCTAssertEqual(list?[6] as? String, "7")
    }

    func testNSArrayIsAnArray() {
        let out = ForwardedValues.properties(["list": NSArray(array: ["a", NSNumber(value: 2.0)])])

        XCTAssertEqual(out["list"] as? [String], ["a", "2"])
    }

    func testDroppedValues() {
        let out = ForwardedValues.properties([
            "nil": nil,
            "null": NSNull(),
            "dict": ["a": 1],
            "nsdict": NSDictionary(dictionary: ["a": 1]),
            "nan": Double.nan,
            "inf": Double.infinity,
            "mixedList": ["a", ["nested"]] as [Any],
            "listWithNaN": [1, Double.nan],
            "listWithNull": ["a", NSNull()] as [Any],
            "object": NSObject(),
            "kept": "yes"
        ])

        XCTAssertEqual(out.keys.sorted(), ["kept"])
    }

    func testNumberTextForLargeAndFractionalValues() {
        XCTAssertEqual(NumberText.of(NSNumber(value: 0.1)), "0.1")
        XCTAssertEqual(NumberText.of(NSNumber(value: Int64.max)), "9223372036854775807")
        XCTAssertEqual(NumberText.of(NSNumber(value: 1e21)), "1e+21")
        XCTAssertNil(NumberText.of(NSNumber(value: Double.nan)))
    }

    func testCopyKeepsTenLevelsAndCutsDeeper() {
        var nested: Any = "leaf"
        for _ in 0..<12 {
            nested = ["next": nested]
        }

        let copy = PlainCopy.dictionary(["root": nested])

        var depth = 0
        var cursor: Any? = copy["root"]
        while let dictionary = cursor as? [String: Any] {
            depth += 1
            cursor = dictionary["next"]
        }
        XCTAssertEqual(depth, PlainCopy.maxDepth)
    }

    func testCopyOfSelfContainingDictionaryTerminates() {
        let loop = NSMutableDictionary()
        loop["self"] = loop

        let copy = PlainCopy.dictionary(["loop": loop])

        XCTAssertNotNil(copy["loop"] as? [String: Any])
    }

    func testCopyKeepsNullsAndScalarsAndDropsObjects() {
        let copy = PlainCopy.dictionary(["a": nil, "b": NSNull(), "c": 1, "d": "x", "e": NSObject(), "f": [1, NSObject()] as [Any]])

        XCTAssertTrue(copy["a"] is NSNull)
        XCTAssertTrue(copy["b"] is NSNull)
        XCTAssertEqual(copy["c"] as? Int, 1)
        XCTAssertEqual(copy["d"] as? String, "x")
        XCTAssertNil(copy["e"])
        XCTAssertEqual((copy["f"] as? [Any])?.count, 1)
    }
}
