//
//  BinaryInteger+HexString.swift
//
//
//  Created by Hugh Bellamy on 20/07/2020.
//

public extension BinaryInteger {
    /// The value in uppercase hex, padded to the type's width: `0x0000007B`. Negative values are
    /// written in decimal.
    var hexString: String {
        return _genericHexString
    }
}

public extension FixedWidthInteger {
    /// The value in uppercase hex, padded to the type's width: `0x0000007B`. Negative values are
    /// written in decimal.
    @inlinable
    var hexString: String {
        if self < 0 || Self.bitWidth > 64 {
            return _genericHexString
        }

        var utf8: [UInt8] = []
        utf8.reserveCapacity(2 + MemoryLayout<Self>.size * 2)
        HexFormatting.append(UInt64(truncatingIfNeeded: self), digits: MemoryLayout<Self>.size * 2, to: &utf8)
        return String(decoding: utf8, as: UTF8.self)
    }
}

public extension Sequence where Element: FixedWidthInteger {
    /// Each element in hex, as an array: `[0x01, 0xFF]`.
    @inlinable
    var hexString: String {
        let digits = MemoryLayout<Element>.size * 2
        var utf8: [UInt8] = [UInt8(ascii: "[")]
        utf8.reserveCapacity(underestimatedCount * (digits + 4) + 2)
        var first = true
        for element in self {
            if !first {
                utf8.append(UInt8(ascii: ","))
                utf8.append(UInt8(ascii: " "))
            }
            first = false

            if element < 0 || Element.bitWidth > 64 {
                utf8.append(contentsOf: element._genericHexString.utf8)
            } else {
                HexFormatting.append(UInt64(truncatingIfNeeded: element), digits: digits, to: &utf8)
            }
        }
        utf8.append(UInt8(ascii: "]"))
        return String(decoding: utf8, as: UTF8.self)
    }
}

extension BinaryInteger {
    /// `BinaryInteger.hexString`, for values the fast path doesn't handle.
    @usableFromInline
    internal var _genericHexString: String {
        if self < 0 {
            return String(self)
        }

        return "0x\(String(self, radix: 16, uppercase: true).padLeft(toLength: MemoryLayout<Self>.size * 2, withPad: "0"))"
    }
}

@usableFromInline
internal enum HexFormatting {
    /// Appends `0x` and `value` as `digits` uppercase hex digits.
    @inlinable
    internal static func append(_ value: UInt64, digits: Int, to utf8: inout [UInt8]) {
        utf8.append(UInt8(ascii: "0"))
        utf8.append(UInt8(ascii: "x"))
        var shift = (digits - 1) * 4
        while shift >= 0 {
            let nibble = UInt8(truncatingIfNeeded: value >> UInt64(shift)) & 0xF
            utf8.append(nibble < 10 ? nibble + UInt8(ascii: "0") : nibble - 10 + UInt8(ascii: "A"))
            shift -= 4
        }
    }
}
