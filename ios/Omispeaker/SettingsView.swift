import OmispeakerCore
import SwiftUI

/// The buffer setting plus everything useful for setting up and debugging the
/// stream, on the same yellow (or ink, in dark mode) page as the main screen.
struct SettingsView: View {
    let controller: SpeakerController

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let theme = Theme(colorScheme)

        List {
            Section {
                Stepper(value: minimumDelay, in: 10...200, step: 10) {
                    row("Minimum buffer", "\(Int(controller.minimumDelayMs)) ms", theme)
                }
            } footer: {
                caption("The buffer grows above this when the network is uneven. Raise it if you hear dropouts; lower it for less delay.", theme)
            }
            .themed(theme)

            Section {
                Toggle(isOn: speakerLocked) {
                    Text("Always use iPhone speaker")
                        .foregroundStyle(theme.label)
                }
                .tint(theme.ink)
            } footer: {
                caption("Keeps the sound on this iPhone even when AirPods, a Bluetooth speaker or headphones connect. iOS may ask for microphone access for this; Omispeaker never records.", theme)
            }
            .themed(theme)

            Section {
                if controller.phoneAddresses.isEmpty {
                    row("Address", "Not on a network", theme)
                }
                ForEach(controller.phoneAddresses) { address in
                    row(address.kind.label, address.ip, theme)
                        .textSelection(.enabled)
                }
                row("UDP port", String(controller.port), theme)
            } header: {
                caption("This iPhone", theme)
            }
            .themed(theme)

            Section {
                let s = controller.stats
                row("Sender", controller.receiverStatus.sender ?? "–", theme)
                row("Last packet", lastPacket, theme)
                row("Buffer", "\(ms(s.bufferedFrames)) (target \(ms(s.targetFrames)))", theme)
                row("Network jitter", s.jitterFrames > 0 ? ms(s.jitterFrames) : "–", theme)
                row("Clock correction", String(format: "%+.0f ppm", s.rateAdjustment * 1e6), theme)
                row("Output", outputDescription, theme)
                row("Payload type", s.lastPayloadType.map(String.init) ?? "–", theme)
                row("Largest packet", s.maxPayloadBytes > 0 ? "\(s.maxPayloadBytes) bytes" : "–", theme)
            } header: {
                caption("Stream", theme)
            }
            .themed(theme)

            Section {
                let s = controller.stats
                row("Packets", "\(s.packetsReceived)", theme)
                row("Late packets", "\(s.packetsLate)", theme)
                row("Lost audio", ms(s.framesConcealed), theme)
                row("Underruns", "\(s.underruns)", theme)
                row("Delay skips", "\(s.skips)", theme)
                row("Stream starts", "\(s.streamStarts)", theme)
                row("Malformed", "\(s.packetsMalformed)", theme)
            } header: {
                caption("Counters", theme)
            }
            .themed(theme)
        }
        .scrollContentBackground(.hidden)
        .background(theme.paper.ignoresSafeArea())
        .toolbarBackground(theme.paper, for: .navigationBar)
        .navigationTitle("Settings")
    }

    private var speakerLocked: Binding<Bool> {
        Binding(get: { controller.isSpeakerLocked }, set: { controller.setSpeakerLocked($0) })
    }

    private var minimumDelay: Binding<Double> {
        Binding(get: { controller.minimumDelayMs }, set: { controller.setMinimumDelay(ms: $0) })
    }

    private func ms(_ frames: Int) -> String {
        String(format: "%.0f ms", Double(frames) / 48)
    }

    private var outputDescription: String {
        guard controller.outputSampleRate > 0 else { return "–" }
        let format = String(format: "%.1f kHz · %.0f ms", controller.outputSampleRate / 1000, controller.outputLatencyMs)
        return [controller.outputName, format].compactMap { $0 }.joined(separator: " · ")
    }

    private var lastPacket: String {
        guard let seconds = controller.secondsSinceLastPacket else { return "Never" }
        return seconds < 1 ? "Now" : String(format: "%.0f s ago", seconds)
    }

    /// Label in row text colour; value in the accent colour, monospaced so numbers don't jitter.
    private func row(_ label: String, _ value: String, _ theme: Theme) -> some View {
        LabeledContent {
            Text(value)
                .fontDesign(.monospaced)
                .foregroundStyle(theme.ink)
        } label: {
            Text(label)
                .foregroundStyle(theme.label)
        }
    }

    private func caption(_ text: String, _ theme: Theme) -> some View {
        Text(text).foregroundStyle(theme.caption)
    }
}

private extension View {
    /// Card background and separator colour for every row in a section.
    func themed(_ theme: Theme) -> some View {
        listRowBackground(theme.card)
            .listRowSeparatorTint(theme.separator)
    }
}
