import Testing
@testable import OmispeakerCore

// MARK: - Helpers

private let dc: Float = 0.5 // test signal: constant 0.5, so the gain envelope is visible directly
private let dcSample = Int16(16_384)

private func dcPacket(_ k: Int, frames: Int = 100) -> TestPacket {
    TestPacket.l16(frames: frames, sequence: UInt16(truncatingIfNeeded: k),
                   timestamp: UInt32(truncatingIfNeeded: k * frames)) { _ in dcSample }
}

private func config(_ edit: (inout JitterBufferConfiguration) -> Void) -> JitterBuffer {
    var c = JitterBufferConfiguration()
    c.adaptive = false
    c.initialDelay = 0.010
    c.driftCorrection = false
    c.fadeDuration = 0.005 // 240 frames
    edit(&c)
    return JitterBuffer(configuration: c)
}

/// Largest jump between consecutive samples.
private func maxStep(_ x: [Float]) -> Float {
    zip(x, x.dropFirst()).map { abs($1 - $0) }.max() ?? 0
}

private let fadeStep = dc / 240 + 1e-5

/// Simulated sender + network + audio output on a shared virtual clock.
private final class Simulation {
    let buffer: JitterBuffer
    let packetFrames = 320
    var time = 1000.0               // seconds on the virtual clock
    var senderRate = 1.0            // > 1: sender's clock runs fast
    var sending = true
    var delay: (Int) -> Double = { _ in 0 } // extra network delay per packet
    var fills: [Int] = []           // buffer level after each read, while recording
    var recording = false

    private var next = 0
    private var nextSend = 1000.0
    private var inFlight: [(arrival: Double, packet: TestPacket)] = []

    init(_ buffer: JitterBuffer) { self.buffer = buffer }

    func run(seconds: Double, readFrames: Int = 256) {
        for _ in 0..<Int(seconds * 48_000 / Double(readFrames)) {
            time += Double(readFrames) / 48_000
            while sending, nextSend <= time {
                let p = TestPacket.l16(frames: packetFrames, sequence: UInt16(truncatingIfNeeded: next),
                                       timestamp: UInt32(truncatingIfNeeded: next * packetFrames)) { _ in dcSample }
                inFlight.append((nextSend + delay(next), p))
                next += 1
                nextSend += Double(packetFrames) / 48_000 / senderRate
            }
            inFlight.sort { $0.arrival < $1.arrival }
            while let first = inFlight.first, first.arrival <= time {
                buffer.feed(first.packet, now: UInt64(first.arrival * 1e9))
                inFlight.removeFirst()
            }
            _ = buffer.readFloats(readFrames)
            if recording { fills.append(buffer.snapshot().bufferedFrames) }
        }
    }

    /// Sender goes quiet for `seconds` (RTP timestamps continue afterwards).
    func silence(_ seconds: Double) {
        sending = false
        run(seconds: seconds)
        sending = true
        nextSend = time
    }

    func averageFill(over seconds: Double) -> Double {
        fills = []
        recording = true
        run(seconds: seconds)
        recording = false
        return Double(fills.reduce(0, +)) / Double(fills.count)
    }
}

// MARK: - Fades

@Test func fadesInWhenPlaybackStarts() {
    let b = config { _ in }
    for k in 0..<10 { b.feed(dcPacket(k)) }
    let out = b.readFloats(480).left
    #expect(out[0] > 0 && out[0] < 0.01)
    #expect(abs(out[239] - dc) < 1e-4)
    #expect(out[300...].allSatisfy { abs($0 - dc) < 1e-4 })
    #expect(maxStep(out) <= fadeStep)
}

@Test func fadesAroundAMissingPacket() {
    let b = config { _ in }
    for k in 0..<12 where k != 5 { b.feed(dcPacket(k)) } // frames 500..<600 missing
    let out = b.readFloats(900).left
    #expect(abs(out[259] - dc) < 1e-4)                     // full level until the fade starts
    #expect(abs(out[499]) < 1e-4)                          // faded out exactly at the gap
    #expect(out[500..<600].allSatisfy { $0 == 0 })         // the gap itself is silent
    #expect(out[600] > 0 && out[600] < 0.01)               // fades back in after it
    #expect(abs(out[839] - dc) < 1e-4)
    #expect(maxStep(out) <= fadeStep)
    #expect(b.snapshot().framesConcealed == 100)
}

@Test func fadesOutBeforeRunningDry() {
    let b = config { _ in }
    for k in 0..<10 { b.feed(dcPacket(k)) } // 1000 frames, then nothing
    let out = b.readFloats(1100).left
    #expect(abs(out[759] - dc) < 1e-4)
    #expect(abs(out[999]) < 1e-4)
    #expect(out[1000...].allSatisfy { $0 == 0 })
    #expect(maxStep(out) <= fadeStep)
    #expect(b.snapshot().underruns == 1)
}

// MARK: - Drift

@Test(arguments: [1.0015, 0.9985])
func driftCorrectionHoldsTheTarget(senderRate: Double) {
    let b = config {
        $0.initialDelay = 0.040 // 1920 frames
        $0.driftCorrection = true
        $0.driftResponseTime = 2 // fast, so the test is short
    }
    let sim = Simulation(b)
    sim.senderRate = senderRate
    sim.run(seconds: 20)
    let average = sim.averageFill(over: 2)
    let s = b.snapshot()
    // Uncorrected, ±1500 ppm would move the buffer by ±1440 frames over 20 s.
    #expect(abs(average - 1920) < 400, "average fill \(average)")
    #expect(abs(s.rateAdjustment - (senderRate - 1)) < 300e-6, "adjustment \(s.rateAdjustment)")
    #expect(s.underruns == 0)
    #expect(s.skips == 0)
}

// MARK: - Skip

@Test func dropsExcessDelayAfterABurst() {
    let b = config { $0.initialDelay = 0.030 } // 1440 frames
    for k in 0..<45 { b.feed(dcPacket(k, frames: 320)) } // 300 ms arrives at once
    var out: [Float] = []
    for k in 45..<245 {                                  // then real time: 1 packet per read
        b.feed(dcPacket(k, frames: 320))
        out += b.readFloats(320).left
    }
    let s = b.snapshot()
    #expect(s.skips == 1)
    #expect(s.underruns == 0)
    #expect(s.bufferedFrames >= 1440 - 320 && s.bufferedFrames <= 1440 + 640, "fill \(s.bufferedFrames)")
    #expect(maxStep(out) <= fadeStep)
}

// MARK: - Adaptive target

@Test func targetFollowsJitter() {
    let b = config {
        $0.adaptive = true
        $0.minimumDelay = 0.020 // 960 frames
        $0.fadeDuration = 0
    }
    let sim = Simulation(b)
    sim.delay = { $0 % 10 == 0 ? 0.050 : 0 } // every 10th packet 50 ms late
    sim.run(seconds: 3)
    var s = b.snapshot()
    #expect(abs(s.jitterFrames - 2400) <= 100, "jitter \(s.jitterFrames)")
    // jitter + render quantum (256) + 5 ms slack (240)
    #expect(abs(s.targetFrames - (2400 + 256 + 240)) <= 150, "target \(s.targetFrames)")
    #expect(s.underruns == 0)

    sim.delay = { _ in 0 }   // network calms down; jitter ages out of the 30 s window
    sim.run(seconds: 32)
    s = b.snapshot()
    #expect(s.targetFrames == 960, "target \(s.targetFrames)")
}

@Test func underrunRaisesTargetUntilSenderPauses() {
    let b = config {
        $0.adaptive = true
        $0.minimumDelay = 0.020 // 960 frames
        $0.fadeDuration = 0
    }
    let sim = Simulation(b)
    sim.run(seconds: 2)
    #expect(b.snapshot().targetFrames == 960)

    sim.silence(0.3)           // a network stall shorter than the pause threshold
    var s = b.snapshot()
    #expect(s.underruns == 1)
    #expect(s.targetFrames == 960 + 960, "target \(s.targetFrames)")
    sim.run(seconds: 5)
    #expect(b.snapshot().targetFrames == 1920) // penalty is held

    sim.silence(1.0)           // the sender paused: not the network's fault
    sim.run(seconds: 1)
    s = b.snapshot()
    #expect(s.targetFrames == 960, "target \(s.targetFrames)")
}
