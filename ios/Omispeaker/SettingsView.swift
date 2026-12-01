import OmispeakerCore
import SwiftUI

/// The buffer setting plus everything useful for setting up and debugging the stream.
struct SettingsView: View {
    let controller: SpeakerController

    var body: some View {
        List {
            Section {
                Stepper(value: minimumDelay, in: 10...200, step: 10) {
                    row("Minimum buffer", "\(Int(controller.minimumDelayMs)) ms")
                }
            } footer: {
                Text("The buffer grows above this when the network is uneven. Raise it if you hear dropouts; lower it for less delay.")
            }

            Section("This iPhone") {
                if controller.phoneAddresses.isEmpty {
                    row("Address", "Not on a network")
                }
                ForEach(controller.phoneAddresses) { address in
                    row(address.kind.label, address.ip)
                        .textSelection(.enabled)
                }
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
        }
        .monospacedDigit()
        .navigationTitle("Settings")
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

    private func row(_ label: String, _ value: String) -> some View {
        LabeledContent(label, value: value)
    }
}
