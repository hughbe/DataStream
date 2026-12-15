import Foundation
import XCTest
@testable import DataStream

final class TerminatedStringTests: XCTestCase {
    /// What the readers returned before they scanned memory directly: the bytes before the
    /// terminator, decoded by Foundation. nil means it threw.
    private func referenceAscii(_ bytes: ArraySlice<UInt8>) -> String?? {
        guard let end = bytes.firstIndex(of: 0) else {
            return nil
        }
        return .some(end == bytes.startIndex ? "" : String(data: Data(bytes[bytes.startIndex..<end]), encoding: .ascii))
    }

    private func referenceUnicode(_ bytes: ArraySlice<UInt8>, _ endianess: Endianess) -> (String?, Int)? {
        var units = 0
        while true {
            let offset = bytes.startIndex + units * 2
            guard offset + 1 < bytes.endIndex else {
                return nil
            }
            if bytes[offset] == 0 && bytes[offset + 1] == 0 {
                break
            }
            units += 1
        }
        if units == 0 {
            return ("", 0)
        }
        let encoding: String.Encoding = endianess == .littleEndian ? .utf16LittleEndian : endianess == .bigEndian ? .utf16BigEndian : .utf16
        let data = Data(bytes[bytes.startIndex..<(bytes.startIndex + units * 2)])
        return (String(data: data, encoding: encoding), units)
    }

    /// `try?` would flatten a thrown error and a nil result together.
    private func attempt(_ body: () throws -> String?) -> String?? {
        do {
            return .some(try body())
        } catch {
            return .none
        }
    }

    func testMatchesFoundation() {
        #if !canImport(Darwin) && !compiler(>=6.0)
        // Before Swift 6, Foundation on Linux (swift-corelibs-foundation) decodes malformed UTF-16 differently from
        // Apple's: it returns nil for an unpaired surrogate instead of U+FFFD. DataStream follows Apple's Foundation,
        // which Swift 6 and later use on Linux too, so only the ASCII strings are compared there.
        let compareUTF16 = false
        #else
        let compareUTF16 = true
        #endif
        var generator = SystemRandomNumberGenerator()
        let pieces: [[UInt8]] = [[0x41], [0x7A], [0x00], [0x00, 0x00], [0xFF], [0x80], [0xD8, 0x3D], [0x3D, 0xD8], [0xDE, 0x00], [0x00, 0xDE], [0xFE, 0xFF], [0xFF, 0xFE], [0x4E, 0x2D], [0x2D, 0x4E]]
        for _ in 0..<20_000 {
            var bytes: [UInt8] = []
            for _ in 0..<Int.random(in: 0..<12, using: &generator) {
                bytes += Bool.random(using: &generator) ? pieces.randomElement(using: &generator)! : [UInt8.random(in: 0...255, using: &generator)]
            }
            let prefix = Int.random(in: 0...min(3, bytes.count), using: &generator)
            let slice = bytes[prefix...]
            let full = DataStream(bytes)
            let stream = DataStream(slicing: full, startIndex: prefix, count: bytes.count - prefix)

            do {
                var s = stream
                let expected = referenceAscii(slice)
                let peeked = attempt { try s.peekAsciiString() }
                XCTAssertEqual(expected, peeked, "\(bytes) from \(prefix)")
                XCTAssertEqual(0, s.position)
                let read = attempt { try s.readAsciiString() }
                XCTAssertEqual(expected, read)
                if let end = slice.firstIndex(of: 0) {
                    XCTAssertEqual(end - prefix + 1, s.position)
                } else {
                    XCTAssertEqual(0, s.position, "a failed read must not move")
                }
            }

            for endianess in [Endianess.littleEndian, .bigEndian, .systemDefault] where compareUTF16 {
                var s = stream
                let expected = referenceUnicode(slice, endianess)
                let expectedString: String?? = expected.map { $0.0 }
                let peeked = attempt { try s.peekUnicodeString(endianess: endianess) }
                XCTAssertEqual(expectedString, peeked, "\(bytes) from \(prefix) \(endianess)")
                XCTAssertEqual(0, s.position)
                let read = attempt { try s.readUnicodeString(endianess: endianess) }
                XCTAssertEqual(expectedString, read)
                XCTAssertEqual(expected.map { ($0.1 + 1) * 2 } ?? 0, s.position)
            }
        }
    }
}
