import AVFoundation
import Foundation
import OmispeakerCore

/// Mac test harness: receives the RTP stream and plays it with the same code the
/// iOS app uses, printing buffer stats once a second.
///
///     swift run omispeaker-listen [--port 46000] [--min-ms 30] [--fixed-ms N]
///                                 [--no-drift] [--seconds N] [--mute] [--record out.wav]
///
/// --min-ms sets the adaptive buffer's lower bound; --fixed-ms disables adaptation.
@main
struct Listen {
    static func main() throws {
        var port = StreamDefaults.port
        var config = JitterBufferConfiguration()
        var seconds: Double?
        var mute = false
        var recordPath: String?

        var args = CommandLine.arguments.dropFirst().makeIterator()
        while let arg = args.next() {
            switch arg {
            case "--port": port = UInt16(args.next() ?? "") ?? port
            case "--min-ms": config.minimumDelay = (Double(args.next() ?? "") ?? 30) / 1000
            case "--fixed-ms":
                config.adaptive = false
                config.initialDelay = (Double(args.next() ?? "") ?? 60) / 1000
            case "--no-drift": config.driftCorrection = false
            case "--seconds": seconds = Double(args.next() ?? "")
            case "--mute": mute = true
            case "--record": recordPath = args.next()
            default:
                FileHandle.standardError.write(Data("unknown argument \(arg)\n".utf8))
                exit(2)
            }
        }

        let buffer = JitterBuffer(configuration: config)
        let player = PlaybackEngine(buffer: buffer)
        if mute { player.engine.mainMixerNode.outputVolume = 0 }

        var file: AVAudioFile?
        if let recordPath {
            let url = URL(fileURLWithPath: recordPath)
            file = try AVAudioFile(forWriting: url, settings: player.format.settings)
            let output = file!
            // @Sendable: the tap runs on an audio thread, not the main actor.
            player.sourceNode.installTap(onBus: 0, bufferSize: 4096, format: player.format) { @Sendable pcm, _ in
                try? output.write(from: pcm)
            }
        }

        let receiver = RTPReceiver(port: port, onStatus: { print("receiver: \($0)") }) { datagram in
            buffer.receive(datagram: datagram)
        }
        try receiver.start()
        try player.start()
        print("listening on UDP \(port), \(config.adaptive ? "adaptive, min \(Int(config.minimumDelay * 1000))" : "fixed \(Int(config.initialDelay * 1000))") ms, drift correction \(config.driftCorrection ? "on" : "off"), output \(Int(player.engine.outputNode.outputFormat(forBus: 0).sampleRate)) Hz")

        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + 1, repeating: 1)
        timer.setEventHandler { print(describe(buffer.snapshot())) }
        timer.resume()

        if let seconds {
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds) {
                timer.cancel()
                player.sourceNode.removeTap(onBus: 0)
                player.stop()
                receiver.stop()
                print("final: \(describe(buffer.snapshot()))")
                _ = file // keep the file open until here
                exit(0)
            }
        }
        // Unlike dispatchMain(), this keeps main-queue work on the main thread.
        RunLoop.main.run()
    }

    static func describe(_ s: JitterBufferStats) -> String {
        let ms = { (frames: Int) in Double(frames) / 48.0 }
        let pt = s.lastPayloadType.map(String.init) ?? "-"
        return String(format: "%@ buf=%5.1f/%5.1fms jitter=%5.1fms drift=%+6.0fppm pkts=%d bytes=%d pt=%@ late=%d lost=%.1fms underruns=%d skips=%d starts=%d bad=%d",
                      s.isPlaying ? "PLAY" : "wait", ms(s.bufferedFrames), ms(s.targetFrames), ms(s.jitterFrames),
                      s.rateAdjustment * 1e6, s.packetsReceived, s.maxPayloadBytes, pt, s.packetsLate,
                      ms(s.framesConcealed), s.underruns, s.skips, s.streamStarts, s.packetsMalformed)
    }
}
