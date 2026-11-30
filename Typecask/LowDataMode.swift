import Network
import Observation

/// Whether Low Data Mode is on for the network in use, which keeps a font page from downloading its full specimen
/// unasked.
@Observable
final class LowDataMode {
    static let shared = LowDataMode()

    /// Nil until the monitor first reports, so a page restored at launch doesn't start a download before it knows.
    private(set) var isOn: Bool?
    @ObservationIgnored private let monitor = NWPathMonitor()

    private init() {
        monitor.pathUpdateHandler = { @Sendable [weak self] path in
            let constrained = path.isConstrained
            Task { @MainActor in
                if self?.isOn != constrained {
                    self?.isOn = constrained
                }
            }
        }
        monitor.start(queue: DispatchQueue(label: "org.marquard.Typecask.lowDataMode"))
    }
}
