/// The audio format agreed in `docs/protocol.md`: L16 (signed 16-bit big-endian PCM),
/// interleaved, over RTP with a clock equal to the sample rate.
public struct StreamFormat: Sendable, Equatable {
    public var sampleRate: Double
    public var channels: Int
    public var bytesPerSample: Int

    public init(sampleRate: Double, channels: Int, bytesPerSample: Int) {
        self.sampleRate = sampleRate
        self.channels = channels
        self.bytesPerSample = bytesPerSample
    }

    public var bytesPerFrame: Int { channels * bytesPerSample }

    /// The only format the sender is configured to produce.
    public static let l16Stereo48k = StreamFormat(sampleRate: 48_000, channels: 2, bytesPerSample: 2)
}

public enum StreamDefaults {
    /// UDP port the app listens on. Must match `destination.port` in the PipeWire config.
    public static let port: UInt16 = 46_000
}
