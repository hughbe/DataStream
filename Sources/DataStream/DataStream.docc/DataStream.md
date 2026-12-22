# ``DataStream``

Fast, bounds-checked reading and writing of binary data.

## Overview

``DataStream`` reads integers, floating-point numbers, bytes and strings from `Data` or `[UInt8]`, moving forward as it goes. Every read checks that it stays inside the data and throws ``DataStreamError/noSpace(position:count:)`` instead of reading past the end, so a malformed file can't crash a parser built on it.

```swift
var stream = DataStream(data)

let magic: UInt32 = try stream.read(endianess: .littleEndian)
let version: UInt16 = try stream.read(endianess: .bigEndian)
let name = try stream.readString(count: 20, encoding: .utf16LittleEndian)
var record = try stream.readDataStream(count: 64)
```

A slice, made with ``DataStream/readDataStream(count:)`` or ``DataStream/init(slicing:startIndex:count:)``, shares the bytes it comes from and can't read outside them. A stream made from `Data` of 16 KB or more shares that data's buffer, including a memory-mapped file's, so ``DataStream/readData(count:)`` returns slices rather than copies.

``OutputDataStream`` does the reverse, writing values into a buffer that grows as needed. A write replaces the bytes at the stream's position, as when writing to a file.

A ``DataStream`` is a value: copies read independently, and it is `Sendable`, so copies can be read on several threads at once.

## Topics

### Reading

- ``DataStream``
- ``DataStreamError``
- ``Endianess``

### Reading bit fields

- ``BitFieldReader``

### Writing

- ``OutputDataStream``

### Finding text

- ``TextRun``
