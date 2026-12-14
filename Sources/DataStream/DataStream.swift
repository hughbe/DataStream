//
//  DataStream.swift
//
//
//  Created by Hugh Bellamy on 20/07/2020.
//
//

import Foundation

public enum DataStreamError: Error {
    case noSpace(position: Int, count: Int)
}

/// Reads values from bytes, moving forward as it goes.
///
/// Every read is bounds-checked and throws `DataStreamError.noSpace` rather than reading past the
/// end. The hot paths are `@inlinable`, so reads in other modules are specialised and inlined: a
/// fixed-width integer read is a bounds check and an unaligned load.
public struct DataStream {
    /// The bytes, shared by every stream sliced from the same data.
    @usableFromInline
    internal let storage: Storage
    /// `storage`'s first byte, cached so reads don't go through the class. Only use it inside
    /// `withExtendedLifetime(storage)`, which keeps the bytes alive.
    @usableFromInline
    internal let base: UnsafeRawPointer
    /// The offset in `storage` of this stream's first byte.
    public let startIndex: Int
    /// The number of bytes in this stream.
    public let count: Int
    /// The offset in `storage` of the next byte to read.
    @usableFromInline
    internal var _actualPosition: Int

    public init(_ buffer: [UInt8]) {
        self.init(storage: Storage.make(buffer), startIndex: 0, count: buffer.count)
    }

    public init(_ data: [UInt8], startIndex: Int, count: Int) {
        precondition(startIndex >= 0)
        precondition(count >= 0)
        precondition(startIndex <= data.count - count)

        self.init(storage: Storage.make(data), startIndex: startIndex, count: count)
    }

    @inlinable
    public init(slicing dataStream: DataStream, startIndex: Int, count: Int) {
        precondition(startIndex >= 0)
        precondition(count >= 0)
        precondition(startIndex <= dataStream.count - count)

        self.storage = dataStream.storage
        self.base = dataStream.base
        self.startIndex = dataStream.startIndex + startIndex
        self.count = count
        self._actualPosition = dataStream.startIndex + startIndex
    }

    public init(_ data: Data) {
        self.init(data, startIndex: 0, count: data.count)
    }

    public init(_ data: Data, startIndex: Int, count: Int) {
        precondition(startIndex >= 0)
        precondition(count >= 0)
        precondition(startIndex <= data.count - count)

        self.init(storage: Storage.make(data), startIndex: startIndex, count: count)
    }

    @inlinable
    internal init(storage: Storage, startIndex: Int, count: Int) {
        self.storage = storage
        self.base = storage.base
        self.startIndex = startIndex
        self.count = count
        self._actualPosition = startIndex
    }

    @inlinable
    public var position: Int {
        get { _actualPosition - startIndex }
        set {
            precondition(newValue >= 0 && newValue <= count)
            _actualPosition = newValue + startIndex
        }
    }

    @inlinable
    public var remainingCount: Int { count - position }

    /// The unread bytes. For a stream made from large `Data` this shares its storage.
    public var remainingData: Data { storage.data(offset: _actualPosition, count: remainingCount) }

    /// Moves to `position`, throwing if it's outside the stream. Setting `position` directly traps
    /// instead, so use this for offsets read from the data.
    @inlinable
    public mutating func seek(to position: Int) throws {
        guard position >= 0 && position <= count else {
            throw DataStream.noSpace(position: position, count: 0)
        }

        _actualPosition = position + startIndex
    }

    /// Moves forward `count` bytes.
    @inlinable
    public mutating func skip(count: Int) throws {
        try checkSpace(count)
        _actualPosition += count
    }

    // MARK: - Fixed-width values

    @inlinable
    public mutating func read<T>(endianess: Endianess = .systemDefault) throws -> T where T: FixedWidthInteger {
        let value: T = try peek(endianess: endianess)
        _actualPosition += MemoryLayout<T>.size
        return value
    }

    @inlinable
    public func peek<T>(endianess: Endianess = .systemDefault) throws -> T where T: FixedWidthInteger {
        let value = try peek(type: T.self)
        // A single byte has no byte order. Returning early skips a generic conversion that, in a debug
        // build, costs more than the read.
        if MemoryLayout<T>.size == 1 {
            return value
        }

        switch endianess {
        case .systemDefault:
            return value
        case .littleEndian:
            return T(littleEndian: value)
        case .bigEndian:
            return T(bigEndian: value)
        }
    }

    @inlinable
    public mutating func readBits<T>(endianess: Endianess = .systemDefault) throws -> BitFieldReader<T> where T: FixedWidthInteger {
        return BitFieldReader(rawValue: try read(endianess: endianess))
    }

    @inlinable
    public func peekBits<T>(endianess: Endianess = .systemDefault) throws -> BitFieldReader<T> where T: FixedWidthInteger {
        return BitFieldReader(rawValue: try peek(endianess: endianess))
    }

    @inlinable
    public mutating func readFloat(endianess: Endianess = .systemDefault) throws -> Float {
        return Float(bitPattern: try read(endianess: endianess))
    }

    @inlinable
    public func peekFloat(endianess: Endianess = .systemDefault) throws -> Float {
        return Float(bitPattern: try peek(endianess: endianess))
    }

    @inlinable
    public mutating func readDouble(endianess: Endianess = .systemDefault) throws -> Double {
        return Double(bitPattern: try read(endianess: endianess))
    }

    @inlinable
    public func peekDouble(endianess: Endianess = .systemDefault) throws -> Double {
        return Double(bitPattern: try peek(endianess: endianess))
    }

    /// Reads `count` integers.
    @inlinable
    public mutating func readArray<T>(count: Int, endianess: Endianess = .systemDefault) throws -> [T] where T: FixedWidthInteger {
        let result: [T] = try peekArray(count: count, endianess: endianess)
        _actualPosition += count * MemoryLayout<T>.size
        return result
    }

    /// Reads `count` integers without moving.
    @inlinable
    public func peekArray<T>(count: Int, endianess: Endianess = .systemDefault) throws -> [T] where T: FixedWidthInteger {
        let (byteCount, overflow) = count.multipliedReportingOverflow(by: MemoryLayout<T>.size)
        guard count >= 0 && !overflow else {
            throw DataStream.noSpace(position: position, count: count)
        }
        try checkSpace(byteCount)

        let source = base + _actualPosition
        return withExtendedLifetime(storage) { [T](unsafeUninitializedCapacity: count) { buffer, initializedCount in
            if count > 0 {
                UnsafeMutableRawPointer(buffer.baseAddress!).copyMemory(from: source, byteCount: byteCount)
            }
            switch endianess {
            case .systemDefault:
                break
            case .littleEndian:
                for i in 0..<count {
                    buffer[i] = T(littleEndian: buffer[i])
                }
            case .bigEndian:
                for i in 0..<count {
                    buffer[i] = T(bigEndian: buffer[i])
                }
            }
            initializedCount = count
        } }
    }

    // MARK: - Bytes

    @inlinable
    public mutating func readBytes(count: Int) throws -> [UInt8] {
        let result = try peekBytes(count: count)
        _actualPosition += count
        return result
    }

    @inlinable
    public func peekBytes(count: Int) throws -> [UInt8] {
        try checkSpace(count)

        let source = base + _actualPosition
        return withExtendedLifetime(storage) { [UInt8](unsafeUninitializedCapacity: count) { buffer, initializedCount in
            if count > 0 {
                UnsafeMutableRawPointer(buffer.baseAddress!).copyMemory(from: source, byteCount: count)
            }
            initializedCount = count
        } }
    }

    @inlinable
    public mutating func readBytes(to pointer: UnsafeMutableBufferPointer<UInt8>, count: Int) throws {
        try peekBytes(to: pointer, count: count)
        _actualPosition += count
    }

    @inlinable
    public func peekBytes(to pointer: UnsafeMutableBufferPointer<UInt8>, count: Int) throws {
        try checkSpace(count)
        precondition(count <= pointer.count)
        if count == 0 {
            return
        }

        withExtendedLifetime(storage) {
            UnsafeMutableRawPointer(pointer.baseAddress!).copyMemory(from: base + _actualPosition, byteCount: count)
        }
    }

    /// Reads `count` bytes as `Data`. For a stream made from large `Data` this shares its storage
    /// rather than copying.
    public mutating func readData(count: Int) throws -> Data {
        let result = try peekData(count: count)
        _actualPosition += count
        return result
    }

    /// Returns the next `count` bytes as `Data`, without moving. For a stream made from large `Data`
    /// this shares its storage rather than copying.
    public func peekData(count: Int) throws -> Data {
        try checkSpace(count)
        return storage.data(offset: _actualPosition, count: count)
    }

    /// Calls `body` with the next `count` bytes and moves past them. The pointer is valid only
    /// during `body`.
    @inlinable
    public mutating func readUnsafeBytes<R>(count: Int, _ body: (UnsafeRawBufferPointer) throws -> R) throws -> R {
        let result = try peekUnsafeBytes(count: count, body)
        _actualPosition += count
        return result
    }

    /// Calls `body` with the next `count` bytes, without moving. The pointer is valid only during
    /// `body`.
    @inlinable
    public func peekUnsafeBytes<R>(count: Int, _ body: (UnsafeRawBufferPointer) throws -> R) throws -> R {
        try checkSpace(count)
        return try withExtendedLifetime(storage) {
            try body(UnsafeRawBufferPointer(start: base + _actualPosition, count: count))
        }
    }

    // MARK: - Streams

    @inlinable
    public mutating func readDataStream(count: Int) throws -> DataStream {
        let result = try peekDataStream(count: count)
        _actualPosition += count
        return result
    }

    @inlinable
    public func peekDataStream(count: Int) throws -> DataStream {
        try checkSpace(count)
        return DataStream(slicing: self, startIndex: position, count: count)
    }

    // MARK: - Strings

    /// Reads `count` bytes as a string, or nil if they aren't valid in `encoding`. Matches
    /// `String(bytes:encoding:)`.
    public mutating func readString(count: Int, encoding: String.Encoding) throws -> String? {
        let result = try peekString(count: count, encoding: encoding)
        _actualPosition += count
        return result
    }

    /// Returns the next `count` bytes as a string, without moving, or nil if they aren't valid in
    /// `encoding`. Matches `String(bytes:encoding:)`.
    public func peekString(count: Int, encoding: String.Encoding) throws -> String? {
        try checkSpace(count)

        return withExtendedLifetime(storage) {
            let bytes = UnsafeRawBufferPointer(start: base + _actualPosition, count: count)
            switch encoding {
            case .utf16LittleEndian:
                return DataStream.decodeUTF16(bytes, bigEndian: false)
            case .utf16BigEndian:
                return DataStream.decodeUTF16(bytes, bigEndian: true)
            default:
                return String(bytes: bytes, encoding: encoding)
            }
        }
    }

    /// UTF-16 in a known byte order, decoded the way `String(bytes:encoding:)` does but without
    /// going through Foundation: a trailing odd byte is ignored, a byte order mark is kept as
    /// U+FEFF, and an unpaired surrogate makes the whole string nil.
    internal static func decodeUTF16(_ bytes: UnsafeRawBufferPointer, bigEndian: Bool) -> String? {
        let unitCount = bytes.count / 2
        if unitCount == 0 {
            return ""
        }

        guard #available(macOS 11.0, iOS 14.0, watchOS 7.0, tvOS 14.0, *) else {
            return String(bytes: bytes, encoding: bigEndian ? .utf16BigEndian : .utf16LittleEndian)
        }

        let source = bytes.bindMemory(to: UInt8.self)
        let high = bigEndian ? 0 : 1
        @inline(__always)
        func unit(_ index: Int) -> UInt32 {
            return UInt32(source[index * 2 + high]) << 8 | UInt32(source[index * 2 + 1 - high])
        }

        // Each code unit becomes at most 3 bytes of UTF-8 (a surrogate pair's 2 become 4).
        var valid = true
        let result = String(unsafeUninitializedCapacity: unitCount * 3) { utf8 in
            var count = 0
            var i = 0
            while i < unitCount {
                let u = unit(i)
                if u < 0x80 {
                    utf8[count] = UInt8(truncatingIfNeeded: u)
                    count += 1
                    i += 1
                } else if u < 0x800 {
                    utf8[count] = UInt8(truncatingIfNeeded: 0xC0 | u >> 6)
                    utf8[count + 1] = UInt8(truncatingIfNeeded: 0x80 | u & 0x3F)
                    count += 2
                    i += 1
                } else if u & 0xF800 == 0xD800 {
                    // A high surrogate must be followed by a low one; a low one can't come first.
                    guard u < 0xDC00, i + 1 < unitCount else {
                        valid = false
                        return 0
                    }
                    let low = unit(i + 1)
                    guard low & 0xFC00 == 0xDC00 else {
                        valid = false
                        return 0
                    }
                    let scalar = 0x10000 + ((u & 0x3FF) << 10 | low & 0x3FF)
                    utf8[count] = UInt8(truncatingIfNeeded: 0xF0 | scalar >> 18)
                    utf8[count + 1] = UInt8(truncatingIfNeeded: 0x80 | scalar >> 12 & 0x3F)
                    utf8[count + 2] = UInt8(truncatingIfNeeded: 0x80 | scalar >> 6 & 0x3F)
                    utf8[count + 3] = UInt8(truncatingIfNeeded: 0x80 | scalar & 0x3F)
                    count += 4
                    i += 2
                } else {
                    utf8[count] = UInt8(truncatingIfNeeded: 0xE0 | u >> 12)
                    utf8[count + 1] = UInt8(truncatingIfNeeded: 0x80 | u >> 6 & 0x3F)
                    utf8[count + 2] = UInt8(truncatingIfNeeded: 0x80 | u & 0x3F)
                    count += 3
                    i += 1
                }
            }
            return count
        }

        return valid ? result : nil
    }

    /// Reads UTF-16 up to and past a 0x0000 terminator. Throws, without moving, if there is no
    /// terminator.
    public mutating func readUnicodeString(endianess: Endianess = .systemDefault) throws -> String? {
        let (result, units) = try decodeUnicodeString(endianess: endianess)
        _actualPosition += (units + 1) * 2
        return result
    }

    /// Returns the UTF-16 string before the next 0x0000 terminator, without moving.
    public mutating func peekUnicodeString(endianess: Endianess = .systemDefault) throws -> String? {
        return try decodeUnicodeString(endianess: endianess).result
    }

    private func decodeUnicodeString(endianess: Endianess) throws -> (result: String?, units: Int) {
        return try withExtendedLifetime(storage) {
            let start = base + _actualPosition
            let available = remainingCount / 2
            var units = 0
            // A zero unit is zero in either byte order.
            while units < available && start.loadUnaligned(fromByteOffset: units * 2, as: UInt16.self) != 0 {
                units += 1
            }
            guard units < available else {
                throw DataStream.noSpace(position: position, count: (available + 1) * 2)
            }

            if units == 0 {
                return ("", 0)
            }

            let bytes = UnsafeRawBufferPointer(start: start, count: units * 2)
            switch endianess {
            case .littleEndian:
                return (DataStream.decodeUTF16(bytes, bigEndian: false), units)
            case .bigEndian:
                return (DataStream.decodeUTF16(bytes, bigEndian: true), units)
            case .systemDefault:
                // Foundation's .utf16 honours a byte order mark, so leave that to it.
                return (String(bytes: bytes, encoding: .utf16), units)
            }
        }
    }

    /// Reads ASCII up to and past a 0x00 terminator. Throws, without moving, if there is no
    /// terminator.
    public mutating func readAsciiString() throws -> String? {
        let (result, length) = try decodeAsciiString()
        _actualPosition += length + 1
        return result
    }

    /// Returns the ASCII string before the next 0x00 terminator, without moving.
    public mutating func peekAsciiString() throws -> String? {
        return try decodeAsciiString().result
    }

    private func decodeAsciiString() throws -> (result: String?, length: Int) {
        return try withExtendedLifetime(storage) {
            let start = base + _actualPosition
            let available = remainingCount
            guard available > 0, let terminator = memchr(start, 0, available) else {
                throw DataStream.noSpace(position: position, count: available + 1)
            }

            let length = UnsafeRawPointer(terminator) - start
            if length == 0 {
                return ("", 0)
            }

            let bytes = UnsafeRawBufferPointer(start: start, count: length)
            var combined: UInt8 = 0
            for byte in bytes {
                combined |= byte
            }
            if combined < 0x80 {
                return (String(decoding: bytes, as: UTF8.self), length)
            }

            // Foundation decides what to do with bytes above 0x7F.
            return (String(bytes: bytes, encoding: .ascii), length)
        }
    }

    // MARK: - Any type

    /// Reads a value's raw bytes as `T`. `T` must be a trivial type, such as an integer, a float or
    /// a tuple of them.
    @inlinable
    public mutating func read<T>(type: T.Type) throws -> T {
        let result = try peek(type: type)
        _actualPosition += MemoryLayout<T>.size
        return result
    }

    /// Reads a value's raw bytes as `T` without moving. `T` must be a trivial type.
    @inlinable
    public func peek<T>(type: T.Type) throws -> T {
        try checkSpace(MemoryLayout<T>.size)

        // Values in a byte stream are often not aligned for T, so load them without assuming it. When they
        // are, an aligned load gives the same value: in a debug build, where nothing is specialised,
        // loadUnaligned goes through a temporary allocation and takes about twice as long.
        let source = base + _actualPosition
        #if compiler(>=5.7)
        if Int(bitPattern: source) & (MemoryLayout<T>.alignment - 1) == 0 {
            return withExtendedLifetime(storage) { source.load(as: T.self) }
        }
        return withExtendedLifetime(storage) { source.loadUnaligned(as: T.self) }
        #else
        let aligned = UnsafeMutableRawPointer.allocate(byteCount: MemoryLayout<T>.size, alignment: MemoryLayout<T>.alignment)
        defer { aligned.deallocate() }
        withExtendedLifetime(storage) {
            aligned.copyMemory(from: source, byteCount: MemoryLayout<T>.size)
        }
        return aligned.load(as: T.self)
        #endif
    }

    // MARK: - Bounds

    /// Throws unless `count` bytes, and no more than that, can be read from the current position.
    /// Comparing against `remainingCount` rather than adding to the position can't overflow.
    @inlinable
    internal func checkSpace(_ count: Int) throws {
        guard count >= 0 && count <= remainingCount else {
            throw DataStream.noSpace(position: position, count: count)
        }
    }

    /// Kept out of line so the inlined fast paths stay small.
    @usableFromInline
    @inline(never)
    internal static func noSpace(position: Int, count: Int) -> DataStreamError {
        return .noSpace(position: position, count: count)
    }
}

#if compiler(>=5.5) && canImport(_Concurrency)
extension DataStream: @unchecked Sendable {}
#endif

extension DataStream {
    @usableFromInline
    internal struct StorageHeader {
        /// The first byte.
        @usableFromInline
        internal var base: UnsafeRawPointer
        /// The bytes as `Data` when they came from large `Data`, so slices can share them.
        internal var data: Data?
        /// What keeps `base` alive when the bytes aren't stored inline.
        internal var owner: AnyObject?
    }

    /// Immutable bytes with a pointer that stays valid for the storage's lifetime. Small inputs and
    /// arrays are copied in after the header, in one allocation; large `Data` is shared instead.
    @usableFromInline
    internal final class Storage: ManagedBuffer<StorageHeader, UInt8> {
        /// `Data` at least this big is shared rather than copied, where the platform allows.
        private static let shareThreshold = 16 * 1024

        @usableFromInline
        internal var base: UnsafeRawPointer {
            return header.base
        }

        internal static func make(_ bytes: [UInt8]) -> Storage {
            return bytes.withUnsafeBytes { copying($0) }
        }

        internal static func make(_ data: Data) -> Storage {
            #if canImport(ObjectiveC)
            if data.count >= shareThreshold {
                // An NSData's bytes stay put for its lifetime, and bridging shares Data's buffer
                // (including a memory-mapped file's) instead of copying it. Bridging autoreleases the
                // NSData, so do it in a pool of its own: otherwise the data stays alive after the stream is
                // gone, until the caller's pool drains, and a loop reading many files grows without bound.
                return autoreleasepool {
                    let object = data as NSData
                    return unsafeDowncast(Storage.create(minimumCapacity: 0) { _ in
                        StorageHeader(base: object.bytes, data: data, owner: object)
                    }, to: Storage.self)
                }
            }
            #endif

            return data.withUnsafeBytes { copying($0) }
        }

        private static func copying(_ bytes: UnsafeRawBufferPointer) -> Storage {
            let storage = unsafeDowncast(Storage.create(minimumCapacity: bytes.count) { _ in
                StorageHeader(base: UnsafeRawPointer(bitPattern: 1)!, data: nil, owner: nil)
            }, to: Storage.self)
            storage.withUnsafeMutablePointerToElements { elements in
                if let source = bytes.baseAddress, bytes.count > 0 {
                    UnsafeMutableRawPointer(elements).copyMemory(from: source, byteCount: bytes.count)
                }
                storage.header.base = UnsafeRawPointer(elements)
            }
            return storage
        }

        /// `count` bytes from `offset`: a slice sharing this storage's `Data` if it has one, otherwise
        /// a copy.
        internal func data(offset: Int, count: Int) -> Data {
            if let data = header.data {
                let start = data.startIndex + offset
                return data[start..<start + count]
            }

            return Data(bytes: base + offset, count: count)
        }
    }
}
