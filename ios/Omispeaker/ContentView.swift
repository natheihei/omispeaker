import SwiftUI
import UIKit

/// Main screen: the face is the on/off switch, with the status under it and
/// the phone's address at the bottom. Details live in Settings.
struct ContentView: View {
    let controller: SpeakerController

    @Environment(\.colorScheme) private var colorScheme
    @State private var selectedAddress: String?
    @State private var copiedAddress: String?

    private var paper: Color { colorScheme == .dark ? .omiInk : .omiYellow }
    private var ink: Color { colorScheme == .dark ? .omiYellow : .omiInk }

    var body: some View {
        let status = SpeakerStatus.of(controller)

        NavigationStack {
            VStack(spacing: 0) {
                Spacer(minLength: 16)

                Toggle(isOn: enabled) {
                    FaceView(mood: status.mood, face: ink, eyes: paper)
                        .frame(maxWidth: 240)
                }
                .toggleStyle(FaceToggleStyle())
                .sensoryFeedback(.impact(weight: .medium), trigger: controller.isEnabled)

                VStack(spacing: 8) {
                    HStack(spacing: 8) {
                        if let icon = status.icon {
                            Image(systemName: icon)
                        }
                        status.title
                    }
                    .font(.title2.weight(.semibold))
                    .monospacedDigit()

                    Text(status.detail)
                        .font(.subheadline)
                        .foregroundStyle(ink.opacity(0.7))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)

                    if status.showsResume {
                        Button("Resume") { controller.resume() }
                            .buttonStyle(.borderedProminent)
                            .foregroundStyle(paper)
                            .padding(.top, 4)
                    }
                }
                .padding(.top, 24)
                .padding(.horizontal, 32)

                Spacer(minLength: 24)

                address
                    .padding(.bottom, 24)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .foregroundStyle(ink)
            .background(paper.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        SettingsView(controller: controller)
                    } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel("Settings")
                }
            }
            .toolbarBackground(.hidden, for: .navigationBar)
        }
        .tint(ink)
    }

    private var enabled: Binding<Bool> {
        Binding(get: { controller.isEnabled }, set: { controller.setEnabled($0) })
    }

    /// One page per address; swipe sideways when the phone has more than one
    /// (Wi-Fi, Personal Hotspot, Ethernet, VPN).
    @ViewBuilder
    private var address: some View {
        let addresses = controller.phoneAddresses
        if addresses.isEmpty {
            addressCard(ip: "No network address", caption: "Connect to Wi-Fi")
        } else {
            VStack(spacing: 10) {
                TabView(selection: $selectedAddress) {
                    ForEach(addresses) { address in
                        Button {
                            UIPasteboard.general.string = address.ip
                            copiedAddress = address.id
                            Task {
                                try? await Task.sleep(for: .seconds(1.5))
                                if copiedAddress == address.id { copiedAddress = nil }
                            }
                        } label: {
                            addressCard(ip: address.ip,
                                        caption: copiedAddress == address.id ? "Copied" : "\(address.kind.label) · Tap to copy")
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(address.kind.label) address")
                        .accessibilityValue(address.ip)
                        .accessibilityHint("Copies the address")
                        .tag(Optional(address.id))
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .frame(height: 72)

                if addresses.count > 1 {
                    HStack(spacing: 7) {
                        ForEach(addresses) { address in
                            Circle()
                                .fill(ink.opacity(address.id == (selectedAddress ?? addresses[0].id) ? 0.9 : 0.25))
                                .frame(width: 7, height: 7)
                        }
                    }
                    .accessibilityHidden(true)
                }
            }
            .onAppear { keepSelection(in: addresses) }
            .onChange(of: addresses) { keepSelection(in: addresses) }
        }
    }

    /// Stays on the same address when the list changes; falls back to the first.
    private func keepSelection(in addresses: [NetworkInfo.Address]) {
        if selectedAddress == nil || !addresses.contains(where: { $0.id == selectedAddress }) {
            selectedAddress = addresses.first?.id
        }
    }

    private func addressCard(ip: String, caption: String) -> some View {
        VStack(spacing: 4) {
            Text(ip)
                .font(.system(.title3, design: .monospaced).weight(.medium))
            Text(caption)
                .font(.caption)
                .foregroundStyle(ink.opacity(0.7))
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .background(ink.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
    }
}

/// Makes the face itself the switch.
private struct FaceToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            configuration.label
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel("Speaker")
        .accessibilityValue(configuration.isOn ? "On" : "Off")
        .accessibilityAddTraits(.isToggle)
    }
}

private struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(.spring(duration: 0.2), value: configuration.isPressed)
    }
}
