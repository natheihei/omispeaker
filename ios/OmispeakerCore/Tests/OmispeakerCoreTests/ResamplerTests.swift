import Darwin
import Testing
@testable import OmispeakerCore

/// Runs `input` (mono) through a resampler at `ratio`; returns `count` outputs.
private func resample(_ input: (Int) -> Float, ratio: Double, count: Int) -> [Float] {
    let r = Resampler(channels: 1)
    r.ratio = ratio
    var next = 0
    var out = [Float]()
    var frame: Float = 0
    var sample: Float = 0
    for _ in 0..<count {
        while r.needsInput {
            frame = input(next)
            next += 1
            r.push(&frame)
        }
        r.next(into: &sample)
        out.append(sample)
    }
    return out
}

@Test func ratioOneIsBitExact() {
    var rng = SystemRandomNumberGenerator()
    let input = (0..<2000).map { _ in Float.random(in: -1...1, using: &rng) }
    let out = resample({ $0 < input.count ? input[$0] : 0 }, ratio: 1, count: 1900)
    #expect(out == Array(input[0..<1900]))
}

@Test(arguments: [1.0013, 0.9987, 1.002])
func resampledSineMatchesAnalyticSine(ratio: Double) {
    // Output frame n samples the input at position n * ratio.
    let w = 2 * Double.pi * 3000 / 48_000
    let out = resample({ Float(sin(w * Double($0))) }, ratio: ratio, count: 6000)
    var worst: Double = 0
    for n in 100..<out.count {
        worst = max(worst, abs(Double(out[n]) - sin(w * Double(n) * ratio)))
    }
    #expect(worst < 1e-3) // better than -60 dB
}

@Test func stereoChannelsStayIndependent() {
    let r = Resampler(channels: 2)
    r.ratio = 1.001
    var frame: [Float] = [0, 0]
    var out: [Float] = [0, 0]
    var i = 0
    for _ in 0..<500 {
        while r.needsInput {
            frame = [1, -1] // constant, opposite per channel
            i += 1
            r.push(frame)
        }
        r.next(into: &out)
    }
    #expect(abs(out[0] - 1) < 1e-5)
    #expect(abs(out[1] + 1) < 1e-5)
}
