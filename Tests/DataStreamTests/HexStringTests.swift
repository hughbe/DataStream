import Foundation
import XCTest
@testable import DataStream

final class HexStringTests: XCTestCase {
    /// The implementation before the fast path, to compare against.
    private func reference<T: BinaryInteger>(_ value: T) -> String {
        if value < 0 {
            return String(value)
        }

        let digits = String(value, radix: 16, uppercase: true)
        return "0x" + String(repeating: "0", count: max(0, MemoryLayout<T>.size * 2 - digits.count)) + digits
    }

    private func check<T: FixedWidthInteger>(_ type: T.Type, file: StaticString = #filePath, line: UInt = #line) {
        var generator = SystemRandomNumberGenerator()
        var values: [T] = [0, 1, 9, 10, 15, 16, T.max, T.max - 1, T.min, T.min + 1]
        if T.isSigned {
            values += [0 - 1, 0 - 16]
        }
        for _ in 0..<2_000 {
            values.append(T.random(in: T.min...T.max, using: &generator))
        }

        for value in values {
            XCTAssertEqual(reference(value), value.hexString, "\(value)", file: file, line: line)
        }
        XCTAssertEqual("[" + values.map { reference($0) }.joined(separator: ", ") + "]", values.hexString, file: file, line: line)
    }

    func testMatchesTheOriginalFormatting() {
        check(UInt8.self)
        check(Int8.self)
        check(UInt16.self)
        check(Int16.self)
        check(UInt32.self)
        check(Int32.self)
        check(UInt64.self)
        check(Int64.self)
        check(UInt.self)
        check(Int.self)
    }

    func testExamples() {
        XCTAssertEqual("0x7B", UInt8(123).hexString)
        XCTAssertEqual("0x0000007B", UInt32(123).hexString)
        XCTAssertEqual("-5", Int16(-5).hexString)
        XCTAssertEqual("[]", [UInt8]().hexString)
        XCTAssertEqual("[0x01, 0xFF]", Data([0x01, 0xFF]).hexString)
        XCTAssertEqual("[0x0001, -2]", [Int16(1), -2].hexString)
    }

    static var allTests = [
        ("testMatchesTheOriginalFormatting", testMatchesTheOriginalFormatting),
        ("testExamples", testExamples),
    ]
}
