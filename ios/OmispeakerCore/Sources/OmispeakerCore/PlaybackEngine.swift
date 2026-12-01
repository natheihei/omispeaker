import AVFoundation

/// Plays whatever the jitter buffer provides through AVAudioEngine.
/// Audio session setup (iOS) is the app's job, not this class's.
public final class PlaybackEngine {
    public let engine = AVAudioEngine()
    public let format: AVAudioFormat
    public let sourceNode: AVAudioSourceNode

    public init(buffer: JitterBuffer) {
        let streamFormat = buffer.configuration.format
        format = AVAudioFormat(standardFormatWithSampleRate: streamFormat.sampleRate,
                               channels: AVAudioChannelCount(streamFormat.channels))!
        sourceNode = AVAudioSourceNode(format: format) { _, _, frameCount, bufferList in
            buffer.read(frameCount: Int(frameCount), into: bufferList)
            return noErr
        }
        engine.attach(sourceNode)
        engine.connect(sourceNode, to: engine.mainMixerNode, format: format)
    }

    public var isRunning: Bool { engine.isRunning }

    public func start() throws {
        engine.prepare()
        try engine.start()
    }

    public func stop() {
        engine.stop()
    }
}
