@testable import OmispeakerCore

/// Builds RTP datagrams for tests.
struct TestPacket {
    var payloadType: UInt8 = 127
    var marker = false
    var sequence: UInt16 = 0
    var timestamp: UInt32 = 0
    var ssrc: UInt32 = 0x1234_5678
    var csrcs: [UInt32] = []
    var extensionWords: [UInt32]? = nil
    var padding: UInt8 = 0
    var payload: [UInt8] = []

    /// Stereo L16 payload where every sample of frame `i` equals `value(i)`.
    static func l16(frames: Int, sequence: UInt16, timestamp: UInt32, ssrc: UInt32 = 0x1234_5678, value: (Int) -> Int16) -> TestPacket {
        var p = TestPacket(sequence: sequence, timestamp: timestamp, ssrc: ssrc)
        for i in 0..<frames {
            let v = UInt16(bitPattern: value(i))
            for _ in 0..<2 { p.payload += [UInt8(v >> 8), UInt8(v & 0xFF)] }
        }
        return p
    }

    var bytes: [UInt8] {
        var out: [UInt8] = []
        var b0: UInt8 = 2 << 6 | UInt8(csrcs.count)
        if padding > 0 { b0 |= 0x20 }
        if extensionWords != nil { b0 |= 0x10 }
        out.append(b0)
        out.append((marker ? 0x80 : 0) | payloadType)
        out += [UInt8(sequence >> 8), UInt8(sequence & 0xFF)]
        out += be32(timestamp)
        out += be32(ssrc)
        for c in csrcs { out += be32(c) }
        if let ext = extensionWords {
            out += [0xBE, 0xDE, UInt8(ext.count >> 8), UInt8(ext.count & 0xFF)]
            for w in ext { out += be32(w) }
        }
        out += payload
        if padding > 0 {
            out += [UInt8](repeating: 0, count: Int(padding) - 1)
            out.append(padding)
        }
        return out
    }

    private func be32(_ v: UInt32) -> [UInt8] {
        [UInt8(v >> 24), UInt8((v >> 16) & 0xFF), UInt8((v >> 8) & 0xFF), UInt8(v & 0xFF)]
    }
}

func parse(_ bytes: [UInt8]) throws(RTPPacket.ParseError) -> RTPPacket {
    let result = bytes.withUnsafeBytes { raw in Result { () throws(RTPPacket.ParseError) in try RTPPacket.parse(raw) } }
    return try result.get()
}

import AVFAudio
import Darwin

extension JitterBuffer {
    func feed(_ p: TestPacket, now: UInt64 = 1) {
        p.bytes.withUnsafeBytes { receive(datagram: $0, now: now) }
    }

    /// Reads `n` frames into two non-interleaved buffers.
    func readFloats(_ n: Int) -> (left: [Float], right: [Float]) {
        var left = [Float](repeating: .nan, count: n)
        var right = [Float](repeating: .nan, count: n)
        let abl = AudioBufferList.allocate(maximumBuffers: 2)
        defer { free(abl.unsafeMutablePointer) }
        left.withUnsafeMutableBufferPointer { l in
            right.withUnsafeMutableBufferPointer { r in
                abl[0] = AudioBuffer(mNumberChannels: 1, mDataByteSize: UInt32(n * 4), mData: l.baseAddress)
                abl[1] = AudioBuffer(mNumberChannels: 1, mDataByteSize: UInt32(n * 4), mData: r.baseAddress)
                read(frameCount: n, into: abl.unsafeMutablePointer)
            }
        }
        return (left, right)
    }
}
