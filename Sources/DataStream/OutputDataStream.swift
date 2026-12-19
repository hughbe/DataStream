//
//  OutputDataStream.swift
//
//
//  Created by Hugh Bellamy on 20/07/2020.
//
//

import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#elseif canImport(ucrt)
import ucrt
#endif

/// Writes values into a growable buffer of bytes.
///
/// Each write puts its bytes at ``position`` and moves past them. Bytes already at that position are replaced, as when
/// writing to a file, and a write that runs past the end makes the buffer longer.
///
/// ```swift
/// var output = OutputDataStream(capacity: 1024)
/// output.write(UInt32(0x1234), endianess: .littleEndian)
/// output.write(payload)
/// output.writeZeros(toMultipleOf: 512)
/// let data = output.takeData()
/// ```
///
/// An `OutputDataStream` is a value. Copies share their bytes until one of them is written to.
public struct OutputDataStream: Sendable {
    @usableFromInline
    internal var storage: Storage
    @usableFromInline
    internal var _count: Int = 0
    @usableFromInline
    internal var _offset: Int = 0

    /// Creates an empty stream.
    public init() {
        self.init(capacity: 0)
    }

    /// Creates an empty stream with room for `capacity` bytes, so that writing that many bytes doesn't allocate again.
    public init(capacity: Int) {
        storage = Storage(capacity: capacity)
    }

    /// Creates a stream holding a copy of `data`, positioned at its start. Writes then replace the bytes of `data`.
    public init(data: Data) {
        storage = Storage(capacity: 0)
        self.data = data
    }

    /// A copy of the bytes written so far. Setting it replaces the stream's bytes, and moves ``position`` to their end
    /// if it was past it.
    ///
    /// To get the bytes without copying them, call ``takeData()`` instead.
    public var data: Data {
        get {
            return withUnsafeBytes { Data($0) }
        }
        set {
            storage = Storage(capacity: newValue.count)
            newValue.withUnsafeBytes { bytes in
                if let source = bytes.baseAddress {
                    storage.base.copyMemory(from: source, byteCount: bytes.count)
                }
            }
            _count = newValue.count
            _offset = min(_offset, _count)
        }
    }

    /// Returns the bytes written so far without copying them, and empties the stream.
    public mutating func takeData() -> Data {
        defer {
            storage = Storage(capacity: 0)
            _count = 0
            _offset = 0
        }
        guard _count > 0, isKnownUniquelyReferenced(&storage) else {
            return data
        }
        // The returned Data is then the only owner of the bytes, so it may change them in place.
        let storage = self.storage
        return Data(bytesNoCopy: storage.base, count: _count, deallocator: .custom { _, _ in
            withExtendedLifetime(storage) {}
        })
    }

    /// Where the next write goes, from 0 to ``count``.
    @inlinable
    public var position: Int {
        get {
            return _offset
        } set {
            precondition(newValue >= 0 && newValue <= count, "Position \(newValue) is outside 0...\(count)")
            _offset = newValue
        }
    }

    /// The number of bytes written.
    @inlinable
    public var count: Int {
        return _count
    }

    /// The number of bytes from ``position`` to the end.
    @inlinable
    public var remainingCount: Int {
        return count - position
    }

    /// Makes room for `capacity` bytes in all, so that writing up to that many doesn't allocate again.
    public mutating func reserveCapacity(_ capacity: Int) {
        makeUnique(capacity: capacity)
    }

    /// Calls `body` with the bytes written so far, without copying them.
    @inlinable
    public func withUnsafeBytes<R>(_ body: (UnsafeRawBufferPointer) throws -> R) rethrows -> R {
        return try body(UnsafeRawBufferPointer(start: storage.base, count: _count))
    }

    // MARK: Writing

    /// Writes the bytes in `bytes`.
    @inlinable
    public mutating func write(bytes: UnsafeRawBufferPointer) {
        guard let source = bytes.baseAddress, bytes.count > 0 else {
            return
        }
        let destination = prepareToWrite(count: bytes.count)
        destination.copyMemory(from: source, byteCount: bytes.count)
    }

    @inlinable
    public mutating func write(_ value: UInt8) {
        prepareToWrite(count: 1).storeBytes(of: value, as: UInt8.self)
    }

    @inlinable
    public mutating func write<T>(_ value: T, endianess: Endianess) where T: FixedWidthInteger {
        let ordered: T
        switch endianess {
        case .systemDefault:
            ordered = value
        case .littleEndian:
            ordered = value.littleEndian
        case .bigEndian:
            ordered = value.bigEndian
        }
        prepareToWrite(count: MemoryLayout<T>.size).storeBytes(of: ordered, as: T.self)
    }

    @inlinable
    public mutating func write(_ value: Float, endianess: Endianess) {
        write(value.bitPattern, endianess: endianess)
    }

    @inlinable
    public mutating func write(_ value: Double, endianess: Endianess) {
        write(value.bitPattern, endianess: endianess)
    }

    /// Writes each value in `values` in turn. When the byte order is the machine's own, this is a single copy.
    @inlinable
    public mutating func write<T>(_ values: [T], endianess: Endianess) where T: FixedWidthInteger {
        let size = MemoryLayout<T>.size
        let destination = prepareToWrite(count: values.count * size)
        if endianess == .systemDefault || (endianess == .littleEndian) == (1.littleEndian == 1) {
            values.withUnsafeBytes { destination.copyMemory(from: $0.baseAddress!, byteCount: $0.count) }
        } else {
            for (index, value) in values.enumerated() {
                destination.storeBytes(of: value.byteSwapped, toByteOffset: index * size, as: T.self)
            }
        }
    }

    @inlinable
    public mutating func write(_ value: [UInt8]) {
        value.withUnsafeBytes { write(bytes: $0) }
    }

    @inlinable
    public mutating func write(_ value: Data) {
        value.withUnsafeBytes { write(bytes: $0) }
    }

    /// Writes `count` copies of `byte`.
    @inlinable
    public mutating func write(repeating byte: UInt8, count: Int) {
        precondition(count >= 0, "Count \(count) is negative")
        guard count > 0 else {
            return
        }
        prepareToWrite(count: count).initializeMemory(as: UInt8.self, repeating: byte, count: count)
    }

    /// Writes zero bytes until ``position`` is a multiple of `alignment`, for example to fill the rest of a sector.
    @inlinable
    public mutating func writeZeros(toMultipleOf alignment: Int) {
        precondition(alignment > 0, "Alignment \(alignment) isn't positive")
        let remainder = _offset % alignment
        if remainder != 0 {
            write(repeating: 0, count: alignment - remainder)
        }
    }

    /// Writes `value` in `encoding`, without a terminator. Stops the program if `value` has a character that
    /// `encoding` can't represent.
    public mutating func write(_ value: String, encoding: String.Encoding) {
        guard let bytes = value.data(using: encoding) else {
            preconditionFailure("\(encoding) can't represent \"\(value)\"")
        }

        write(bytes)
    }

    /// Writes the UUID's 16 bytes in order.
    public mutating func write(_ value: UUID) {
        Swift.withUnsafeBytes(of: value.uuid) { write(bytes: $0) }
    }

    // MARK: Storage

    /// Makes the stream the only owner of its bytes, with room for `count` bytes from ``position``, and returns where
    /// they go. The stream's count and position are updated.
    @inlinable
    internal mutating func prepareToWrite(count: Int) -> UnsafeMutableRawPointer {
        let end = _offset + count
        if end > storage.capacity || !isKnownUniquelyReferenced(&storage) {
            makeUnique(capacity: end)
        }
        let destination = storage.base + _offset
        if end > _count {
            _count = end
        }
        _offset = end
        return destination
    }

    @usableFromInline
    internal mutating func makeUnique(capacity: Int) {
        let unique = isKnownUniquelyReferenced(&storage)
        guard !unique || capacity > storage.capacity else {
            return
        }
        // Grow by doubling, so that a run of small writes takes linear time.
        let newCapacity = capacity > storage.capacity ? Swift.max(capacity, storage.capacity * 2) : storage.capacity
        if unique {
            // realloc can often extend the memory, or move its pages, without copying the bytes.
            storage = Storage(reallocating: storage, capacity: newCapacity)
        } else {
            let copy = Storage(capacity: newCapacity)
            copy.base.copyMemory(from: storage.base, byteCount: _count)
            storage = copy
        }
    }

    /// Memory for the stream's bytes. A stream writes to it only while it's the only owner, and replaces it with a larger
    /// one to grow. Its properties never change, so reading them needs no exclusivity checks.
    @usableFromInline
    internal final class Storage: @unchecked Sendable {
        @usableFromInline
        internal let base: UnsafeMutableRawPointer
        @usableFromInline
        internal let capacity: Int

        /// Whether `deinit` frees `base`. It doesn't once the memory has moved to another `Storage`.
        private var ownsMemory = true

        internal init(capacity: Int) {
            self.capacity = Swift.max(capacity, 16)
            guard let base = malloc(self.capacity) else {
                fatalError("Couldn't allocate \(self.capacity) bytes")
            }
            self.base = base
        }

        /// Takes over the memory of `storage`, which must have no other owner, resized to `capacity` bytes.
        internal init(reallocating storage: Storage, capacity: Int) {
            guard let base = realloc(storage.base, capacity) else {
                fatalError("Couldn't allocate \(capacity) bytes")
            }
            storage.ownsMemory = false
            self.base = base
            self.capacity = capacity
        }

        deinit {
            if ownsMemory {
                free(base)
            }
        }
    }
}
