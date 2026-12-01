import AVFoundation

/// The app is a plain audio player: `.playback` (keeps playing with the
/// ringer switch on silent and in the background), not mixable, so calls and
/// other audio apps interrupt it cleanly.
enum AudioSession {
    static func activate() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .default, options: [])
        // Preferences only; iOS may choose otherwise. 48 kHz avoids resampling,
        // a 5 ms I/O buffer keeps output latency low.
        try? session.setPreferredSampleRate(48_000)
        try? session.setPreferredIOBufferDuration(0.005)
        try session.setActive(true)
    }

    static func deactivate() {
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// Output latency of the current route plus the I/O buffer, in seconds.
    static var outputLatency: TimeInterval {
        let session = AVAudioSession.sharedInstance()
        return session.outputLatency + session.ioBufferDuration
    }
}
