/// Measures how late packets arrive compared with the best case seen recently.
///
/// Each packet's transit time is `arrival - timestamp` (both in frames, so the
/// unknown clock offset cancels out of differences). Lateness is transit minus
/// the smallest transit in the window; the peak lateness over the window is how
/// much buffer is needed to ride out the network's jitter.
///
/// History is kept in one-second buckets over a sliding window, so a burst of
/// jitter raises the estimate immediately and stops counting once it ages out.
struct JitterEstimator {
    private let bucketFrames: Int64
    private var mins: [Int64]
    private var maxs: [Int64]
    private var counts: [Int]
    private var currentBucket: Int64 = .min

    private var started = false
    private var lastTimestamp: UInt32 = 0
    private var extendedTimestamp: Int64 = 0

    /// Packets needed in the window before an estimate is reported.
    static let minimumPackets = 20

    init(sampleRate: Double, windowSeconds: Double) {
        bucketFrames = Int64(sampleRate)
        let buckets = max(1, Int(windowSeconds.rounded()))
        mins = Array(repeating: .max, count: buckets)
        maxs = Array(repeating: .min, count: buckets)
        counts = Array(repeating: 0, count: buckets)
    }

    mutating func reset() {
        for i in counts.indices {
            mins[i] = .max
            maxs[i] = .min
            counts[i] = 0
        }
        currentBucket = .min
        started = false
    }

    /// `arrivalFrame`: arrival time in frames on the local clock.
    mutating func record(arrivalFrame: Int64, timestamp: UInt32) {
        if started {
            extendedTimestamp += Int64(Int32(bitPattern: timestamp &- lastTimestamp))
        } else {
            extendedTimestamp = Int64(timestamp)
            started = true
        }
        lastTimestamp = timestamp
        let transit = arrivalFrame - extendedTimestamp

        let bucket = arrivalFrame / bucketFrames
        if bucket != currentBucket {
            // Clear buckets that the window moved past (at most all of them).
            let steps = currentBucket == .min ? Int64(counts.count) : min(Int64(counts.count), max(0, bucket - currentBucket))
            for s in 0..<steps {
                let i = index(bucket - s)
                mins[i] = .max
                maxs[i] = .min
                counts[i] = 0
            }
            currentBucket = bucket
        }
        let i = index(bucket)
        mins[i] = min(mins[i], transit)
        maxs[i] = max(maxs[i], transit)
        counts[i] += 1
    }

    /// Peak lateness in frames over the window, or nil with too little data.
    var peakLateness: Int? {
        var total = 0
        var lowest = Int64.max
        var highest = Int64.min
        for i in counts.indices where counts[i] > 0 {
            total += counts[i]
            lowest = min(lowest, mins[i])
            highest = max(highest, maxs[i])
        }
        guard total >= Self.minimumPackets else { return nil }
        return Int(highest - lowest)
    }

    private func index(_ bucket: Int64) -> Int {
        Int(((bucket % Int64(counts.count)) + Int64(counts.count)) % Int64(counts.count))
    }
}
