import AVFoundation
import Darwin
import Observation
import OmispeakerCore

/// Owns the receive → buffer → playback pipeline. Runs it while the user has it
/// switched on and the phone is on a charger (plus a grace period after
/// unplugging), and keeps it going through interruptions, output changes and
/// audio-service resets.
@MainActor
@Observable
final class SpeakerController {
    enum Interruption: Equatable {
        case none
        /// A call, alarm, Siri or another app has the audio; iOS stopped our engine.
        case active
        /// The interruption ended but iOS said not to resume (another app is playing).
        case endedWithoutResume
    }

    static let unplugGrace: TimeInterval = 120
    private static let minimumDelayKey = "minimumDelayMs"
    private static let enabledKey = "enabled"
    private static let speakerLockedKey = "speakerLocked"

    /// The user's on/off switch. Off means nothing runs, even on a charger.
    private(set) var isEnabled: Bool
    /// Always play through the iPhone's own speaker, even with Bluetooth,
    /// AirPlay or headphones connected. On by default: the phone is the speaker.
    private(set) var isSpeakerLocked: Bool
    private(set) var isPluggedIn = false
    private(set) var isRunning = false
    private(set) var interruption = Interruption.none
    private(set) var startError: String?
    /// When playback stops if the phone stays unplugged; nil while charging.
    private(set) var unplugDeadline: Date?
    private(set) var receiverStatus = RTPReceiver.Status()
    private(set) var stats = JitterBufferStats()
    private(set) var secondsSinceLastPacket: Double?
    private(set) var outputLatencyMs: Double = 0
    private(set) var outputSampleRate: Double = 0
    private(set) var outputName: String?
    /// Every address the computer can send to (Wi-Fi first).
    private(set) var phoneAddresses: [NetworkInfo.Address] = []
    private(set) var minimumDelayMs: Double

    let port = StreamDefaults.port

    @ObservationIgnored private let buffer: JitterBuffer
    @ObservationIgnored private var player: PlaybackEngine
    @ObservationIgnored private let power = PowerMonitor()
    @ObservationIgnored private let liveActivity = LiveActivityManager()
    @ObservationIgnored private var receiver: RTPReceiver?
    @ObservationIgnored private var unplugTask: Task<Void, Never>?
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var sessionObservers: [NSObjectProtocol] = []
    @ObservationIgnored private var engineObserver: NSObjectProtocol?

    init() {
        isEnabled = UserDefaults.standard.object(forKey: Self.enabledKey) as? Bool ?? true
        isSpeakerLocked = UserDefaults.standard.object(forKey: Self.speakerLockedKey) as? Bool ?? true
        let stored = UserDefaults.standard.double(forKey: Self.minimumDelayKey)
        let minimumDelay = stored > 0 ? stored : 30
        let buffer = JitterBuffer()
        buffer.setMinimumDelay(minimumDelay / 1000)
        minimumDelayMs = minimumDelay
        self.buffer = buffer
        player = PlaybackEngine(buffer: buffer)

        observeSession()
        observeEngine()
        power.onChange = { [weak self] plugged in self?.powerChanged(plugged) }
        power.start()
        startRefreshing()
    }

    // MARK: - User actions

    /// Switches the speaker on or off. On still waits for a charger.
    func setEnabled(_ enabled: Bool) {
        isEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: Self.enabledKey)
        if enabled {
            if isPluggedIn { start() }
        } else {
            cancelUnplugGrace()
            stop()
            startError = nil
        }
    }

    /// The Live Activity's switch. May run with the app woken in the background,
    /// so it re-reads the charger first and waits until the activity shows the
    /// result (the app may be suspended again right after).
    func setEnabledFromActivity(_ enabled: Bool) async {
        power.refresh()
        setEnabled(enabled)
        refresh()
        await liveActivity.finishUpdates()
    }

    /// Switches between the speaker-locked and normal audio session. While
    /// playing this restarts the pipeline, a brief gap.
    func setSpeakerLocked(_ locked: Bool) {
        guard locked != isSpeakerLocked else { return }
        isSpeakerLocked = locked
        UserDefaults.standard.set(locked, forKey: Self.speakerLockedKey)
        if isRunning {
            stop()
            start()
        }
    }

    func setMinimumDelay(ms: Double) {
        minimumDelayMs = ms
        UserDefaults.standard.set(ms, forKey: Self.minimumDelayKey)
        buffer.setMinimumDelay(ms / 1000)
    }

    /// Take the audio back after another app took it over.
    func resume() {
        resumeAudio()
    }

    // MARK: - Power

    private func powerChanged(_ plugged: Bool) {
        isPluggedIn = plugged
        if plugged {
            cancelUnplugGrace()
            if isEnabled { start() }
        } else if isRunning, unplugTask == nil {
            unplugDeadline = Date().addingTimeInterval(Self.unplugGrace)
            unplugTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(Self.unplugGrace))
                guard !Task.isCancelled else { return }
                self?.unplugGraceEnded()
            }
        }
    }

    private func cancelUnplugGrace() {
        unplugTask?.cancel()
        unplugTask = nil
        unplugDeadline = nil
    }

    private func unplugGraceEnded() {
        unplugTask = nil
        unplugDeadline = nil
        if !isPluggedIn { stop() }
    }

    // MARK: - Pipeline

    private func start() {
        guard !isRunning else { return }
        do {
            try AudioSession.activate(speakerLocked: isSpeakerLocked)
            buffer.reset()
            try player.start()

            let buffer = buffer
            let receiver = RTPReceiver(port: port, onStatus: { [weak self] status in
                Task { @MainActor in self?.receiverStatus = status }
            }, onDatagram: { datagram in
                buffer.receive(datagram: datagram)
            })
            try receiver.start()
            self.receiver = receiver

            isRunning = true
            interruption = .none
            startError = nil
        } catch {
            startError = error.localizedDescription
            stop()
        }
    }

    private func stop() {
        receiver?.stop()
        receiver = nil
        player.stop()
        AudioSession.deactivate()
        buffer.reset()
        isRunning = false
        interruption = .none
    }

    /// Restarts output after an interruption. The receiver kept running, so
    /// start from fresh audio rather than what queued up meanwhile.
    private func resumeAudio() {
        guard isRunning else { return }
        do {
            try AudioSession.activate(speakerLocked: isSpeakerLocked)
            buffer.reset()
            try player.start()
            interruption = .none
            startError = nil
        } catch {
            startError = error.localizedDescription
            interruption = .endedWithoutResume
        }
    }

    // MARK: - Session and engine events

    private func observeSession() {
        let center = NotificationCenter.default
        let session = AVAudioSession.sharedInstance()

        sessionObservers.append(center.addObserver(
            forName: AVAudioSession.interruptionNotification, object: session, queue: .main
        ) { [weak self] note in
            let type = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt)
                .flatMap(AVAudioSession.InterruptionType.init(rawValue:))
            let options = AVAudioSession.InterruptionOptions(
                rawValue: note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0)
            MainActor.assumeIsolated { self?.handleInterruption(type, options) }
        })

        sessionObservers.append(center.addObserver(
            forName: AVAudioSession.mediaServicesWereResetNotification, object: session, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.rebuildAfterMediaServicesReset() }
        })

        // A new route (headphones, Bluetooth) cancels the speaker override.
        sessionObservers.append(center.addObserver(
            forName: AVAudioSession.routeChangeNotification, object: session, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.isRunning, self.isSpeakerLocked else { return }
                AudioSession.keepOnSpeaker()
            }
        })
    }

    /// AVAudioEngine stops itself when the output changes (headphones, Bluetooth,
    /// sample rate). Connections survive, so starting it again is enough.
    private func observeEngine() {
        if let engineObserver { NotificationCenter.default.removeObserver(engineObserver) }
        engineObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: player.engine, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.engineConfigurationChanged() }
        }
    }

    private func handleInterruption(_ type: AVAudioSession.InterruptionType?, _ options: AVAudioSession.InterruptionOptions) {
        guard isRunning else { return }
        switch type {
        case .began:
            interruption = .active
        case .ended:
            if options.contains(.shouldResume) {
                resumeAudio()
            } else {
                interruption = .endedWithoutResume
            }
        default:
            break
        }
    }

    private func engineConfigurationChanged() {
        guard isRunning, interruption == .none, !player.isRunning else { return }
        do {
            try player.start()
        } catch {
            startError = error.localizedDescription
        }
    }

    /// After a media-services reset every audio object is invalid: build a new
    /// engine and set the session up again.
    private func rebuildAfterMediaServicesReset() {
        player.stop()
        player = PlaybackEngine(buffer: buffer)
        observeEngine()
        guard isRunning else { return }
        resumeAudio()
    }

    // MARK: - Status polling

    /// Polls stats for the status screen. Cheap enough to keep running in the background.
    private func startRefreshing() {
        refreshTask = Task { [weak self] in
            while !Task.isCancelled {
                self?.refresh()
                try? await Task.sleep(for: .milliseconds(500))
            }
        }
    }

    private func refresh() {
        stats = buffer.snapshot()
        if stats.lastPacketUptimeNanos > 0 {
            let now = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
            secondsSinceLastPacket = Double(now &- stats.lastPacketUptimeNanos) / 1e9
        } else {
            secondsSinceLastPacket = nil
        }
        let session = AVAudioSession.sharedInstance()
        outputLatencyMs = isRunning ? AudioSession.outputLatency * 1000 : 0
        outputSampleRate = isRunning ? session.sampleRate : 0
        let name = isRunning ? AudioSession.outputName : nil
        if name != outputName { outputName = name }
        let addresses = NetworkInfo.addresses()
        if addresses != phoneAddresses { phoneAddresses = addresses }

        // The Live Activity stays while the phone is docked (on a charger, or
        // still playing in the grace period), switched on or off, so it can
        // switch the speaker back on. It only sends an update when this state
        // actually changes.
        let docked = isRunning || isPluggedIn
        liveActivity.show(docked
            ? SpeakerStatus.of(self).activityState(enabled: isEnabled)
            : nil)
    }
}
