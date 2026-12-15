import Foundation
import XCTest
@testable import DataStream

final class StringTests: XCTestCase {
    private struct SeededGenerator: RandomNumberGenerator {
        var state: UInt64

        mutating func next() -> UInt64 {
            state &+= 0x9E3779B97F4A7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
            z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
            return z ^ (z >> 31)
        }
    }

    /// The UTF-16 fast path must give exactly what `String(bytes:encoding:)` gives: the same
    /// string, or nil for the same inputs.
    func testUTF16MatchesFoundation() throws {
        #if !canImport(Darwin) && !compiler(>=6.0)
        // Before Swift 6, Foundation on Linux (swift-corelibs-foundation) decodes malformed UTF-16 differently from
        // Apple's: it returns nil for an unpaired surrogate instead of U+FFFD. DataStream follows Apple's Foundation,
        // which Swift 6 and later use on Linux too.
        throw XCTSkip("String(bytes:encoding:) handles malformed UTF-16 differently before Swift 6 on Linux")
        #endif

        // Code units that hit every case: ASCII, NUL, BMP, both surrogate halves, byte order marks.
        let interesting: [UInt16] = [0x0000, 0x0041, 0x007F, 0x0080, 0x00E9, 0x4E2D, 0xD7FF, 0xD800, 0xD83D, 0xDBFF,
                                     0xDC00, 0xDE00, 0xDFFF, 0xE000, 0xFEFF, 0xFFFE, 0xFFFF]
        var generator = SeededGenerator(state: 1)
        var nils = 0
        for _ in 0..<20_000 {
            var units: [UInt16] = []
            for _ in 0..<Int.random(in: 0...12, using: &generator) {
                units.append(Bool.random(using: &generator)
                    ? interesting.randomElement(using: &generator)!
                    : UInt16.random(in: 0...0xFFFF, using: &generator))
            }
            if Int.random(in: 0..<4, using: &generator) == 0 {
                units = units.map { $0 & 0x7F }
            }

            for encoding in [String.Encoding.utf16LittleEndian, .utf16BigEndian] {
                var bytes = units.flatMap { unit -> [UInt8] in
                    let ordered = encoding == .utf16LittleEndian ? unit.littleEndian : unit.bigEndian
                    return withUnsafeBytes(of: ordered) { [UInt8]($0) }
                }
                if Bool.random(using: &generator) {
                    bytes.append(UInt8.random(in: 0...255, using: &generator))
                }

                let expected = String(bytes: bytes, encoding: encoding)
                var stream = DataStream(bytes)
                XCTAssertEqual(expected, try stream.peekString(count: bytes.count, encoding: encoding), "\(bytes) \(encoding)")
                XCTAssertEqual(expected?.unicodeScalars.map(\.value), try stream.readString(count: bytes.count, encoding: encoding)?.unicodeScalars.map(\.value))
                XCTAssertEqual(bytes.count, stream.position)
                if expected == nil {
                    nils += 1
                }
            }
        }

        // The inputs must exercise both outcomes.
        XCTAssertGreaterThan(nils, 1_000)
        XCTAssertLessThan(nils, 30_000)
    }

    func testOtherEncodingsStillUseFoundation() throws {
        let bytes: [UInt8] = [0x63, 0x61, 0x66, 0xE9]
        var stream = DataStream(bytes)
        XCTAssertNil(try stream.peekString(count: 4, encoding: .utf8))
        XCTAssertEqual("café", try stream.peekString(count: 4, encoding: .isoLatin1))
        XCTAssertEqual("caf", try stream.readString(count: 3, encoding: .ascii))
        XCTAssertEqual(3, stream.position)
    }
}
