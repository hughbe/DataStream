//
//  AlignmentTests.swift
//
//  Reads take a different path when the value is aligned for its type, so check every integer type
//  at every offset, in both byte orders, against the value assembled from its bytes.
//

import XCTest
@testable import DataStream

final class AlignmentTests: XCTestCase {
    private let bytes: [UInt8] = (0..<64).map { UInt8(truncatingIfNeeded: $0 &* 37 &+ 0x91) }

    private func expected<T: FixedWidthInteger>(_ type: T.Type, at offset: Int, bigEndian: Bool) -> T {
        var bits: UInt64 = 0
        for i in 0..<MemoryLayout<T>.size {
            let byte = UInt64(bytes[offset + (bigEndian ? i : MemoryLayout<T>.size - 1 - i)])
            bits = bits << 8 | byte
        }
        return T(truncatingIfNeeded: bits)
    }

    private func check<T: FixedWidthInteger>(_ type: T.Type, file: StaticString = #filePath, line: UInt = #line) throws {
        for offset in 0...(bytes.count - MemoryLayout<T>.size) {
            for (endianess, bigEndian) in [(Endianess.littleEndian, false), (.bigEndian, true)] {
                var stream = DataStream(bytes)
                try stream.seek(to: offset)
                let peeked: T = try stream.peek(endianess: endianess)
                let read: T = try stream.read(endianess: endianess)
                let want = expected(T.self, at: offset, bigEndian: bigEndian)
                XCTAssertEqual(want, peeked, "\(T.self) \(endianess) at \(offset)", file: file, line: line)
                XCTAssertEqual(want, read, "\(T.self) \(endianess) at \(offset)", file: file, line: line)
                XCTAssertEqual(offset + MemoryLayout<T>.size, stream.position, file: file, line: line)
            }

            // The system's own byte order is little-endian on every platform Swift runs on here.
            var stream = DataStream(bytes)
            try stream.seek(to: offset)
            XCTAssertEqual(expected(T.self, at: offset, bigEndian: false), try stream.read() as T, "\(T.self) at \(offset)", file: file, line: line)
        }
    }

    func testEveryIntegerTypeAtEveryOffset() throws {
        try check(UInt8.self)
        try check(Int8.self)
        try check(UInt16.self)
        try check(Int16.self)
        try check(UInt32.self)
        try check(Int32.self)
        try check(UInt64.self)
        try check(Int64.self)
        try check(UInt.self)
        try check(Int.self)
    }

    /// A stream sliced from the middle of its storage starts at an odd address.
    func testSlicedStreamsReadAtEveryAlignment() throws {
        let whole = DataStream(bytes)
        for start in 0..<8 {
            var stream = DataStream(slicing: whole, startIndex: start, count: 16)
            XCTAssertEqual(expected(UInt32.self, at: start, bigEndian: false), try stream.read(endianess: .littleEndian) as UInt32)
            XCTAssertEqual(expected(UInt64.self, at: start + 4, bigEndian: true), try stream.read(endianess: .bigEndian) as UInt64)
        }
    }

    func testFloatsAndDoublesAtEveryOffset() throws {
        for offset in 0...(bytes.count - 8) {
            var stream = DataStream(bytes)
            try stream.seek(to: offset)
            XCTAssertEqual(Float(bitPattern: expected(UInt32.self, at: offset, bigEndian: false)).bitPattern, try stream.peekFloat(endianess: .littleEndian).bitPattern)
            XCTAssertEqual(Double(bitPattern: expected(UInt64.self, at: offset, bigEndian: true)).bitPattern, try stream.readDouble(endianess: .bigEndian).bitPattern)
        }
    }

    func testReadingPastTheEndStillThrows() throws {
        var stream = DataStream(bytes)
        try stream.seek(to: bytes.count - 3)
        XCTAssertThrowsError(try stream.read() as UInt32)
        XCTAssertEqual(bytes.count - 3, stream.position)
        XCTAssertNoThrow(try stream.read() as UInt16)
        XCTAssertThrowsError(try stream.read() as UInt16)
    }

    static var allTests = [
        ("testEveryIntegerTypeAtEveryOffset", testEveryIntegerTypeAtEveryOffset),
        ("testSlicedStreamsReadAtEveryAlignment", testSlicedStreamsReadAtEveryAlignment),
        ("testFloatsAndDoublesAtEveryOffset", testFloatsAndDoublesAtEveryOffset),
        ("testReadingPastTheEndStillThrows", testReadingPastTheEndStillThrows),
    ]
}
