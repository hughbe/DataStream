//
//  MemoryTests.swift
//
//
//  A stream must not keep its data alive after the stream itself is gone. A program that reads many files in a loop, such
//  as a batch tool or a test, may never drain an autorelease pool, so anything autoreleased stays until the loop ends.
//

import DataStream
import Foundation
import XCTest

final class MemoryTests: XCTestCase {
    private final class Flag {
        var isSet = false
    }

    /// Data whose deallocator sets `freed`, of `count` bytes.
    private static func trackedData(count: Int, freed: Flag) -> Data {
        let pointer = UnsafeMutableRawPointer.allocate(byteCount: count, alignment: 16)
        pointer.initializeMemory(as: UInt8.self, repeating: 0x5A, count: count)
        return Data(bytesNoCopy: pointer, count: count, deallocator: .custom { pointer, _ in
            pointer.deallocate()
            freed.isSet = true
        })
    }

    private func readAndRelease(count: Int, freed: Flag) throws {
        var data: Data? = Self.trackedData(count: count, freed: freed)
        var stream: DataStream? = DataStream(data!)
        let first: UInt8 = try stream!.read()
        XCTAssertEqual(0x5A, first)
        XCTAssertEqual(0x5A, try stream!.readBytes(count: count - 1).last)
        data = nil
        stream = nil
        _ = (data, stream)
    }

    /// Large data is shared rather than copied; the stream must still let it go when it's gone.
    func testLargeDataIsFreedWithTheStream() throws {
        for count in [64, 16 * 1024, 1 << 20] {
            let freed = Flag()
            try readAndRelease(count: count, freed: freed)
            XCTAssertTrue(freed.isSet, "\(count) bytes")
        }
    }

    /// The same for a slice of a stream, which shares its storage.
    func testSlicedStreamFreesData() throws {
        let freed = Flag()
        var data: Data? = Self.trackedData(count: 1 << 20, freed: freed)
        var stream: DataStream? = DataStream(data!)
        var slice: DataStream? = DataStream(slicing: stream!, startIndex: 100, count: 1000)
        data = nil
        stream = nil
        #if canImport(ObjectiveC)
        // The slice shares the data's storage, so keeps it alive. Elsewhere, DataStream copies the data, which is
        // freed as soon as it's released.
        XCTAssertFalse(freed.isSet)
        #endif
        let byte: UInt8 = try slice!.read()
        XCTAssertEqual(0x5A, byte)
        slice = nil
        _ = (data, stream, slice)
        XCTAssertTrue(freed.isSet)
    }
}
