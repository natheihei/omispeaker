import OmispeakerCore
import SwiftUI

struct ContentView: View {
    let controller: SpeakerController

    var body: some View {
        if controller.isRunning || controller.isPluggedIn {
            StatusView(controller: controller)
        } else {
            PlugInView()
        }
    }
}

private struct PlugInView: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "powerplug")
                .font(.system(size: 64))
                .foregroundStyle(.secondary)
            Text("Plug in to start")
                .font(.title2.bold())
            Text("Omispeaker plays audio from your computer only while this iPhone is charging.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
        }
        .padding(32)
    }
}

private struct StatusView: View {
    let controller: SpeakerController

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 12) {
                        Image(systemName: state.icon)
                            .font(.title)
                            .foregroundStyle(state.color)
                            .frame(width: 36)
                        VStack(alignment: .leading) {
                            Text(state.title).font(.headline)
                            if !state.detail.isEmpty {
                                Text(state.detail).font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .padding(.vertical, 4)

                    if controller.interruption == .endedWithoutResume {
                        Button("Resume") { controller.resume() }
                    }
                    if let deadline = controller.unplugDeadline, deadline > .now {
                        Label {
                            Text("On battery — stopping in \(Text(timerInterval: Date.now...deadline, countsDown: true))")
                        } icon: {
                            Image(systemName: "battery.50percent")
                        }
                        .foregroundStyle(.orange)
                    }
                }

                Section("This iPhone") {
                    row("Address", controller.phoneAddress ?? "Not on Wi-Fi")
                    row("UDP port", String(controller.port))
                }

                Section("Stream") {
                    let s = controller.stats
                    row("Sender", controller.receiverStatus.sender ?? "–")
                    row("Last packet", lastPacket)
                    row("Buffer", "\(ms(s.bufferedFrames)) (target \(ms(s.targetFrames)))")
                    row("Network jitter", s.jitterFrames > 0 ? ms(s.jitterFrames) : "–")
                    row("Clock correction", String(format: "%+.0f ppm", s.rateAdjustment * 1e6))
                    row("Output", outputDescription)
                    row("Payload type", s.lastPayloadType.map(String.init) ?? "–")
                    row("Largest packet", s.maxPayloadBytes > 0 ? "\(s.maxPayloadBytes) bytes" : "–")
                }

                Section("Counters") {
                    let s = controller.stats
                    row("Packets", "\(s.packetsReceived)")
                    row("Late packets", "\(s.packetsLate)")
                    row("Lost audio", ms(s.framesConcealed))
                    row("Underruns", "\(s.underruns)")
                    row("Delay skips", "\(s.skips)")
                    row("Stream starts", "\(s.streamStarts)")
                    row("Malformed", "\(s.packetsMalformed)")
                }

                Section {
                    Stepper(value: minimumDelay, in: 10...200, step: 10) {
                        row("Minimum buffer", "\(Int(controller.minimumDelayMs)) ms")
                    }
                } header: {
                    Text("Settings")
                } footer: {
                    Text("The buffer grows above this when the network is uneven. Raise it if you hear dropouts; lower it for less delay.")
                }
            }
            .monospacedDigit()
            .navigationTitle("Omispeaker")
        }
    }

    private var minimumDelay: Binding<Double> {
        Binding(get: { controller.minimumDelayMs }, set: { controller.setMinimumDelay(ms: $0) })
    }

    private func ms(_ frames: Int) -> String {
        String(format: "%.0f ms", Double(frames) / 48)
    }

    private var outputDescription: String {
        guard controller.outputSampleRate > 0 else { return "–" }
        return String(format: "%.1f kHz · %.0f ms latency", controller.outputSampleRate / 1000, controller.outputLatencyMs)
    }

    private var lastPacket: String {
        guard let seconds = controller.secondsSinceLastPacket else { return "Never" }
        return seconds < 1 ? "Now" : String(format: "%.0f s ago", seconds)
    }

    private var state: (icon: String, color: Color, title: String, detail: String) {
        if let error = controller.startError {
            return ("exclamationmark.triangle.fill", .red, "Can't start audio", error)
        }
        switch controller.interruption {
        case .active:
            return ("phone.fill", .orange, "Interrupted", "A call, alarm or another app is using audio. Playback resumes when it ends.")
        case .endedWithoutResume:
            return ("pause.circle.fill", .orange, "Paused", "Another app took over the audio.")
        case .none:
            break
        }
        if let problem = controller.receiverStatus.problem {
            return ("wifi.exclamationmark", .orange, "Not receiving", problem)
        }
        if controller.stats.isPlaying {
            return ("speaker.wave.2.fill", .green, "Playing", "Audio from \(controller.receiverStatus.sender ?? "your computer")")
        }
        if controller.isRunning {
            return ("hourglass", .secondary, "Waiting for audio", "Select \u{201C}Omispeaker\u{201D} as the output on your computer.")
        }
        return ("pause.circle", .secondary, "Stopped", "")
    }

    private func row(_ label: String, _ value: String) -> some View {
        LabeledContent(label, value: value)
    }
}
