import Testing
@testable import OmispeakerCore

@Test func parsesFixedHeader() throws {
    let p = TestPacket(payloadType: 127, marker: true, sequence: 0xABCD, timestamp: 0xDEAD_BEEF, ssrc: 0x0102_0304, payload: [1, 2, 3, 4])
    let packet = try parse(p.bytes)
    #expect(packet.payloadType == 127)
    #expect(packet.marker)
    #expect(packet.sequenceNumber == 0xABCD)
    #expect(packet.timestamp == 0xDEAD_BEEF)
    #expect(packet.ssrc == 0x0102_0304)
    #expect(packet.payloadRange == 12..<16)
}

@Test func skipsCSRCsExtensionAndPadding() throws {
    let p = TestPacket(csrcs: [7, 8], extensionWords: [9], padding: 3, payload: [1, 2, 3, 4])
    let bytes = p.bytes
    let packet = try parse(bytes)
    // 12 fixed + 8 CSRC + 4 ext header + 4 ext data = 28
    #expect(packet.payloadRange == 28..<32)
    #expect(Array(bytes[packet.payloadRange]) == [1, 2, 3, 4])
}

@Test func rejectsMalformedPackets() {
    #expect(throws: RTPPacket.ParseError.tooShort) { try parse([0x80, 0, 0]) }
    #expect(throws: RTPPacket.ParseError.unsupportedVersion(1)) { try parse([0x40] + [UInt8](repeating: 0, count: 11)) }
    // Claims 2 CSRCs but has none.
    #expect(throws: RTPPacket.ParseError.truncatedHeader) { try parse([0x82] + [UInt8](repeating: 0, count: 11)) }
    // Padding byte larger than the payload.
    var bad = TestPacket(payload: [1, 2]).bytes
    bad[0] |= 0x20
    bad[bad.count - 1] = 200
    #expect(throws: RTPPacket.ParseError.invalidPadding) { try parse(bad) }
}

@Test func decodesBigEndianSamples() {
    let bytes: [UInt8] = [0x7F, 0xFF, 0x80, 0x00, 0x00, 0x00, 0x40, 0x00, 0xFF, 0xFF]
    var out = [Float](repeating: 9, count: 5)
    bytes.withUnsafeBytes { raw in
        out.withUnsafeMutableBufferPointer { L16.decode(raw, into: $0.baseAddress!, sampleCount: 5) }
    }
    #expect(out[0] == 32767.0 / 32768.0)
    #expect(out[1] == -1.0)
    #expect(out[2] == 0)
    #expect(out[3] == 0.5)
    #expect(out[4] == -1.0 / 32768.0)
}
