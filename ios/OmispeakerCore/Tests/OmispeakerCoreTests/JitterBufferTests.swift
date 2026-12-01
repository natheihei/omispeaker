import AVFAudio
import Darwin
import Testing
@testable import OmispeakerCore

// 100-frame packets, 480-frame (10 ms) fixed target, no smoothing.
private let framesPerPacket = 100

private func makeBuffer() -> JitterBuffer {
    var c = JitterBufferConfiguration()
    // Exact path: fixed target, no fades, no resampling.
    c.adaptive = false
    c.initialDelay = 0.010
    c.fadeDuration = 0
    c.driftCorrection = false
    c.capacityFrames = 16384
    c.resyncThresholdFrames = 2000
    return JitterBuffer(configuration: c)
}

/// Packet `k` of a stream starting at `base`. Frame t (counted from the stream
/// start) carries the sample value t + 1, so silence (0) is distinguishable.
private func packet(_ k: Int, base: UInt32 = 1000, ssrc: UInt32 = 0xAAAA) -> TestPacket {
    TestPacket.l16(frames: framesPerPacket, sequence: UInt16(truncatingIfNeeded: k),
                   timestamp: base &+ UInt32(k * framesPerPacket), ssrc: ssrc) { i in
        Int16(truncatingIfNeeded: (k * framesPerPacket + i) % 20_000 + 1)
    }
}

/// Expected values for frames `range` of the stream.
private func expected(_ range: Range<Int>) -> [Int16] { range.map { Int16($0 % 20_000 + 1) } }

private extension JitterBuffer {
    func feed(_ ks: some Sequence<Int>, base: UInt32 = 1000, ssrc: UInt32 = 0xAAAA) {
        for k in ks { feed(packet(k, base: base, ssrc: ssrc)) }
    }

    /// Reads `n` frames; returns both channels as Int16 values.
    func readStereo(_ n: Int) -> (left: [Int16], right: [Int16]) {
        let f = readFloats(n)
        let toInt = { (f: Float) in Int16((f * 32768).rounded()) }
        return (f.left.map(toInt), f.right.map(toInt))
    }

    func read(_ n: Int) -> [Int16] { readStereo(n).left }
}

private func zeros(_ n: Int) -> [Int16] { [Int16](repeating: 0, count: n) }

@Test func waitsForTargetBeforePlaying() {
    let b = makeBuffer()
    b.feed(0..<4) // 400 frames < 480 target
    #expect(b.read(100) == zeros(100))
    #expect(!b.snapshot().isPlaying)

    b.feed(4..<5) // 500 frames ≥ target
    let out = b.readStereo(500)
    #expect(out.left == expected(0..<500))
    #expect(out.right == expected(0..<500))
    #expect(b.snapshot().isPlaying)
}

@Test func reordersPackets() {
    let b = makeBuffer()
    b.feed([0, 2, 1, 4, 3, 5])
    #expect(b.read(600) == expected(0..<600))
    #expect(b.snapshot().packetsLate == 0)
}

@Test func missingPacketPlaysAsSilence() {
    let b = makeBuffer()
    b.feed([0, 1, 2, 4, 5, 6, 7])
    let out = b.read(800)
    #expect(Array(out[0..<300]) == expected(0..<300))
    #expect(Array(out[300..<400]) == zeros(100))
    #expect(Array(out[400..<800]) == expected(400..<800))
    #expect(b.snapshot().framesConcealed == 100)
}

@Test func underrunRebuffersAndContinues() {
    let b = makeBuffer()
    b.feed(0..<6)
    #expect(b.read(600) == expected(0..<600))
    #expect(b.read(100) == zeros(100))
    #expect(b.snapshot().underruns == 1)
    #expect(!b.snapshot().isPlaying)

    b.feed(6..<11) // continues the same timeline
    #expect(b.read(500) == expected(600..<1100))
}

@Test func resumeAfterPauseSkipsTheGap() {
    let b = makeBuffer()
    b.feed(0..<6)
    _ = b.read(700) // drain + underrun
    // Sender resumes 1500 frames later on the same timeline (below the resync threshold).
    b.feed(21..<27)
    #expect(b.read(600) == expected(2100..<2700))
    #expect(b.snapshot().streamStarts == 1)
}

@Test func newSSRCStartsNewStream() {
    let b = makeBuffer()
    b.feed(0..<6, ssrc: 1)
    _ = b.read(300)
    b.feed(0..<6, base: 900_000, ssrc: 2)
    #expect(b.read(600) == expected(0..<600))
    #expect(b.snapshot().streamStarts == 2)
}

@Test func bigTimestampJumpStartsNewStream() {
    let b = makeBuffer()
    b.feed(0..<6)
    _ = b.read(300)
    b.feed(0..<6, base: 1000 + 50_000)
    #expect(b.read(600) == expected(0..<600))
    #expect(b.snapshot().streamStarts == 2)
}

@Test func latePacketIsDropped() {
    let b = makeBuffer()
    b.feed(0..<6)
    _ = b.read(300)
    b.feed(packet(1)) // already played
    #expect(b.snapshot().packetsLate == 1)
    #expect(b.read(300) == expected(300..<600))
}

@Test func malformedPacketsAreCounted() {
    let b = makeBuffer()
    b.feed(TestPacket(payload: [1, 2, 3])) // not a whole frame
    b.feed(TestPacket(payload: []))
    [UInt8](repeating: 0, count: 5).withUnsafeBytes { b.receive(datagram: $0) }
    let s = b.snapshot()
    #expect(s.packetsMalformed == 3)
    #expect(s.packetsReceived == 0)
}

@Test func handlesTimestampWraparound() {
    let b = makeBuffer()
    let base = UInt32.max - 250
    b.feed(0..<6, base: base)
    #expect(b.read(600) == expected(0..<600))
    #expect(b.snapshot().underruns == 0)
}

@Test func writesInterleavedOutput() {
    let b = makeBuffer()
    b.feed(0..<5)
    var out = [Float](repeating: .nan, count: 1000)
    let abl = AudioBufferList.allocate(maximumBuffers: 1)
    defer { free(abl.unsafeMutablePointer) }
    out.withUnsafeMutableBufferPointer { p in
        abl[0] = AudioBuffer(mNumberChannels: 2, mDataByteSize: 4000, mData: p.baseAddress)
        b.read(frameCount: 500, into: abl.unsafeMutablePointer)
    }
    let ints = out.map { Int16(($0 * 32768).rounded()) }
    let want = expected(0..<500).flatMap { [$0, $0] }
    #expect(ints == want)
}

@Test func resetReturnsToIdle() {
    let b = makeBuffer()
    b.feed(0..<6)
    _ = b.read(100)
    b.reset()
    #expect(b.read(100) == zeros(100))
    b.feed(0..<6, base: 5000)
    #expect(b.read(600) == expected(0..<600))
}
