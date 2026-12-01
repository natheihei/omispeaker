import Foundation
import Network

/// Listens for RTP datagrams on a UDP port and hands each one to `onDatagram`
/// on a dedicated high-priority queue.
///
/// Network.framework presents each remote address as its own "connection". There
/// is a single sender by design, so a new sender replaces the previous one.
public final class RTPReceiver: @unchecked Sendable {
    public struct Status: Sendable, Equatable {
        public var isListening = false
        /// Set when the listener failed or is waiting (no network, permission denied, port in use).
        public var problem: String?
        /// "ip:port" of the current sender, once one has sent something.
        public var sender: String?

        public init() {}
    }

    public let port: UInt16
    private let onDatagram: @Sendable (UnsafeRawBufferPointer) -> Void
    private let onStatus: @Sendable (Status) -> Void
    private let queue = DispatchQueue(label: "omispeaker.rtp-receiver", qos: .userInteractive)

    // Confined to `queue`.
    private var listener: NWListener?
    private var connection: NWConnection?
    private var status = Status()

    public init(port: UInt16 = StreamDefaults.port,
                onStatus: @escaping @Sendable (Status) -> Void = { _ in },
                onDatagram: @escaping @Sendable (UnsafeRawBufferPointer) -> Void) {
        self.port = port
        self.onStatus = onStatus
        self.onDatagram = onDatagram
    }

    public func start() throws {
        guard let nwPort = NWEndpoint.Port(rawValue: port) else { throw NWError.posix(.EINVAL) }
        let parameters = NWParameters.udp
        parameters.allowLocalEndpointReuse = true
        let listener = try NWListener(using: parameters, on: nwPort)

        listener.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            switch state {
            case .ready:
                update { $0.isListening = true; $0.problem = nil }
            case .waiting(let error):
                update { $0.isListening = false; $0.problem = "Waiting: \(error.localizedDescription)" }
            case .failed(let error):
                update { $0.isListening = false; $0.problem = "Failed: \(error.localizedDescription)" }
            case .cancelled:
                update { $0.isListening = false }
            default:
                break
            }
        }
        listener.newConnectionHandler = { [weak self] connection in
            self?.accept(connection)
        }
        queue.async {
            self.listener?.cancel()
            self.listener = listener
            listener.start(queue: self.queue)
        }
    }

    public func stop() {
        queue.async {
            self.connection?.cancel()
            self.connection = nil
            self.listener?.cancel()
            self.listener = nil
            self.update { $0 = Status() }
        }
    }

    // MARK: - Queue-confined

    private func accept(_ new: NWConnection) {
        connection?.cancel()
        connection = new
        update { $0.sender = "\(new.endpoint)" }
        new.start(queue: queue)
        receive(on: new)
    }

    private func receive(on connection: NWConnection) {
        connection.receiveMessage { [weak self] data, _, _, error in
            guard let self else { return }
            if let data, !data.isEmpty {
                data.withUnsafeBytes { self.onDatagram($0) }
            }
            if error == nil, self.connection === connection {
                self.receive(on: connection)
            }
        }
    }

    private func update(_ change: (inout Status) -> Void) {
        var next = status
        change(&next)
        guard next != status else { return }
        status = next
        onStatus(next)
    }
}
