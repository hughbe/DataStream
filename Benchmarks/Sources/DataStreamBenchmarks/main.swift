//
//  main.swift
//
//  Times DataStream's common operations. Each benchmark runs five times and reports the fastest.
//  Run in release: swift run -c release --package-path Benchmarks
//

import DataStream
import Foundation

let n = 4_000_000
let bytes = (0..<(n * 8 + 64)).map { UInt8(truncatingIfNeeded: $0 &* 31 &+ 7) }
let data = Data(bytes)
/// Every result feeds this, so the optimiser can't drop the work.
var sink = 0

func benchmark(_ name: String, _ body: () throws -> Void) rethrows {
    var best = Double.infinity
    for _ in 0..<5 {
        let start = DispatchTime.now().uptimeNanoseconds
        try body()
        best = min(best, Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6)
    }
    print(name.padding(toLength: 44, withPad: " ", startingAt: 0), String(format: "%9.2f ms", best))
}

func utf16LittleEndian(_ string: String) -> [UInt8] {
    return string.utf16.flatMap { [UInt8(truncatingIfNeeded: $0), UInt8($0 >> 8)] }
}

// Integers
try benchmark("read UInt8 ×4M") { var s = DataStream(data); for _ in 0..<n { sink &+= Int(try s.read() as UInt8) } }
try benchmark("read UInt16 LE ×4M") { var s = DataStream(data); for _ in 0..<n { sink &+= Int(try s.read(endianess: .littleEndian) as UInt16) } }
try benchmark("read UInt32 LE ×4M") { var s = DataStream(data); for _ in 0..<n { sink &+= Int(try s.read(endianess: .littleEndian) as UInt32) } }
try benchmark("read UInt64 LE ×4M") { var s = DataStream(data); for _ in 0..<n { sink &+= Int(truncatingIfNeeded: try s.read(endianess: .littleEndian) as UInt64) } }
try benchmark("peek UInt32 LE ×4M") { let s = DataStream(data); for _ in 0..<n { sink &+= Int(try s.peek(endianess: .littleEndian) as UInt32) } }
try benchmark("read UInt32 LE from a slice ×4M") { var s = DataStream(slicing: DataStream(data), startIndex: 3, count: n * 4 + 8); for _ in 0..<n { sink &+= Int(try s.read(endianess: .littleEndian) as UInt32) } }
try benchmark("seek + read UInt32 LE ×4M") { var s = DataStream(data); for i in 0..<n { s.position = (i &* 7919) % (n * 4); sink &+= Int(try s.read(endianess: .littleEndian) as UInt32) } }
benchmark("failed read ×1M") { var s = DataStream([1, 2]); for _ in 0..<1_000_000 { if (try? s.read() as UInt64) == nil { sink &+= 1 } } }

// Bytes and streams
try benchmark("readBytes(16) ×1M") { var s = DataStream(data); for _ in 0..<1_000_000 { sink &+= try s.readBytes(count: 16).count } }
try benchmark("readBytes(4096) ×4k") { var s = DataStream(data); for _ in 0..<4_000 { sink &+= try s.readBytes(count: 4096).count } }
try benchmark("readDataStream(64) + 2 reads ×500k") { var s = DataStream(data); for _ in 0..<500_000 { var c = try s.readDataStream(count: 64); sink &+= Int(try c.read() as UInt32) &+ Int(try c.read() as UInt16) } }

// Making streams
let small = Array(bytes[0..<64])
let smallData = Data(small)
try benchmark("DataStream([UInt8] ×64) + 4 reads ×1M") { for _ in 0..<1_000_000 { var s = DataStream(small); for _ in 0..<4 { sink &+= Int(try s.read() as UInt32) } } }
try benchmark("DataStream(Data ×64) + 4 reads ×1M") { for _ in 0..<1_000_000 { var s = DataStream(smallData); for _ in 0..<4 { sink &+= Int(try s.read() as UInt32) } } }

// Strings
let ascii = DataStream(utf16LittleEndian("Re: Quarterly results for the team"))
let cjk = DataStream(utf16LittleEndian("采购成本为何居高不下呢？详细内容请查阅附件"))
try benchmark("peekString UTF-16LE ASCII (34) ×500k") { for _ in 0..<500_000 { sink &+= try ascii.peekString(count: ascii.count, encoding: .utf16LittleEndian)!.utf8.count } }
try benchmark("peekString UTF-16LE CJK (21) ×500k") { for _ in 0..<500_000 { sink &+= try cjk.peekString(count: cjk.count, encoding: .utf16LittleEndian)!.utf8.count } }

let asciiTerminated = DataStream(Array("Re: Quarterly results for the team".utf8) + [0])
let unicodeTerminated = DataStream(utf16LittleEndian("Re: Quarterly results for the team") + [0, 0])
try benchmark("peekAsciiString (34) ×500k") { var s = asciiTerminated; for _ in 0..<500_000 { sink &+= try s.peekAsciiString()!.utf8.count } }
try benchmark("peekUnicodeString LE (34) ×500k") { var s = unicodeTerminated; for _ in 0..<500_000 { sink &+= try s.peekUnicodeString(endianess: .littleEndian)!.utf8.count } }

// Hex
let binary = Data(bytes[0..<750])
benchmark("hexString of 750 bytes ×2k") { for _ in 0..<2_000 { sink &+= binary.hexString.utf8.count } }
benchmark("UInt32.hexString ×1M") { for i in 0..<1_000_000 { sink &+= UInt32(truncatingIfNeeded: i).hexString.utf8.count } }

// Writing
benchmark("write UInt32 LE ×1M") { var o = OutputDataStream(); for i in 0..<1_000_000 { o.write(UInt32(truncatingIfNeeded: i), endianess: .littleEndian) }; sink &+= o.count }
benchmark("write [UInt8](16) ×250k") { var o = OutputDataStream(); for _ in 0..<250_000 { o.write(small[0..<16].map { $0 }) }; sink &+= o.count }
let block = Data(repeating: 0x5A, count: 4096)
benchmark("write Data(4 KB) ×25k") { var o = OutputDataStream(); for _ in 0..<25_000 { o.write(block) }; sink &+= o.count }
benchmark("write [UInt32] LE (1M values)") { var o = OutputDataStream(); o.write(Array(repeating: UInt32(7), count: 1_000_000), endianess: .littleEndian); sink &+= o.count }
benchmark("write zeros to 512-byte multiples ×100k") { var o = OutputDataStream(); for _ in 0..<100_000 { o.write(UInt8(1)); o.writeZeros(toMultipleOf: 512) }; sink &+= o.count }
benchmark("overwrite UInt32 LE ×100k") {
    var o = OutputDataStream(data: Data(count: 400_000))
    for i in 0..<100_000 { o.write(UInt32(truncatingIfNeeded: i), endianess: .littleEndian) }
    sink &+= o.count
}

print("(checksum \(sink))")
