import Darwin

enum NetworkInfo {
    /// An IPv4 address the computer can send to. The receiver listens on all
    /// interfaces, so any of these works in the PipeWire config.
    struct Address: Hashable, Identifiable {
        enum Kind: Int, Comparable {
            case wifi, hotspot, wired, vpn

            static func < (a: Kind, b: Kind) -> Bool { a.rawValue < b.rawValue }

            var label: String {
                switch self {
                case .wifi: "Wi-Fi"
                case .hotspot: "Personal Hotspot"
                case .wired: "Ethernet"
                case .vpn: "VPN"
                }
            }
        }

        let kind: Kind
        let interface: String
        let ip: String

        var id: String { "\(interface) \(ip)" }
    }

    /// The phone's reachable IPv4 addresses, Wi-Fi first. Leaves out loopback
    /// and cellular (not reachable from the local network) and IPv6 (several
    /// per interface, some rotating, so poor for a fixed config).
    static func addresses() -> [Address] {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let first = head else { return [] }
        defer { freeifaddrs(head) }

        var result: [Address] = []
        for entry in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let ifa = entry.pointee
            let flags = Int32(ifa.ifa_flags)
            guard let addr = ifa.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET),
                  flags & IFF_UP != 0, flags & IFF_LOOPBACK == 0 else { continue }
            let name = String(cString: ifa.ifa_name)
            guard let kind = kind(of: name) else { continue }

            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            if getnameinfo(addr, socklen_t(addr.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                let bytes = host.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
                result.append(Address(kind: kind, interface: name, ip: String(decoding: bytes, as: UTF8.self)))
            }
        }
        return result.sorted { ($0.kind, $0.interface) < ($1.kind, $1.interface) }
    }

    private static func kind(of interface: String) -> Address.Kind? {
        if interface == "en0" { return .wifi }
        if interface.hasPrefix("bridge") { return .hotspot }
        if interface.hasPrefix("en") { return .wired }
        if interface.hasPrefix("utun") || interface.hasPrefix("ipsec") { return .vpn }
        return nil  // pdp_ip (cellular), awdl, llw, anpi, …
    }
}
