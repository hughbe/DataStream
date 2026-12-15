import Foundation
import XCTest
@testable import DataStream

final class NewAPITests: XCTestCase {
    /// Streams over the same bytes 0, 1, 2, … made every way: from an array, from small Data, from
    /// large Data (which is shared rather than copied), and from slices of each.
    private func streams(count: Int) -> [DataStream] {
        let bytes = (0..<count).map { UInt8(truncatingIfNeeded: $0) }
        let padded = [0xAA, 0xBB] + bytes + [0xCC]
        return [
            DataStream(bytes),
            DataStream(Data(bytes)),
            DataStream(Data(padded)[2..<(2 + count)]),
            DataStream(Data(padded), startIndex: 2, count: count),
            DataStream(padded, startIndex: 2, count: count),
            DataStream(slicing: DataStream(padded), startIndex: 2, count: count),
        ]
    }

    func testSmallAndLargeStorageReadTheSame() throws {
        for count in [0, 1, 100, 16 * 1024 - 1, 16 * 1024, 100_000] {
            for var stream in streams(count: count) {
                XCTAssertEqual(count, stream.count)
                if count >= 4 {
                    try stream.seek(to: count - 4)
                    let expected = (count - 4..<count).map { UInt8(truncatingIfNeeded: $0) }
                    XCTAssertEqual(expected, try stream.peekBytes(count: 4))
                    XCTAssertEqual(Data(expected), stream.remainingData)
                    XCTAssertEqual(UInt32(littleEndian: expected.withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }), try stream.read(endianess: .littleEndian) as UInt32)
                }
                try stream.seek(to: count)
                XCTAssertThrowsError(try stream.read() as UInt8)
            }
        }
    }

    func testStreamOutlivesItsData() throws {
        var stream: DataStream
        do {
            let data = Data((0..<100_000).map { UInt8(truncatingIfNeeded: $0) })
            stream = DataStream(data)
        }
        try stream.skip(count: 99_998)
        XCTAssertEqual(0x9F9E, try stream.read(endianess: .littleEndian) as UInt16)
    }

    func testSeek() throws {
        var stream = DataStream([0x00, 0x01, 0x02, 0x03])
        try stream.seek(to: 3)
        XCTAssertEqual(0x03, try stream.read() as UInt8)
        try stream.seek(to: 4)
        XCTAssertEqual(0, stream.remainingCount)
        XCTAssertThrowsError(try stream.seek(to: 5))
        XCTAssertThrowsError(try stream.seek(to: -1))
        XCTAssertEqual(4, stream.position)

        var slice = DataStream(slicing: stream, startIndex: 1, count: 2)
        try slice.seek(to: 1)
        XCTAssertEqual(0x02, try slice.read() as UInt8)
        XCTAssertThrowsError(try slice.seek(to: 3))
    }

    func testReadArray() throws {
        var stream = DataStream([0xFF, 0x01, 0x00, 0x02, 0x00, 0x03, 0x00, 0x04])
        try stream.skip(count: 1)
        XCTAssertEqual([0x0001, 0x0002, 0x0003] as [UInt16], try stream.peekArray(count: 3, endianess: .littleEndian))
        XCTAssertEqual([0x0100, 0x0200, 0x0300] as [UInt16], try stream.peekArray(count: 3, endianess: .bigEndian))
        XCTAssertEqual([] as [UInt32], try stream.readArray(count: 0))
        XCTAssertEqual([0x0001, 0x0002, 0x0003] as [UInt16], try stream.readArray(count: 3, endianess: .littleEndian))
        XCTAssertEqual(7, stream.position)
        XCTAssertThrowsError(try stream.readArray(count: 1, endianess: .littleEndian) as [UInt16])
        XCTAssertThrowsError(try stream.readArray(count: -1) as [UInt8])
        XCTAssertThrowsError(try stream.readArray(count: Int.max / 2) as [UInt32])
        XCTAssertEqual(7, stream.position)
    }

    func testReadData() throws {
        for var stream in streams(count: 20_000) {
            try stream.skip(count: 10)
            XCTAssertEqual(Data([10, 11, 12]), try stream.peekData(count: 3))
            let data = try stream.readData(count: 3)
            XCTAssertEqual(Data([10, 11, 12]), data)
            XCTAssertEqual([10, 11, 12], [UInt8](data))
            XCTAssertEqual(13, stream.position)
            XCTAssertThrowsError(try stream.readData(count: 20_000))
            XCTAssertThrowsError(try stream.readData(count: -1))
        }
    }

    func testReadUnsafeBytes() throws {
        var stream = DataStream([0x00, 0x01, 0x02, 0x03, 0x04])
        try stream.skip(count: 1)
        XCTAssertEqual(3, try stream.peekUnsafeBytes(count: 2) { $0.reduce(0) { $0 + Int($1) } })
        XCTAssertEqual(1, stream.position)
        XCTAssertEqual([1, 2, 3], try stream.readUnsafeBytes(count: 3) { [UInt8]($0) })
        XCTAssertEqual(4, stream.position)
        XCTAssertThrowsError(try stream.readUnsafeBytes(count: 2) { _ in })
        XCTAssertEqual(4, stream.position)
    }

    func testFloatAndDoubleByteOrder() throws {
        var stream = DataStream([0x00, 0x00, 0x80, 0x3F, 0x3F, 0x80, 0x00, 0x00])
        XCTAssertEqual(1.0, try stream.readFloat(endianess: .littleEndian))
        XCTAssertEqual(1.0, try stream.readFloat(endianess: .bigEndian))

        var doubles = DataStream([0, 0, 0, 0, 0, 0, 0xF0, 0x3F, 0x3F, 0xF0, 0, 0, 0, 0, 0, 0])
        XCTAssertEqual(1.0, try doubles.peekDouble(endianess: .littleEndian))
        XCTAssertEqual(1.0, try doubles.readDouble(endianess: .littleEndian))
        XCTAssertEqual(1.0, try doubles.readDouble(endianess: .bigEndian))
    }

    func testStreamsCanBeReadConcurrently() throws {
        let stream = DataStream((0..<100_000).map { UInt8(truncatingIfNeeded: $0) })
        // Each iteration writes only its own slot of a fixed buffer, so the slots need no lock. The class gives the closure
        // something Sendable to capture.
        final class Sums: @unchecked Sendable {
            let slots = UnsafeMutableBufferPointer<Int>.allocate(capacity: 8)
            init() { slots.initialize(repeating: 0) }
            deinit { slots.deallocate() }
        }
        let sums = Sums()
        DispatchQueue.concurrentPerform(iterations: 8) { index in
            var copy = stream
            var sum = 0
            while let byte = try? copy.read() as UInt8 {
                sum += Int(byte)
            }
            sums.slots[index] = sum
        }
        XCTAssertEqual(Set(sums.slots), [(0..<100_000).reduce(0) { $0 + Int(UInt8(truncatingIfNeeded: $1)) }])
    }

    /// The public value types are Sendable, so they can be shared between tasks. This doesn't compile if they aren't.
    func testTypesAreSendable() {
        func requireSendable<Value: Sendable>(_ value: Value) -> Value { value }
        XCTAssertEqual(0, requireSendable(DataStream([UInt8]())).count)
        XCTAssertEqual(0, requireSendable(OutputDataStream()).count)
        XCTAssertEqual(.littleEndian, requireSendable(Endianess.littleEndian))
    }
}
