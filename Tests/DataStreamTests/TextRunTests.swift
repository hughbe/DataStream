//
//  TextRunTests.swift
//  DataStreamTests
//

import DataStream
import XCTest

final class TextRunTests: XCTestCase {
    func testTextRunsFindsUTF16AndSingleByteText() {
        var bytes = Data([1, 0])
        bytes += "Hello".data(using: .utf16LittleEndian)!
        bytes += Data([0x00, 0x00])
        bytes += "World!".data(using: .ascii)!
        bytes += Data([0x00])
        let runs = TextRun.runs(in: bytes, minimumLength: 4)
        XCTAssertEqual(runs.map(\.string), ["Hello", "World!"])
        XCTAssertEqual(runs.map(\.encoding), [.utf16LittleEndian, .singleByte])
        XCTAssertEqual(runs.first?.range, 2 ..< 12)
    }

    /// Bytes that read as characters from several scripts, or as Latin letters with few ASCII ones among them, aren't
    /// text. Words in one script, and Latin words with some accented letters, are.
    func testTextRunsKeepToOneScript() {
        func utf16(_ values: [UInt16]) -> Data {
            var data = Data()
            for value in values {
                data += Data([UInt8(value & 0xFF), UInt8(value >> 8)])
            }
            return data
        }
        // ẁềộứỹ: Latin letters with no ASCII ones, as in the slack space of the nromanoff sample.
        XCTAssertEqual(TextRun.runs(in: utf16([0x1E81, 0x1EC1, 0x1ED9, 0x1EE9, 0x1EF9]) + Data([0, 0])).count, 0)
        // Hȯṻŵ written as letters each followed by a combining accent.
        XCTAssertEqual(TextRun.runs(in: utf16([0x48, 0x6F, 0x307, 0x75, 0x304, 0x308, 0x77, 0x302])).count, 0)
        // Rising values that read as Greek Extended letters, as in a table's row data.
        XCTAssertEqual(TextRun.runs(in: utf16([0x1F2C, 0x1F42, 0x1F52, 0x1F62])).count, 0)
        // The same in the Ethiopic block, as in the Outlook 97 sample.
        XCTAssertEqual(TextRun.runs(in: utf16([0x121C, 0x1227, 0x122F, 0x123A, 0x1242])).count, 0)
        // Carriage returns between symbols.
        XCTAssertEqual(TextRun.runs(in: Data([0x0D, 0xA2, 0x0D, 0xB2, 0x0D, 0xB0])).count, 0)
        // Greek, then Cyrillic, then Hebrew characters, two of each.
        XCTAssertEqual(TextRun.runs(in: utf16([0x03B1, 0x03B2, 0x0430, 0x0431, 0x05D0, 0x05D1])).count, 0)
        XCTAssertEqual(TextRun.runs(in: "Příliš žluťoučký kůň".data(using: .utf16LittleEndian)!).map(\.string),
                       ["Příliš žluťoučký kůň"])
        let words = "Café crème, Привет «мир», Ελληνικά"
        XCTAssertEqual(TextRun.runs(in: Data([0xFF, 0xFF]) + words.data(using: .utf16LittleEndian)!).map(\.string),
                       ["Café crème, ", "Привет «мир», ", "Ελληνικά"])
    }

    /// Compressed data has short runs of printable bytes by chance. Only longer ASCII text is found in it.
    func testTextRunsInRandomBytes() {
        // A fixed sequence (xorshift64), so the test reads the same bytes each time.
        var state: UInt64 = 0x9E37_79B9_7F4A_7C15
        var bytes = Data((0 ..< 65_536).map { _ in
            state ^= state << 13
            state ^= state >> 7
            state ^= state << 17
            return UInt8(truncatingIfNeeded: state >> 32)
        })
        let before = TextRun.runs(in: bytes).filter { $0.encoding == .singleByte }.count
        XCTAssertLessThan(before, 5)

        let text = Data("\0endstream endobj\0".utf8)
        bytes.replaceSubrange(10_000 ..< 10_000 + text.count, with: text)
        XCTAssertTrue(TextRun.runs(in: bytes).contains { $0.string == "endstream endobj" })

        // Short and accented text is still found in bytes that don't look random.
        let plain = Data(count: 512) + Data([0xE9, 0x74, 0x75, 0x64, 0x65]) + Data(count: 512)
        XCTAssertEqual(TextRun.runs(in: plain).map(\.string), ["étude"])
    }
}
