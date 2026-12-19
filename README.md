# DataStream

Fast, bounds-checked reading of binary data in Swift.

`DataStream` reads integers, floats, bytes and strings from `Data` or `[UInt8]`, moving forward as it goes. Every read checks it stays inside the data and throws instead of reading past the end, so malformed files can't crash your parser. The read paths are `@inlinable`, so a read in your module compiles down to a bounds check and a load.

`OutputDataStream` does the reverse: it writes values into `Data`.

## Installation

Add DataStream to your `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/hughbe/DataStream", from: "2.1.0"),
],
targets: [
    .target(name: "MyTarget", dependencies: ["DataStream"]),
]
```

## Reading

```swift
import DataStream

var stream = DataStream(data)               // or DataStream([UInt8])

let magic: UInt32 = try stream.read(endianess: .littleEndian)
let version: UInt16 = try stream.read(endianess: .bigEndian)
let flags: UInt8 = try stream.read()
let scale = try stream.readFloat(endianess: .littleEndian)
let header = try stream.readBytes(count: 16)                 // [UInt8]
let offsets: [UInt32] = try stream.readArray(count: 4, endianess: .littleEndian)

let next: UInt16 = try stream.peek(endianess: .littleEndian) // read without moving
try stream.skip(count: 8)
```

Most file formats fix their byte order, so pass `.littleEndian` or `.bigEndian`. The default, `.systemDefault`, uses whatever the machine running the code uses.

### Strings

```swift
let name = try stream.readString(count: 20, encoding: .utf16LittleEndian) // String?, nil if invalid
let title = try stream.readAsciiString()                                  // up to a 0x00 terminator
let path = try stream.readUnicodeString(endianess: .littleEndian)         // up to a 0x0000 terminator
```

`readString` gives the same result as `String(bytes:encoding:)`. UTF-16 with an explicit byte order is decoded directly, without going through Foundation, which is several times faster.

### Moving around and slicing

```swift
try stream.seek(to: offset)          // throws if offset is outside the stream
stream.position                      // where the next read starts
stream.remainingCount                // bytes left

var record = try stream.readDataStream(count: 64)            // a stream over the next 64 bytes
var block = DataStream(slicing: stream, startIndex: 512, count: 4096)
```

Slices share the bytes they come from, so they cost nothing to make. Reads from a slice can't go outside it.

Setting `position` directly traps when the value is out of range, so use `seek(to:)` for offsets read from the data itself.

### Without copying

```swift
let payload = try stream.readData(count: length)   // Data
let sum = try stream.readUnsafeBytes(count: length) { bytes in
    bytes.reduce(0) { $0 &+ Int($1) }               // borrow the bytes, valid only in the closure
}
```

A stream made from `Data` of 16 KB or more shares that data's buffer, including a memory-mapped file's (`Data(contentsOf: url, options: .alwaysMapped)`). `readData` and `remainingData` then return slices of it rather than copies. Smaller inputs and arrays are copied once into the stream's own storage, which is cheaper than sharing them.

### Errors

A read that would go past the end throws `DataStreamError.noSpace(position:count:)` and leaves the position where it was. Negative counts throw the same error.

## Writing

`OutputDataStream` writes values into a buffer that grows as needed.

```swift
var output = OutputDataStream(capacity: 4096)
output.write(UInt32(0x1234), endianess: .littleEndian)
output.write([0x01, 0x02])
output.write([1, 2, 3] as [UInt16], endianess: .littleEndian)
output.write("name", encoding: .utf8)
output.writeZeros(toMultipleOf: 512)
let data = output.takeData()
```

Each write puts its bytes at `position` and moves past them. Bytes already there are replaced, as when writing to a file, and a write that runs past the end makes the buffer longer. To fill in a length or offset after writing what follows it, set `position` back and write it.

`data` returns a copy of the bytes. `takeData()` returns them without copying and empties the stream, which saves a copy of a large buffer when you've finished writing.

## Bit fields

```swift
var bits: BitFieldReader<UInt16> = try stream.readBits(endianess: .littleEndian)
let isSet = bits.readBit()
let kind = bits.readBits(count: 3)
```

## Finding text in bytes

`TextRun.runs(in:minimumLength:)` finds runs of printable text in bytes that aren't otherwise read as text, such as the unused space in a file. It finds UTF-16 little-endian text with characters below U+2000, and single-byte text read as Windows-1252.

```swift
for run in TextRun.runs(in: unusedBytes) {
    print(run.range, run.encoding, run.string)
}
```

Random bytes can read as characters too, so a UTF-16 run ends where its script changes, and runs that don't look like written text are dropped. The rules are in the method's documentation.

## Performance

Streams are cheap to copy and can be read from several threads at once, as long as each thread has its own copy. Measured on an Apple Silicon Mac against 2.0.5:

| Operation | 2.0.5 | 2.1.0 | Speedup |
|---|---|---|---|
| Read `UInt32`, ×4M | 117.1 ms | 3.0 ms | 38× |
| Read `UInt32` from a slice, ×4M | 106.9 ms | 1.8 ms | 58× |
| Failed read, ×1M | 49.7 ms | 1.0 ms | 51× |
| `readDataStream(64)` and 2 reads, ×500k | 28.0 ms | 1.1 ms | 27× |
| `readBytes(count: 16)`, ×1M | 208.6 ms | 74.7 ms | 2.8× |
| `DataStream([UInt8])` of 64 bytes and 4 reads, ×1M | 199.4 ms | 51.8 ms | 3.8× |
| UTF-16LE string of 34 ASCII characters, ×500k | 231.1 ms | 56.5 ms | 4.1× |
| UTF-16LE string of 21 CJK characters, ×500k | 228.8 ms | 79.3 ms | 2.9× |

And against 2.1.0:

| Operation | 2.1.0 | 2.1.1 | Speedup |
|---|---|---|---|
| `readAsciiString()` of 34 characters, ×500k | 70.1 ms | 18.8 ms | 3.7× |
| `readUnicodeString(endianess: .littleEndian)` of 34 characters, ×500k | 109.2 ms | 38.8 ms | 2.8× |
| `hexString` of 750 bytes, ×2k | 280.6 ms | 9.5 ms | 29× |
| `UInt32.hexString`, ×1M | 484.5 ms | 41.9 ms | 12× |
| Write `UInt32`, ×1M | 21.0 ms | 10.9 ms | 1.9× |

And in a debug build, where nothing is specialised, against 2.1.1 (little-endian reads of aligned values; best of 5 runs):

| Operation | 2.1.1 | 2.1.2 | Speedup |
|---|---|---|---|
| Read `UInt8`, ×1M | 84.5 ms | 53.7 ms | 1.6× |
| Read `UInt16`, ×512k | 44.7 ms | 27.6 ms | 1.6× |
| Read `Int32`, ×256k | 21.7 ms | 13.4 ms | 1.6× |
| Read `UInt64`, ×128k | 10.6 ms | 6.4 ms | 1.7× |

Unaligned reads of wider values take the same time as before, and release builds are no slower.

Writing, against 2.1.4:

| Operation | 2.1.4 | 2.1.5 | Speedup |
|---|---|---|---|
| Write `UInt32`, ×1M | 33.2 ms | 2.9 ms | 11× |
| Write `[UInt8]` of 16 bytes, ×250k | 40.9 ms | 30.1 ms | 1.4× |
| Write `Data` of 4 KB, ×25k | 56.5 ms | 38.3 ms | 1.5× |
| Overwrite `UInt32` in 400 KB, ×100k | 6,170 ms | 0.24 ms | 25,000× |

The last row compares different operations. 2.1.4 inserted each value and moved the bytes after it, where 2.1.5 replaces bytes in place.

To run the benchmarks yourself:

```bash
swift run -c release --package-path Benchmarks
```

To compare with another version, check it out and copy `Benchmarks/` into it. Remove the benchmarks of APIs that version doesn't have: writing arrays of integers and writing zeros were added in 2.1.5.

## Testing

```bash
swift test
```

## License

MIT. See [LICENSE](LICENSE).
