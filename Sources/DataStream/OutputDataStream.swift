//
//  OutputDataStream.swift
//
//
//  Created by Hugh Bellamy on 20/07/2020.
//
//

import Foundation

/// Writes values into `Data`. Each write goes at `position` and moves past it: at the end it
/// appends, otherwise it inserts before the bytes already there.
public struct OutputDataStream: Sendable {
    public var data: Data
    @usableFromInline
    internal var _offset: Int = 0
    
    public init() {
        self.init(data: Data())
    }
    
    public init(data: Data) {
        self.data = data
    }
    
    @inlinable
    public var position: Int {
        get {
            return _offset
        } set {
            precondition(newValue >= 0 && newValue <= data.count)
            _offset = newValue
        }
    }
    
    @inlinable
    public var count: Int {
        return data.count
    }
    
    @inlinable
    public var remainingCount: Int {
        return count - position
    }
    
    @inlinable
    public mutating func write(_ value: UInt8) {
        if _offset == data.count {
            data.append(value)
        } else {
            data.insert(value, at: data.startIndex + _offset)
        }
        _offset += 1
    }

    @inlinable
    public mutating func write<T>(_ value: T, endianess: Endianess) where T: FixedWidthInteger {
        var buffer: T
        switch endianess {
        case .systemDefault:
            buffer = value
        case .littleEndian:
            buffer = value.littleEndian
        case .bigEndian:
            buffer = value.bigEndian
        }
        withUnsafeBytes(of: &buffer) {
            write(rawBytes: $0)
        }
    }

    @inlinable
    public mutating func write(_ value: Float, endianess: Endianess) {
        write(value.bitPattern, endianess: endianess)
    }

    @inlinable
    public mutating func write(_ value: Double, endianess: Endianess) {
        write(value.bitPattern, endianess: endianess)
    }

    @inlinable
    public mutating func write(_ value: [UInt8]) {
        value.withUnsafeBytes {
            write(rawBytes: $0)
        }
    }

    @inlinable
    public mutating func write(_ value: Data) {
        if _offset == data.count {
            data.append(value)
        } else {
            data.insert(contentsOf: value, at: data.startIndex + _offset)
        }
        _offset += value.count
    }

    @inlinable
    internal mutating func write(rawBytes: UnsafeRawBufferPointer) {
        if _offset == data.count {
            data.append(rawBytes.bindMemory(to: UInt8.self))
        } else {
            data.insert(contentsOf: rawBytes, at: data.startIndex + _offset)
        }
        _offset += rawBytes.count
    }

    public mutating func write(_ value: String, encoding: String.Encoding) {
        guard let bytes = value.data(using: encoding) else {
            fatalError("Could not get bytes")
        }
        
        write(bytes)
    }
    
    /// Writes the UUID's 16 bytes in order.
    public mutating func write(_ value: UUID) {
        var uuid = value.uuid
        withUnsafeBytes(of: &uuid) {
            write(rawBytes: $0)
        }
    }
}
