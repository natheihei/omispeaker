import UIKit

/// Reports whether the phone is on a charger. The app only plays while it is.
@MainActor
final class PowerMonitor {
    var onChange: ((Bool) -> Void)?
    private var observer: NSObjectProtocol?

    func start() {
        UIDevice.current.isBatteryMonitoringEnabled = true
        observer = NotificationCenter.default.addObserver(
            forName: UIDevice.batteryStateDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        refresh()
    }

    var isPluggedIn: Bool {
        switch UIDevice.current.batteryState {
        case .charging, .full:
            return true
        case .unknown:
            // The simulator always reports .unknown; treat it as plugged in there.
            #if targetEnvironment(simulator)
            return true
            #else
            return false
            #endif
        case .unplugged:
            return false
        @unknown default:
            return false
        }
    }

    /// Reports the current state now; use after being woken in the background,
    /// when a charger change may have been missed while suspended.
    func refresh() {
        onChange?(isPluggedIn)
    }
}
