/// A parsed RTP (RFC 3550) header. The payload is referenced by range into the
/// datagram it was parsed from, so parsing never copies or allocates.
public struct RTPPacket: Sendable, Equatable {
    public var payloadType: UInt8
    public var marker: Bool
    public var sequenceNumber: UInt16
    public var timestamp: UInt32
    public var ssrc: UInt32
    /// Byte range of the payload within the datagram (after CSRCs, extension; before padding).
    public var payloadRange: Range<Int>

    public enum ParseError: Error, Equatable {
        case tooShort
        case unsupportedVersion(UInt8)
        case truncatedHeader
        case invalidPadding
    }

    public static let fixedHeaderSize = 12

    public static func parse(_ bytes: UnsafeRawBufferPointer) throws(ParseError) -> RTPPacket {
        let count = bytes.count
        guard count >= fixedHeaderSize else { throw .tooShort }

        let b0 = bytes[0]
        let version = b0 >> 6
        guard version == 2 else { throw .unsupportedVersion(version) }
        let hasPadding = b0 & 0x20 != 0
        let hasExtension = b0 & 0x10 != 0
        let csrcCount = Int(b0 & 0x0F)

        let b1 = bytes[1]
        let sequence = UInt16(bytes[2]) << 8 | UInt16(bytes[3])
        let timestamp = readUInt32(bytes, at: 4)
        let ssrc = readUInt32(bytes, at: 8)

        var offset = fixedHeaderSize + 4 * csrcCount
        guard offset <= count else { throw .truncatedHeader }

        if hasExtension {
            guard offset + 4 <= count else { throw .truncatedHeader }
            let words = Int(UInt16(bytes[offset + 2]) << 8 | UInt16(bytes[offset + 3]))
            offset += 4 + 4 * words
            guard offset <= count else { throw .truncatedHeader }
        }

        var end = count
        if hasPadding {
            let padding = Int(bytes[count - 1])
            guard padding > 0, end - padding >= offset else { throw .invalidPadding }
            end -= padding
        }

        return RTPPacket(
            payloadType: b1 & 0x7F,
            marker: b1 & 0x80 != 0,
            sequenceNumber: sequence,
            timestamp: timestamp,
            ssrc: ssrc,
            payloadRange: offset..<end
        )
    }

    @inline(__always)
    private static func readUInt32(_ bytes: UnsafeRawBufferPointer, at i: Int) -> UInt32 {
        UInt32(bytes[i]) << 24 | UInt32(bytes[i + 1]) << 16 | UInt32(bytes[i + 2]) << 8 | UInt32(bytes[i + 3])
    }
}

/// L16: signed 16-bit big-endian PCM.
public enum L16 {
    /// Decodes `sampleCount` samples from `source` into `destination` as Float32 in [-1, 1).
    @inline(__always)
    public static func decode(_ source: UnsafeRawBufferPointer, sampleOffset: Int = 0, into destination: UnsafeMutablePointer<Float>, sampleCount: Int) {
        let scale: Float = 1.0 / 32768.0
        var byte = sampleOffset * 2
        for i in 0..<sampleCount {
            let raw = UInt16(source[byte]) << 8 | UInt16(source[byte + 1])
            destination[i] = Float(Int16(bitPattern: raw)) * scale
            byte += 2
        }
    }
}
