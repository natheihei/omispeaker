import Testing
@testable import OmispeakerCore

@Test func l16StereoFrameSize() {
    #expect(StreamFormat.l16Stereo48k.bytesPerFrame == 4)
    #expect(StreamFormat.l16Stereo48k.sampleRate == 48_000)
}

@Test func defaultPortMatchesProtocol() {
    #expect(StreamDefaults.port == 46_000)
}
