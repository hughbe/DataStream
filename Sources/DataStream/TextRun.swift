//
//  TextRun.swift
//  DataStream
//
//  Finds runs of text in bytes that aren't otherwise read as text, such as unused space in a file.
//

import Foundation

/// A run of printable characters found in bytes that aren't otherwise read as text.
public struct TextRun: Hashable, Sendable {
    public enum Encoding: Hashable, Sendable {
        /// Two bytes for each character, low byte first: how Unicode files store strings.
        case utf16LittleEndian
        /// One byte for each character: how ANSI files store strings.
        case singleByte
    }

    /// Where the run is in the bytes.
    public let range: Range<Int>
    public let encoding: Encoding
    public let string: String

    /// The runs of at least `minimumLength` printable characters in `bytes`, by where they start. A byte in a UTF-16
    /// run isn't also counted in a single-byte run.
    ///
    /// UTF-16 runs are limited to characters below U+2000, which covers Latin, Greek, Cyrillic, Hebrew, Arabic and
    /// the Indic and Thai scripts. Two printable single-byte characters read as one UTF-16 character are always
    /// U+2020 or above, so this keeps single-byte text from being read as UTF-16. Chinese, Japanese and Korean text
    /// isn't found.
    ///
    /// Other bytes can also read as characters below U+2000, so a UTF-16 run ends where its characters change from one
    /// script to another, apart from ASCII and Latin-1 punctuation, which any script's text can contain. A Latin run is
    /// kept only if at least half its characters are ASCII and at most one in five is a combining accent. A Greek run is
    /// kept only if at least half its characters are ASCII or basic Greek letters. A run with no ASCII whose characters
    /// rise from first to last is dropped, because table rows of rising offsets read that way. A single-byte run is kept
    /// only if at least half its bytes are printable ASCII and one of them is a letter.
    ///
    /// Compressed and encrypted data contains many short runs of printable bytes by chance. Where a 512-byte block uses
    /// nearly as many different byte values as random data would, a single-byte run ends at the first byte that isn't
    /// ASCII, and is kept only if it has at least 12 characters.
    public static func runs(in bytes: Data, minimumLength: Int = 4) -> [TextRun] {
        let minimumLength = max(minimumLength, 1)
        return bytes.withUnsafeBytes { (buffer: UnsafeRawBufferPointer) -> [TextRun] in
            let bytes = buffer.bindMemory(to: UInt8.self)
            let count = bytes.count
            func isPrintable(_ value: UInt32) -> Bool {
                // Tab, line feed, carriage return, and characters from the space up, less DEL and the C1 controls.
                return value == 0x09 || value == 0x0A || value == 0x0D || (value >= 0x20 && value != 0x7F && !(0x80 ..< 0xA0).contains(value) && !(0xD800 ..< 0xE000).contains(value) && value != 0xFFFE && value != 0xFFFF)
            }

            // The script a UTF-16 character belongs to, or nil for ASCII and Latin-1 punctuation, which any script's
            // text can contain. Scripts other than Latin, Greek and Cyrillic are told apart by 128-character block.
            let latin: UInt32 = 1
            let greek: UInt32 = 2
            func scriptOf(_ value: UInt32) -> UInt32? {
                switch value {
                case ..<0xC0: return nil
                case ..<0x250, 0x300 ..< 0x370, 0x1E00 ..< 0x1F00: return latin
                case 0x370 ..< 0x400, 0x1F00 ..< 0x2000: return greek
                case 0x400 ..< 0x530: return 3
                default: return 0x100 + (value >> 7)
                }
            }

            var runs: [TextRun] = []
            var covered = [Bool](repeating: false, count: count)
            // UTF-16 runs, at even and odd starting offsets.
            for phase in 0 ..< 2 {
                var start: Int? = nil
                var scalars = String.UnicodeScalarView()
                var script: UInt32? = nil
                var asciiCount = 0
                var markCount = 0
                var basicGreekCount = 0
                var rising = true
                var offset = phase
                func finish(at end: Int) {
                    if let first = start, scalars.count >= minimumLength, script != latin || (asciiCount * 2 >= scalars.count && markCount * 5 <= scalars.count),
                       script != greek || (asciiCount + basicGreekCount) * 2 >= scalars.count,
                       asciiCount > 0 || !rising {
                        runs.append(TextRun(range: first ..< end, encoding: .utf16LittleEndian, string: String(scalars)))
                        for index in first ..< end {
                            covered[index] = true
                        }
                    }
                    start = nil
                    scalars = String.UnicodeScalarView()
                    script = nil
                    asciiCount = 0
                    markCount = 0
                    basicGreekCount = 0
                    rising = true
                }
                while offset + 1 < count {
                    let value = UInt32(bytes[offset]) | UInt32(bytes[offset + 1]) << 8
                    if value < 0x2000, isPrintable(value), !covered[offset], let scalar = Unicode.Scalar(value) {
                        if let valueScript = scriptOf(value) {
                            if let current = script, current != valueScript {
                                finish(at: offset)
                            }
                            script = valueScript
                        }
                        if start == nil {
                            start = offset
                        }
                        if let last = scalars.last, last.value >= value {
                            rising = false
                        }
                        scalars.append(scalar)
                        if value < 0x80 {
                            asciiCount += 1
                        } else if (0x300 ..< 0x370).contains(value) {
                            markCount += 1
                        } else if (0x370 ..< 0x400).contains(value) {
                            basicGreekCount += 1
                        }
                    } else {
                        finish(at: offset)
                    }
                    offset += 2
                }
                finish(at: offset)
            }
            // Whether each 512-byte block looks like random data. A block of n random bytes has about
            // 256 * (1 - e^(-n/256)) different values. Text and most binary structures have far fewer.
            let blockSize = 512
            let looksRandom: [Bool] = stride(from: 0, to: count, by: blockSize).map { blockStart in
                let blockEnd = min(blockStart + blockSize, count)
                guard blockEnd - blockStart >= 64 else {
                    return false
                }
                var seen: (UInt64, UInt64, UInt64, UInt64) = (0, 0, 0, 0)
                for offset in blockStart ..< blockEnd {
                    let byte = bytes[offset]
                    let bit: UInt64 = 1 << UInt64(byte & 63)
                    switch byte >> 6 {
                    case 0: seen.0 |= bit
                    case 1: seen.1 |= bit
                    case 2: seen.2 |= bit
                    default: seen.3 |= bit
                    }
                }
                let distinct = seen.0.nonzeroBitCount + seen.1.nonzeroBitCount + seen.2.nonzeroBitCount + seen.3.nonzeroBitCount
                let expected = 256 * (1 - exp(-Double(blockEnd - blockStart) / 256))
                return Double(distinct) >= expected * 0.85
            }

            // Single-byte runs in what's left. Bytes from 0x80 are read as Windows-1252.
            var start: Int? = nil
            var printableASCIICount = 0
            var hasLetter = false
            func finish(at end: Int) {
                if let first = start, end - first >= (looksRandom[first / blockSize] ? max(minimumLength, 12) : minimumLength),
                   printableASCIICount * 2 >= end - first, hasLetter {
                    let decoded = String(data: Data(bytes[first ..< end]), encoding: .windowsCP1252) ?? ""
                    runs.append(TextRun(range: first ..< end, encoding: .singleByte, string: decoded))
                }
                start = nil
                printableASCIICount = 0
                hasLetter = false
            }
            for offset in 0 ..< count {
                let byte = bytes[offset]
                if !covered[offset], (byte < 0x80 && isPrintable(UInt32(byte))) || (byte >= 0xA0 && !looksRandom[offset / blockSize]) {
                    if start == nil {
                        start = offset
                    }
                    if (0x20 ..< 0x7F).contains(byte) {
                        printableASCIICount += 1
                        hasLetter = hasLetter || (0x41 ... 0x5A).contains(byte) || (0x61 ... 0x7A).contains(byte)
                    }
                } else {
                    finish(at: offset)
                }
            }
            finish(at: count)
            return runs.sorted { $0.range.lowerBound < $1.range.lowerBound }
        }
    }
}
