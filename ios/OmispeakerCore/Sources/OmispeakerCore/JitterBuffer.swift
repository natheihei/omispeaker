import AVFAudio
import Darwin
import os

public struct JitterBufferConfiguration: Sendable {
    public var format: StreamFormat = .l16Stereo48k

    // Delay target
    /// Adapt the target delay to measured network jitter. If false, `initialDelay` is used throughout.
    public var adaptive = true
    public var minimumDelay = 0.030
    public var maximumDelay = 0.300
    /// Target used until enough packets have been seen to measure jitter.
    public var initialDelay = 0.060
    /// Extra delay added after an underrun, held for `jitterWindow`.
    public var underrunPenalty = 0.020
    /// How far back jitter (and an underrun penalty) is remembered, in seconds.
    public var jitterWindow = 30.0
    /// A gap this long between packets means the sender paused rather than stalled.
    public var pauseThreshold = 0.5

    // Smoothing
    /// Length of the fades applied where the buffer itself creates a gap. 0 disables fades.
    public var fadeDuration = 0.005
    /// Resample by up to ±`maxRateAdjustment` to hold the buffer at its target.
    public var driftCorrection = true
    public var maxRateAdjustment = 0.002
    /// Time constant of the drift controller (seconds); smaller reacts faster.
    public var driftResponseTime = 50.0
    /// If the buffer holds this much more than the target, drop the excess at once.
    public var skipThreshold = 0.100

    // Storage
    /// Ring size in frames. Must be a power of two. 65 536 frames ≈ 1.4 s at 48 kHz.
    public var capacityFrames = 1 << 16
    /// A timestamp jump larger than this is treated as a new stream.
    public var resyncThresholdFrames = 48_000

    public init() {}

    func frames(_ seconds: Double) -> Int { Int((seconds * format.sampleRate).rounded()) }
}

public struct JitterBufferStats: Sendable, Equatable {
    public var packetsReceived = 0
    public var packetsMalformed = 0
    /// Packets that arrived after their play-out time (dropped fully or partly).
    public var packetsLate = 0
    /// Frames played as silence because their packet was missing.
    public var framesConcealed = 0
    /// Times the buffer ran dry while playing.
    public var underruns = 0
    /// Times playback restarted on a new stream (first packet, SSRC change, big jump).
    public var streamStarts = 0
    /// Times excess delay was dropped at once.
    public var skips = 0
    public var bufferedFrames = 0
    /// Current target delay in frames.
    public var targetFrames = 0
    /// Measured peak network jitter in frames (0 until measured).
    public var jitterFrames = 0
    /// Current resampling adjustment: +0.0001 means consuming 100 ppm faster than real time.
    public var rateAdjustment = 0.0
    /// Largest number of frames the audio output asked for at once.
    public var renderQuantumFrames = 0
    public var isPlaying = false
    public var lastPayloadType: UInt8?
    /// Largest payload seen in the current stream.
    public var maxPayloadBytes = 0
    public var lastSSRC: UInt32?
    /// `clock_gettime_nsec_np(CLOCK_UPTIME_RAW)` of the last valid packet, 0 if none.
    public var lastPacketUptimeNanos: UInt64 = 0

    public init() {}
}

/// Reorders incoming RTP audio and hands it to the audio render thread.
///
/// - Samples are stored in a ring indexed by RTP timestamp, so out-of-order and
///   duplicate packets land in the right place and missing ones play as silence.
/// - Playback starts once the buffer holds the target delay. The target adapts
///   to measured jitter and rises for a while after an underrun.
/// - Clock drift between sender and phone is absorbed by resampling within a
///   fraction of a percent, steering the buffer level towards the target.
/// - Short fades are applied only where the buffer itself cuts the audio: stream
///   start, a missing packet, running dry, or dropping excess delay.
///
/// `receive` runs on the network queue and `read` on the real-time render thread.
/// Both take a short unfair lock and never allocate.
public final class JitterBuffer: @unchecked Sendable {
    private enum Phase { case idle, buffering, playing }

    public let configuration: JitterBufferConfiguration
    private let channels: Int
    private let capacity: Int
    private let mask: Int
    private let sampleRate: Double
    private let fadeFrames: Int
    private let gainStep: Float
    private let maxFrames: Int
    private let skipFrames: Int
    private let pauseFrames: Int64
    private let kp: Double // per second of buffer error
    private let ki: Double

    private let samples: UnsafeMutablePointer<Float> // capacity × channels, interleaved
    private let present: UnsafeMutablePointer<Bool>  // capacity
    private let frameIn: UnsafeMutablePointer<Float> // one frame of scratch
    private let frameOut: UnsafeMutablePointer<Float>
    private let resampler: Resampler
    private let lock: UnsafeMutablePointer<os_unfair_lock>

    // All below guarded by `lock`.
    private var phase = Phase.idle
    private var ssrc: UInt32 = 0
    private var pullHead: UInt32 = 0 // RTP timestamp of the next frame to take from the ring
    private var writeEnd: UInt32 = 0 // one past the newest frame written
    private var gain: Float = 0
    private var mutedFrames = 0 // pulls left before a gap seen ahead has passed
    private var skipPending = false
    private var averageFill = 0.0
    private var integral = 0.0

    private var estimator: JitterEstimator
    private var minFrames: Int
    private var jitterTarget: Int // target from measured jitter, before penalty and limits
    private var targetFrames: Int
    private var penaltyFrames = 0
    private var penaltyUntil: Int64 = 0 // arrival frame
    private var lastArrivalFrame: Int64 = .min
    private var stats = JitterBufferStats()

    public init(configuration: JitterBufferConfiguration = .init()) {
        let c = configuration
        precondition(c.capacityFrames > 0 && c.capacityFrames & (c.capacityFrames - 1) == 0,
                     "capacityFrames must be a power of two")
        let largestTarget = c.adaptive ? max(c.maximumDelay, c.initialDelay) : c.initialDelay
        precondition(c.frames(largestTarget + c.skipThreshold) < c.capacityFrames / 2,
                     "delays too large for capacity")
        self.configuration = c
        channels = c.format.channels
        capacity = c.capacityFrames
        mask = capacity - 1
        sampleRate = c.format.sampleRate
        fadeFrames = c.frames(c.fadeDuration)
        gainStep = fadeFrames > 0 ? 1 / Float(fadeFrames) : 1
        minFrames = c.frames(c.minimumDelay)
        maxFrames = max(c.frames(c.maximumDelay), minFrames)
        skipFrames = c.frames(c.skipThreshold)
        pauseFrames = Int64(c.frames(c.pauseThreshold))
        kp = 1 / c.driftResponseTime
        ki = kp * kp / 4 // critically damped
        jitterTarget = c.frames(c.initialDelay)
        targetFrames = c.adaptive ? min(max(jitterTarget, minFrames), maxFrames) : max(jitterTarget, 1)
        estimator = JitterEstimator(sampleRate: sampleRate, windowSeconds: c.jitterWindow)

        samples = .allocate(capacity: capacity * channels)
        samples.initialize(repeating: 0, count: capacity * channels)
        present = .allocate(capacity: capacity)
        present.initialize(repeating: false, count: capacity)
        frameIn = .allocate(capacity: channels)
        frameIn.initialize(repeating: 0, count: channels)
        frameOut = .allocate(capacity: channels)
        frameOut.initialize(repeating: 0, count: channels)
        resampler = Resampler(channels: channels)
        lock = .allocate(capacity: 1)
        lock.initialize(to: os_unfair_lock())
        stats.targetFrames = targetFrames
    }

    deinit {
        samples.deallocate()
        present.deallocate()
        frameIn.deallocate()
        frameOut.deallocate()
        lock.deallocate()
    }

    // MARK: - Network side

    /// Parses one UDP datagram and stores its audio. Malformed packets are counted and ignored.
    public func receive(datagram: UnsafeRawBufferPointer, now: UInt64 = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)) {
        let bytesPerFrame = configuration.format.bytesPerFrame
        guard let packet = try? RTPPacket.parse(datagram),
              !packet.payloadRange.isEmpty,
              packet.payloadRange.count % bytesPerFrame == 0,
              packet.payloadRange.count / bytesPerFrame <= capacity / 2
        else {
            withLock { stats.packetsMalformed += 1 }
            return
        }
        let payload = UnsafeRawBufferPointer(rebasing: datagram[packet.payloadRange])
        let frames = payload.count / bytesPerFrame
        // Arrival time in frames: ns → µs, then × rate / 1e6 (no overflow for years of uptime).
        let arrival = Int64(now / 1000) * Int64(sampleRate) / 1_000_000
        withLock { insertLocked(packet, payload: payload, frames: frames, now: now, arrival: arrival) }
    }

    private func insertLocked(_ packet: RTPPacket, payload: UnsafeRawBufferPointer, frames: Int, now: UInt64, arrival: Int64) {
        stats.packetsReceived += 1
        stats.lastPayloadType = packet.payloadType
        stats.lastSSRC = packet.ssrc
        stats.lastPacketUptimeNanos = now

        // A long silence from the sender is a pause, not network trouble: forget
        // jitter history (transit jumps across it) and any underrun penalty.
        let paused = lastArrivalFrame != .min && arrival - lastArrivalFrame > pauseFrames
        lastArrivalFrame = arrival
        if paused {
            estimator.reset()
            penaltyUntil = 0
        }

        let ts = packet.timestamp
        if phase == .idle || packet.ssrc != ssrc {
            startStreamLocked(at: ts, ssrc: packet.ssrc)
        }

        var offset = Int(Int32(bitPattern: ts &- pullHead))
        if abs(offset) > configuration.resyncThresholdFrames {
            // Sender restarted or resumed with a new timeline.
            startStreamLocked(at: ts, ssrc: packet.ssrc)
            offset = 0
        } else if offset > 0, phase == .buffering, fillLocked == 0 {
            // Nothing buffered (e.g. sender paused, then resumed later on the same
            // timeline): start from this packet instead of playing the gap as silence.
            pullHead = ts
            writeEnd = ts
            offset = 0
            estimator.reset()
        }
        if offset + frames > capacity {
            // Far ahead of the playhead (render side stalled): start over here.
            startStreamLocked(at: ts, ssrc: packet.ssrc)
            offset = 0
        }

        stats.maxPayloadBytes = max(stats.maxPayloadBytes, payload.count)
        if phase == .buffering, fillLocked == 0 {
            // First packet into an empty buffer (start, or after running dry): the
            // timing gap before it says nothing about network jitter. Stalls that
            // emptied the buffer are covered by the underrun penalty instead.
            estimator.reset()
        }
        if configuration.adaptive {
            estimator.record(arrivalFrame: arrival, timestamp: ts)
            updateTargetLocked()
        }

        var first = 0
        if offset < 0 {
            stats.packetsLate += 1
            first = -offset
            if first >= frames { return }
        }

        for i in first..<frames {
            let slot = Int(ts &+ UInt32(i)) & mask
            L16.decode(payload, sampleOffset: i * channels, into: samples + slot * channels, sampleCount: channels)
            present[slot] = true
        }

        let end = ts &+ UInt32(frames)
        if Int32(bitPattern: end &- writeEnd) > 0 { writeEnd = end }
        stats.bufferedFrames = fillLocked
    }

    private func startStreamLocked(at ts: UInt32, ssrc newSSRC: UInt32) {
        present.update(repeating: false, count: capacity)
        ssrc = newSSRC
        pullHead = ts
        writeEnd = ts
        phase = .buffering
        gain = 0
        mutedFrames = 0
        skipPending = false
        estimator.reset()
        stats.streamStarts += 1
        stats.maxPayloadBytes = 0
    }

    /// Frames between the pull head and the newest written frame (holes included).
    private var fillLocked: Int { max(0, Int(Int32(bitPattern: writeEnd &- pullHead))) }

    private func updateTargetLocked() {
        guard configuration.adaptive else { return }
        if let peak = estimator.peakLateness {
            // Headroom for the output's own chunking, the fade, and a little slack.
            let margin = stats.renderQuantumFrames + fadeFrames + configuration.frames(0.005)
            jitterTarget = peak + margin
            stats.jitterFrames = peak
        }
        var want = jitterTarget
        if lastArrivalFrame < penaltyUntil { want = max(want, penaltyFrames) }
        targetFrames = min(max(want, minFrames), maxFrames)
        stats.targetFrames = targetFrames
    }

    // MARK: - Render side

    /// Fills `frameCount` frames of Float32 output. Supports one interleaved buffer
    /// or one buffer per channel. Outputs exact zeros when nothing is playable.
    public func read(frameCount: Int, into bufferList: UnsafeMutablePointer<AudioBufferList>) {
        let buffers = UnsafeMutableAudioBufferListPointer(bufferList)
        guard buffers.count > 0 else { return }
        let interleaved = buffers.count == 1
        let outChannels = interleaved ? Int(buffers[0].mNumberChannels) : buffers.count
        let stride = interleaved ? outChannels : 1

        @inline(__always) func out(_ channel: Int) -> UnsafeMutablePointer<Float>? {
            let buffer = buffers[interleaved ? 0 : channel]
            return buffer.mData?.assumingMemoryBound(to: Float.self).advanced(by: interleaved ? channel : 0)
        }

        os_unfair_lock_lock(lock)
        if frameCount > stats.renderQuantumFrames { stats.renderQuantumFrames = frameCount }
        if phase == .buffering, fillLocked >= targetFrames { startPlayingLocked() }

        var produced = 0
        if phase == .playing {
            steerLocked(frameCount: frameCount)
            let resample = configuration.driftCorrection
            while produced < frameCount {
                if resample {
                    var dry = false
                    while resampler.needsInput {
                        if !pullFrameLocked(into: frameIn) { dry = true; break }
                        resampler.push(frameIn)
                    }
                    if dry { underrunLocked(); break }
                    resampler.next(into: frameOut)
                } else if !pullFrameLocked(into: frameOut) {
                    underrunLocked()
                    break
                }
                for c in 0..<outChannels {
                    out(c)?[produced * stride] = frameOut[min(c, channels - 1)]
                }
                produced += 1
            }
        }
        stats.bufferedFrames = fillLocked
        stats.isPlaying = phase == .playing
        os_unfair_lock_unlock(lock)

        if produced < frameCount {
            for c in 0..<outChannels {
                guard let p = out(c) else { continue }
                for i in produced..<frameCount { p[i * stride] = 0 }
            }
        }
    }

    private func startPlayingLocked() {
        phase = .playing
        gain = 0
        mutedFrames = 0
        resampler.reset()
        averageFill = Double(fillLocked)
    }

    private func underrunLocked() {
        phase = .buffering
        gain = 0
        mutedFrames = 0
        stats.underruns += 1
        if configuration.adaptive {
            penaltyFrames = min(targetFrames + configuration.frames(configuration.underrunPenalty), maxFrames)
            penaltyUntil = lastArrivalFrame + Int64(configuration.frames(configuration.jitterWindow))
            updateTargetLocked()
        }
    }

    /// Drift control: nudges the resampling ratio so the average fill tracks the
    /// target; schedules a skip if far too much is buffered.
    private func steerLocked(frameCount: Int) {
        let dt = Double(frameCount) / sampleRate
        averageFill += (Double(fillLocked) - averageFill) * min(1, dt / 1.0) // ~1 s smoothing
        let error = (averageFill - Double(targetFrames)) / sampleRate          // seconds

        if configuration.driftCorrection {
            let limit = configuration.maxRateAdjustment
            integral = min(max(integral + ki * error * dt, -limit / 2), limit / 2)
            let adjustment = min(max(kp * error + integral, -limit), limit)
            resampler.ratio = 1 + adjustment
            stats.rateAdjustment = adjustment
        }
        if !skipPending, averageFill - Double(targetFrames) > Double(skipFrames) {
            skipPending = true
        }
    }

    /// Takes the next frame from the ring, applying the fade gain. Returns false
    /// when the ring is empty.
    private func pullFrameLocked(into dst: UnsafeMutablePointer<Float>) -> Bool {
        guard writeEnd != pullHead else { return false }
        let slot = Int(pullHead) & mask
        let has = present[slot]

        // Fade out ahead of a gap (missing packet or end of data) so the gain
        // reaches zero exactly where the audio stops, and stay muted until the
        // last missing frame seen ahead has passed; then fade back in.
        if !present[Int(pullHead &+ UInt32(fadeFrames)) & mask] {
            mutedFrames = fadeFrames + 1
        }
        let want: Float = has && mutedFrames == 0 && !skipPending ? 1 : 0
        if mutedFrames > 0 { mutedFrames -= 1 }
        if gain < want {
            gain = min(want, gain + gainStep)
        } else if gain > want {
            gain = max(want, gain - gainStep)
        }

        if has {
            let src = samples + slot * channels
            for c in 0..<channels { dst[c] = src[c] * gain }
        } else {
            for c in 0..<channels { dst[c] = 0 }
            stats.framesConcealed += 1
        }
        present[slot] = false
        pullHead &+= 1

        if skipPending, gain == 0 { skipExcessLocked() }
        return true
    }

    private func skipExcessLocked() {
        let excess = fillLocked - targetFrames
        if excess > 0 {
            for i in 0..<excess { present[Int(pullHead &+ UInt32(i)) & mask] = false }
            pullHead &+= UInt32(excess)
            stats.skips += 1
        }
        skipPending = false
        averageFill = Double(fillLocked)
    }

    // MARK: - Control

    /// Drops everything; the next packet starts a new stream.
    public func reset() {
        withLock {
            present.update(repeating: false, count: capacity)
            phase = .idle
            pullHead = 0
            writeEnd = 0
            gain = 0
            mutedFrames = 0
            skipPending = false
            integral = 0
            resampler.ratio = 1
            estimator.reset()
            penaltyUntil = 0
            lastArrivalFrame = .min
            stats.bufferedFrames = 0
            stats.isPlaying = false
            stats.rateAdjustment = 0
        }
    }

    /// Changes the lower bound of the adaptive target (seconds).
    public func setMinimumDelay(_ seconds: Double) {
        withLock {
            minFrames = min(configuration.frames(seconds), maxFrames)
            updateTargetLocked()
        }
    }

    public func snapshot() -> JitterBufferStats {
        withLock { stats }
    }

    @inline(__always)
    private func withLock<R>(_ body: () -> R) -> R {
        os_unfair_lock_lock(lock)
        defer { os_unfair_lock_unlock(lock) }
        return body()
    }
}
