import Darwin

/// Polyphase windowed-sinc coefficients for fractional-delay interpolation.
///
/// Row `p` holds the taps for a read position `p / phases` of a sample past an
/// input frame; rows are linearly interpolated for positions in between.
/// Full-band (cutoff at Nyquist) since ratios stay within a fraction of a
/// percent of 1. Row 0 is an exact identity, so a ratio of exactly 1 is bit-exact.
final class SincTable: @unchecked Sendable {
    static let taps = 32
    static let phases = 512
    static let shared = SincTable()

    /// (phases + 1) × taps, row-major. Immutable after init.
    let coefficients: UnsafeMutablePointer<Float>

    private init(beta: Double = 8.0) {
        let taps = Self.taps
        let phases = Self.phases
        coefficients = .allocate(capacity: (phases + 1) * taps)
        let i0Beta = besselI0(beta)
        var row = [Double](repeating: 0, count: taps)
        for p in 0...phases {
            let mu = Double(p) / Double(phases)
            for k in 0..<taps {
                // Distance from the output point to input frame k of the window.
                let d = Double(k - (taps / 2 - 1)) - mu
                if d == d.rounded() {
                    row[k] = d == 0 ? 1 : 0 // exact zeros/ones at integer positions
                } else {
                    let t = d / Double(taps / 2)
                    let window = abs(t) < 1 ? besselI0(beta * (1 - t * t).squareRoot()) / i0Beta : 0
                    row[k] = sin(.pi * d) / (.pi * d) * window
                }
            }
            let sum = row.reduce(0, +) // normalize to unity gain at DC
            for k in 0..<taps { coefficients[p * taps + k] = Float(row[k] / sum) }
        }
    }
}

private func besselI0(_ x: Double) -> Double {
    var sum = 1.0
    var term = 1.0
    let q = x * x / 4
    for k in 1..<64 {
        term *= q / Double(k * k)
        sum += term
        if term < 1e-15 * sum { break }
    }
    return sum
}

/// Streams interleaved frames through a band-limited resampler whose ratio can
/// change at any time. `ratio` is input frames consumed per output frame:
/// above 1 drains the input faster, below 1 slower.
///
/// Usage: while `needsInput`, `push` the next input frame; then `next` produces
/// one output frame. Not thread-safe; never allocates after init.
final class Resampler {
    static let historyFrames = 64 // power of two, > taps

    let channels: Int
    var ratio: Double = 1

    private let coefficients = SincTable.shared.coefficients
    private let history: UnsafeMutablePointer<Float>
    private let mask = Resampler.historyFrames - 1
    private var written = 0   // input frames pushed so far
    private var position = 0  // input frame the next output is aligned to
    private var fraction = 0.0

    init(channels: Int) {
        self.channels = channels
        history = .allocate(capacity: Self.historyFrames * channels)
        history.initialize(repeating: 0, count: Self.historyFrames * channels)
    }

    deinit { history.deallocate() }

    /// True until the frames the next output depends on have been pushed.
    var needsInput: Bool { written <= position + SincTable.taps / 2 }

    func push(_ frame: UnsafePointer<Float>) {
        (history + (written & mask) * channels).update(from: frame, count: channels)
        written += 1
    }

    /// Writes one output frame (`channels` floats). Requires `!needsInput`.
    func next(into out: UnsafeMutablePointer<Float>) {
        let taps = SincTable.taps
        let scaled = fraction * Double(SincTable.phases)
        let phase = min(Int(scaled), SincTable.phases - 1)
        let t = Float(scaled - Double(phase))
        let c0 = coefficients + phase * taps
        let c1 = c0 + taps
        let first = position - (taps / 2 - 1)

        for c in 0..<channels { out[c] = 0 }
        for k in 0..<taps {
            let coefficient = c0[k] + (c1[k] - c0[k]) * t
            if coefficient == 0 { continue }
            let src = history + ((first + k) & mask) * channels
            for c in 0..<channels { out[c] += coefficient * src[c] }
        }

        fraction += ratio
        let whole = Int(fraction)
        position += whole
        fraction -= Double(whole)
    }

    /// Forgets all input; the next output aligns with the next pushed frame.
    func reset() {
        history.update(repeating: 0, count: Self.historyFrames * channels)
        written = 0
        position = 0
        fraction = 0
    }
}
