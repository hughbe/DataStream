import Foundation
import XCTest
@testable import DataStream

final class RobustnessTests: XCTestCase {
    /// A stream that starts partway into its data, and data that is itself a slice.
    private func slicedStreams() -> [DataStream] {
        let bytes: [UInt8] = [0x00, 0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08, 0x09]
        let parent = DataStream(bytes)
        return [
            DataStream(Data(bytes), startIndex: 2, count: 6),
            DataStream(slicing: parent, startIndex: 2, count: 6),
            DataStream(Data(bytes)[2..<8]),
            DataStream(slicing: DataStream(Data(bytes)[1..<10]), startIndex: 1, count: 6),
        ]
    }

    func testReadDataStreamFromASlice() throws {
        for var stream in slicedStreams() {
            try stream.skip(count: 1)
            var peeked = try stream.peekDataStream(count: 2)
            XCTAssertEqual([0x03, 0x04], try peeked.readBytes(count: 2))
            var read = try stream.readDataStream(count: 2)
            XCTAssertEqual([0x03, 0x04], try read.readBytes(count: 2))
            XCTAssertEqual(3, stream.position)
            XCTAssertEqual(0x05, try stream.read() as UInt8)
        }
    }

    func testRemainingDataOfASlice() throws {
        for var stream in slicedStreams() {
            XCTAssertEqual(Data([0x02, 0x03, 0x04, 0x05, 0x06, 0x07]), stream.remainingData)
            try stream.skip(count: 2)
            XCTAssertEqual(Data([0x04, 0x05, 0x06, 0x07]), stream.remainingData)
            try stream.skip(count: 4)
            XCTAssertEqual(Data(), stream.remainingData)
        }
    }

    func testReadsFromASlice() throws {
        for var stream in slicedStreams() {
            XCTAssertEqual(0x02, try stream.peek() as UInt8)
            XCTAssertEqual(0x0302, try stream.read(endianess: .littleEndian) as UInt16)
            XCTAssertEqual([0x04, 0x05], try stream.peekBytes(count: 2))
            XCTAssertEqual([0x04, 0x05, 0x06, 0x07], try stream.readBytes(count: 4))
            XCTAssertThrowsError(try stream.read() as UInt8)
        }
    }

    func testNegativeCountsThrow() throws {
        var stream = DataStream([0x00, 0x01, 0x02, 0x03])
        try stream.skip(count: 2)
        XCTAssertThrowsError(try stream.readBytes(count: -1))
        XCTAssertThrowsError(try stream.peekBytes(count: -1))
        XCTAssertThrowsError(try stream.readString(count: -1, encoding: .ascii))
        XCTAssertThrowsError(try stream.readDataStream(count: -1))
        XCTAssertThrowsError(try stream.peekDataStream(count: -1))
        XCTAssertThrowsError(try stream.skip(count: -1))
        XCTAssertThrowsError(try stream.skip(count: -3))
        XCTAssertEqual(2, stream.position)
    }

    func testHugeCountsThrow() throws {
        var stream = DataStream([0x00, 0x01, 0x02, 0x03])
        try stream.skip(count: 1)
        XCTAssertThrowsError(try stream.readBytes(count: Int.max))
        XCTAssertThrowsError(try stream.peekBytes(count: Int.max))
        XCTAssertThrowsError(try stream.readDataStream(count: Int.max))
        XCTAssertThrowsError(try stream.skip(count: Int.max))
        XCTAssertEqual(1, stream.position)
    }

    /// Corrupt input gives lengths far beyond the data; they must throw before allocating.
    func testOversizedReadThrowsWithoutAllocating() throws {
        var stream = DataStream([0x00, 0x01, 0x02, 0x03])
        XCTAssertThrowsError(try stream.readBytes(count: 1 << 40))
        XCTAssertThrowsError(try stream.peekBytes(count: 1 << 40))
    }

    func testUnalignedReads() throws {
        let bytes: [UInt8] = [0xFF, 0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08]
        var stream = DataStream(bytes)
        try stream.skip(count: 1)
        XCTAssertEqual(0x0201, try stream.peek(endianess: .littleEndian) as UInt16)
        XCTAssertEqual(0x04030201, try stream.peek(endianess: .littleEndian) as UInt32)
        XCTAssertEqual(0x0807060504030201, try stream.read(endianess: .littleEndian) as UInt64)
    }

    func testFailedPeekStringLeavesPositionAlone() throws {
        var stream = DataStream([0xFF, 0x41, 0x42])
        try stream.skip(count: 1)
        XCTAssertThrowsError(try stream.peekAsciiString())
        XCTAssertEqual(1, stream.position)
        XCTAssertThrowsError(try stream.peekUnicodeString(endianess: .littleEndian))
        XCTAssertEqual(1, stream.position)
    }

    static var allTests = [
        ("testReadDataStreamFromASlice", testReadDataStreamFromASlice),
        ("testRemainingDataOfASlice", testRemainingDataOfASlice),
        ("testReadsFromASlice", testReadsFromASlice),
        ("testNegativeCountsThrow", testNegativeCountsThrow),
        ("testHugeCountsThrow", testHugeCountsThrow),
        ("testOversizedReadThrowsWithoutAllocating", testOversizedReadThrowsWithoutAllocating),
        ("testUnalignedReads", testUnalignedReads),
        ("testFailedPeekStringLeavesPositionAlone", testFailedPeekStringLeavesPositionAlone),
    ]
}
