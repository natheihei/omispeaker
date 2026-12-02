import AVFoundation

/// Two ways to set up the session:
///
/// - Normal: `.playback`. Output follows the system (AirPods, Bluetooth,
///   AirPlay, headphones, whatever is picked in Control Center).
/// - Speaker locked: `.playAndRecord` without Bluetooth or AirPlay, with the
///   output overridden to the built-in speaker. That's the only category that
///   lets an app choose the speaker. Nothing is recorded: the engine never
///   touches its input.
///
/// Both keep playing with the ringer switch on silent and in the background,
/// and aren't mixable, so calls and other audio apps interrupt cleanly.
enum AudioSession {
    static func activate(speakerLocked: Bool) throws {
        let session = AVAudioSession.sharedInstance()
        if speakerLocked {
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
        } else {
            try session.setCategory(.playback, mode: .default, options: [])
        }
        // Preferences only; iOS may choose otherwise. 48 kHz avoids resampling,
        // a 5 ms I/O buffer keeps output latency low.
        try? session.setPreferredSampleRate(48_000)
        try? session.setPreferredIOBufferDuration(0.005)
        try session.setActive(true)
        if speakerLocked { keepOnSpeaker() }
    }

    static func deactivate() {
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// Moves output back to the built-in speaker if it went elsewhere. iOS drops
    /// the override on route changes (e.g. headphones plugged in), so this is
    /// called again after each one.
    static func keepOnSpeaker() {
        let session = AVAudioSession.sharedInstance()
        guard session.category == .playAndRecord,
              !session.currentRoute.outputs.contains(where: { $0.portType == .builtInSpeaker }) else { return }
        try? session.overrideOutputAudioPort(.speaker)
    }

    /// Name of the current output, e.g. "Speaker" or "AirPods Pro".
    static var outputName: String? {
        AVAudioSession.sharedInstance().currentRoute.outputs.first?.portName
    }

    /// Output latency of the current route plus the I/O buffer, in seconds.
    static var outputLatency: TimeInterval {
        let session = AVAudioSession.sharedInstance()
        return session.outputLatency + session.ioBufferDuration
    }
}
