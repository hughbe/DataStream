import XCTest
@testable import DataStream

func XCTAssertEqualHex(_ expression1: [UInt8], _ expression2: [UInt8], file: StaticString = #filePath, line: UInt = #line) {
    func hexString(_ array: [UInt8]) -> String {
        var result = "["
        for (index, value) in array.enumerated() {
            result += value.hexString
            if index != array.count - 1 {
                result += ", "
            }
        }
        result += "]"
        return result
    }
    XCTAssertEqual(hexString(expression1), hexString(expression2), file: file, line: line)
}

final class OutputDataStreamTests: XCTestCase {
    func testWriteUInt8() {
        do {
            var stream = OutputDataStream()
            stream.write(123 as UInt8, endianess: .systemDefault)
            XCTAssertEqualHex([0x7B], [UInt8](stream.data))
        }
        do {
            var stream = OutputDataStream()
            stream.write(123 as UInt8, endianess: .bigEndian)
            XCTAssertEqualHex([0x7B], [UInt8](stream.data))
        }
        do {
            var stream = OutputDataStream()
            stream.write(123 as UInt8, endianess: .littleEndian)
            XCTAssertEqualHex([0x7B], [UInt8](stream.data))
        }
    }

    func testWriteInt8() {
        do {
            var stream = OutputDataStream()
            stream.write(123 as Int8, endianess: .systemDefault)
            XCTAssertEqualHex([0x7B], [UInt8](stream.data))
        }
        do {
            var stream = OutputDataStream()
            stream.write(123 as Int8, endianess: .bigEndian)
            XCTAssertEqualHex([0x7B], [UInt8](stream.data))
        }
        do {
            var stream = OutputDataStream()
            stream.write(123 as Int8, endianess: .littleEndian)
            XCTAssertEqualHex([0x7B], [UInt8](stream.data))
        }
    }

    func testWriteUInt16() {
        do {
            var stream = OutputDataStream()
            stream.write(1234 as UInt16, endianess: .systemDefault)
            XCTAssertEqualHex([0xD2, 0x04], [UInt8](stream.data))
        }
        do {
            var stream = OutputDataStream()
            stream.write(1234 as UInt16, endianess: .bigEndian)
            XCTAssertEqualHex([0x04, 0xD2], [UInt8](stream.data))
        }
        do {
            var stream = OutputDataStream()
            stream.write(1234 as UInt16, endianess: .littleEndian)
            XCTAssertEqualHex([0xD2, 0x04], [UInt8](stream.data))
        }
    }

    func testWriteInt16() {
        do {
            var stream = OutputDataStream()
            stream.write(1234 as Int16, endianess: .systemDefault)
            XCTAssertEqualHex([0xD2, 0x04], [UInt8](stream.data))
        }
        do {
            var stream = OutputDataStream()
            stream.write(1234 as Int16, endianess: .bigEndian)
            XCTAssertEqualHex([0x04, 0xD2], [UInt8](stream.data))
        }
        do {
            var stream = OutputDataStream()
            stream.write(1234 as Int16, endianess: .littleEndian)
            XCTAssertEqualHex([0xD2, 0x04], [UInt8](stream.data))
        }
    }

    func testWriteUInt32() {
        do {
            var stream = OutputDataStream()
            stream.write(1234 as UInt32, endianess: .systemDefault)
            XCTAssertEqualHex([0xD2, 0x04, 0x00, 0x00], [UInt8](stream.data))
        }
        do {
            var stream = OutputDataStream()
            stream.write(1234 as UInt32, endianess: .bigEndian)
            XCTAssertEqualHex([0x00, 0x00, 0x04, 0xD2], [UInt8](stream.data))
        }
        do {
            var stream = OutputDataStream()
            stream.write(1234 as UInt32, endianess: .littleEndian)
            XCTAssertEqualHex([0xD2, 0x04, 0x00, 0x00], [UInt8](stream.data))
        }
    }

    func testWriteInt32() {
        do {
            var stream = OutputDataStream()
            stream.write(1234 as Int32, endianess: .systemDefault)
            XCTAssertEqualHex([0xD2, 0x04, 0x00, 0x00], [UInt8](stream.data))
        }
        do {
            var stream = OutputDataStream()
            stream.write(1234 as Int32, endianess: .bigEndian)
            XCTAssertEqualHex([0x00, 0x00, 0x04, 0xD2], [UInt8](stream.data))
        }
        do {
            var stream = OutputDataStream()
            stream.write(1234 as Int32, endianess: .littleEndian)
            XCTAssertEqualHex([0xD2, 0x04, 0x00, 0x00], [UInt8](stream.data))
        }
    }

    func testWriteUInt64() {
        do {
            var stream = OutputDataStream()
            stream.write(1234 as UInt64, endianess: .systemDefault)
            XCTAssertEqualHex([0xD2, 0x04, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00], [UInt8](stream.data))
        }
        do {
            var stream = OutputDataStream()
            stream.write(1234 as UInt64, endianess: .bigEndian)
            XCTAssertEqualHex([0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x04, 0xD2], [UInt8](stream.data))
        }
        do {
            var stream = OutputDataStream()
            stream.write(1234 as UInt64, endianess: .littleEndian)
            XCTAssertEqualHex([0xD2, 0x04, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00], [UInt8](stream.data))
        }
    }

    func testWriteInt64() {
        do {
            var stream = OutputDataStream()
            stream.write(1234 as Int64, endianess: .systemDefault)
            XCTAssertEqualHex([0xD2, 0x04, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00], [UInt8](stream.data))
        }
        do {
            var stream = OutputDataStream()
            stream.write(1234 as Int64, endianess: .bigEndian)
            XCTAssertEqualHex([0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x04, 0xD2], [UInt8](stream.data))
        }
        do {
            var stream = OutputDataStream()
            stream.write(1234 as Int64, endianess: .littleEndian)
            XCTAssertEqualHex([0xD2, 0x04, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00], [UInt8](stream.data))
        }
    }

    func testWriteFloat() {
        do {
            var stream = OutputDataStream()
            stream.write(1234.456 as Float, endianess: .systemDefault)
            XCTAssertEqualHex([0x98, 0x4E, 0x9A, 0x44], [UInt8](stream.data))
        }
        do {
            var stream = OutputDataStream()
            stream.write(1234.456 as Float, endianess: .bigEndian)
            XCTAssertEqualHex([0x44, 0x9A, 0x4E, 0x98], [UInt8](stream.data))
        }
        do {
            var stream = OutputDataStream()
            stream.write(1234.456 as Float, endianess: .littleEndian)
            XCTAssertEqualHex([0x98, 0x4E, 0x9A, 0x44], [UInt8](stream.data))
        }
    }

    func testWriteDouble() {
        do {
            var stream = OutputDataStream()
            stream.write(1234.456 as Double, endianess: .systemDefault)
            XCTAssertEqualHex([0xE7, 0xFB, 0xA9, 0xF1, 0xD2, 0x49, 0x93, 0x40], [UInt8](stream.data))
        }
        do {
            var stream = OutputDataStream()
            stream.write(1234.456 as Double, endianess: .bigEndian)
            XCTAssertEqualHex([0x40, 0x93, 0x49, 0xD2, 0xF1, 0xA9, 0xFB, 0xE7], [UInt8](stream.data))
        }
        do {
            var stream = OutputDataStream()
            stream.write(1234.456 as Double, endianess: .littleEndian)
            XCTAssertEqualHex([0xE7, 0xFB, 0xA9, 0xF1, 0xD2, 0x49, 0x93, 0x40], [UInt8](stream.data))
        }
    }

    func testWriteBytes() {
        do {
            var stream = OutputDataStream()
            stream.write([])
            XCTAssertEqualHex([], [UInt8](stream.data))
        }
        do {
            var stream = OutputDataStream()
            stream.write([0x01, 0x02, 0x03])
            XCTAssertEqualHex([0x01, 0x02, 0x03], [UInt8](stream.data))
        }
    }

    func testWriteData() {
        do {
            var stream = OutputDataStream()
            stream.write(Data([]))
            XCTAssertEqualHex([], [UInt8](stream.data))
        }
        do {
            var stream = OutputDataStream()
            stream.write(Data([0x01, 0x02, 0x03]))
            XCTAssertEqualHex([0x01, 0x02, 0x03], [UInt8](stream.data))
        }
    }

    func testWriteString() {
        do {
            var stream = OutputDataStream()
            stream.write("", encoding: .ascii)
            XCTAssertEqualHex([], [UInt8](stream.data))
        }
        do {
            var stream = OutputDataStream()
            stream.write("abc", encoding: .ascii)
            XCTAssertEqualHex([0x61, 0x62, 0x63], [UInt8](stream.data))
        }
        do {
            var stream = OutputDataStream()
            stream.write("abc", encoding: .utf16)
            XCTAssertEqualHex([0xFF, 0xFE, 0x61, 0x00, 0x62, 0x00, 0x63, 0x00], [UInt8](stream.data))
        }
        do {
            var stream = OutputDataStream()
            stream.write("abc", encoding: .utf16LittleEndian)
            XCTAssertEqualHex([0x61, 0x00, 0x62, 0x00, 0x63, 0x00], [UInt8](stream.data))
        }
        do {
            var stream = OutputDataStream()
            stream.write("abc", encoding: .utf16BigEndian)
            XCTAssertEqualHex([0x00, 0x61, 0x00, 0x62, 0x00, 0x63], [UInt8](stream.data))
        }
    }

    func testWritesReplaceBytesAndExtendAtTheEnd() {
        var stream = OutputDataStream()
        stream.write(UInt16(0x0201), endianess: .littleEndian)
        stream.write([0x05, 0x06])
        XCTAssertEqual([0x01, 0x02, 0x05, 0x06], [UInt8](stream.data))
        XCTAssertEqual(4, stream.position)

        stream.position = 2
        stream.write(UInt8(0x03))
        stream.write(Data([0x04]))
        XCTAssertEqual([0x01, 0x02, 0x03, 0x04], [UInt8](stream.data))
        XCTAssertEqual(4, stream.position)
        XCTAssertEqual(0, stream.remainingCount)

        // A write that starts inside the bytes and runs past them replaces the rest and extends the stream.
        stream.position = 3
        stream.write(UInt32(0xAABBCCDD), endianess: .bigEndian)
        XCTAssertEqual([0x01, 0x02, 0x03, 0xAA, 0xBB, 0xCC, 0xDD], [UInt8](stream.data))
        XCTAssertEqual(7, stream.count)

        stream.position = 0
        stream.write(UInt8(0xFF))
        XCTAssertEqual(1, stream.position)
        XCTAssertEqual(6, stream.remainingCount)
        XCTAssertEqual([0xFF, 0x02, 0x03, 0xAA, 0xBB, 0xCC, 0xDD], [UInt8](stream.data))
    }

    func testStartsWithData() {
        let slice = Data([0xFF, 0xFF, 0x01, 0x02])[2...]
        var stream = OutputDataStream(data: slice)
        XCTAssertEqual(0, stream.position)
        XCTAssertEqual(2, stream.count)
        stream.write(UInt8(0x00))
        stream.position = stream.count
        stream.write(UInt8(0x03))
        XCTAssertEqual([0x00, 0x02, 0x03], [UInt8](stream.data))
    }

    func testSetData() {
        var stream = OutputDataStream()
        stream.write([1, 2, 3, 4])
        stream.data = Data([9, 8])
        XCTAssertEqual(2, stream.position)
        XCTAssertEqual([9, 8], [UInt8](stream.data))
        stream.position = 1
        stream.data = Data([7, 6, 5])
        XCTAssertEqual(1, stream.position)
        stream.write(UInt8(0))
        XCTAssertEqual([7, 0, 5], [UInt8](stream.data))
    }

    func testWriteArrayOfIntegers() {
        var stream = OutputDataStream()
        stream.write([0x0102, 0x0304] as [UInt16], endianess: .littleEndian)
        stream.write([0x0506, 0x0708] as [UInt16], endianess: .bigEndian)
        stream.write([] as [UInt32], endianess: .littleEndian)
        stream.write([0x0A0B0C0D] as [UInt32], endianess: .bigEndian)
        XCTAssertEqualHex([0x02, 0x01, 0x04, 0x03, 0x05, 0x06, 0x07, 0x08, 0x0A, 0x0B, 0x0C, 0x0D], [UInt8](stream.data))

        var system = OutputDataStream()
        system.write([0x0102] as [UInt16], endianess: .systemDefault)
        XCTAssertEqual(Swift.withUnsafeBytes(of: UInt16(0x0102)) { [UInt8]($0) }, [UInt8](system.data))
    }

    func testWriteRepeatingAndZeros() {
        var stream = OutputDataStream()
        stream.write(repeating: 0xAB, count: 3)
        stream.write(repeating: 0xCD, count: 0)
        XCTAssertEqual([0xAB, 0xAB, 0xAB], [UInt8](stream.data))

        stream.writeZeros(toMultipleOf: 8)
        XCTAssertEqual(8, stream.count)
        XCTAssertEqual([0xAB, 0xAB, 0xAB, 0, 0, 0, 0, 0], [UInt8](stream.data))
        stream.writeZeros(toMultipleOf: 8)
        XCTAssertEqual(8, stream.count)

        // Padding replaces the bytes it covers, like any write.
        stream.position = 1
        stream.writeZeros(toMultipleOf: 4)
        XCTAssertEqual([0xAB, 0, 0, 0, 0, 0, 0, 0], [UInt8](stream.data))
        XCTAssertEqual(4, stream.position)
    }

    func testLargeWritesGrowTheStream() {
        var stream = OutputDataStream(capacity: 4)
        let block = Data((0..<100_000).map { UInt8(truncatingIfNeeded: $0) })
        for _ in 0..<3 {
            stream.write(block)
        }
        XCTAssertEqual(300_000, stream.count)
        XCTAssertEqual(block, stream.data[100_000..<200_000])

        var reserved = OutputDataStream()
        reserved.reserveCapacity(1_000)
        for value in 0..<250 {
            reserved.write(UInt32(value), endianess: .littleEndian)
        }
        XCTAssertEqual(1_000, reserved.count)
        reserved.withUnsafeBytes { bytes in
            XCTAssertEqual(249, bytes.load(fromByteOffset: 996, as: UInt32.self).littleEndian)
        }
    }

    func testCopiesAreIndependent() {
        var stream = OutputDataStream()
        stream.write([1, 2, 3])
        var copy = stream
        copy.position = 0
        copy.write(UInt8(9))
        stream.write(UInt8(4))
        XCTAssertEqual([1, 2, 3, 4], [UInt8](stream.data))
        XCTAssertEqual([9, 2, 3], [UInt8](copy.data))

        let before = stream.data
        stream.position = 0
        stream.write(UInt8(0))
        XCTAssertEqual([1, 2, 3, 4], [UInt8](before))
        XCTAssertEqual([0, 2, 3, 4], [UInt8](stream.data))
    }

    func testTakeData() {
        var stream = OutputDataStream()
        let bytes = (0..<1_000).map { UInt8(truncatingIfNeeded: $0) }
        stream.write(bytes)
        var taken = stream.takeData()
        XCTAssertEqual(bytes, [UInt8](taken))
        XCTAssertEqual(0, stream.count)
        XCTAssertEqual(0, stream.position)

        // The taken bytes belong to the Data, and the stream starts again.
        taken[0] = 0xFF
        stream.write(UInt8(7))
        XCTAssertEqual([7], [UInt8](stream.data))
        XCTAssertEqual(0xFF, taken.first)

        // When a copy of the stream shares the bytes, they're copied instead, and the copy keeps them.
        var shared = OutputDataStream()
        shared.write(bytes)
        let copy = shared
        var takenFromShared = shared.takeData()
        takenFromShared[0] = 0xEE
        XCTAssertEqual(bytes, [UInt8](copy.data))
        var empty = OutputDataStream()
        XCTAssertEqual(Data(), empty.takeData())
    }

    func testWriteUUID() {
        do {
            var stream = OutputDataStream()
            let uuid = UUID(uuidString: "E621E1F8-C36C-495A-93FC-0C247A3E6E5F")!
            stream.write(uuid)
            XCTAssertEqualHex([0xE6, 0x21, 0xE1, 0xF8, 0xC3, 0x6C, 0x49, 0x5A, 0x93, 0xFC, 0x0C, 0x24, 0x7A, 0x3E, 0x6E, 0x5F], [UInt8](stream.data))
        }
    }
}
