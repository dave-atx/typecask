import Foundation
import Observation
import UIKit

/// What the shortlist's fonts are compared in: the words typed and the size picked. Kept on the device, and in iCloud
/// beside the list for someone's other devices. The words and the size sync apart, the later change to each winning,
/// so a size picked on one device doesn't bring back the words it had.
@Observable
final class CompareSample {
    private static let textKey = "compareText"
    private static let sizeKey = "compareSize"
    /// The longest text iCloud is given, in bytes. An app has 1 MB there in all, and the list needs its share.
    private static let syncedLength = 20000

    /// The words typed; empty for each font's own sample.
    var text: String {
        get { typed.value }
        set { change(\.typed, to: newValue, key: Self.textKey) }
    }

    /// The size picked, or 0 for the sample view's.
    var size: Double {
        get { picked.value }
        set { change(\.picked, to: newValue.rounded(), key: Self.sizeKey) }
    }

    private var typed: Stamped<String>
    private var picked: Stamped<Double>
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let cloud: NSUbiquitousKeyValueStore?
    @ObservationIgnored private var pendingSend: Task<Void, Never>?

    /// `cloud` is nil to keep both on the device.
    init(defaults: UserDefaults, cloud: NSUbiquitousKeyValueStore?) {
        self.defaults = defaults
        self.cloud = cloud
        typed = Stamped(defaults.data(forKey: Self.textKey)) ?? Stamped(value: "")
        picked = Stamped(defaults.data(forKey: Self.sizeKey)) ?? Stamped(value: 0)
        guard cloud != nil else { return }
        // Someone who types and then picks up their other device leaves before the pause below is over. This lives
        // as long as the app does, so nothing stops it.
        NotificationCenter.default.addObserver(
            forName: UIApplication.willResignActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.send() }
        }
    }

    /// Takes in what another device changed later, and gives iCloud back anything changed later here.
    func mergeFromCloud() {
        guard let cloud else { return }
        if let theirs = Stamped<String>(cloud.data(forKey: Self.textKey)), theirs.time > typed.time {
            typed = theirs
            defaults.set(theirs.data, forKey: Self.textKey)
        }
        if let theirs = Stamped<Double>(cloud.data(forKey: Self.sizeKey)), theirs.time > picked.time {
            picked = theirs
            defaults.set(theirs.data, forKey: Self.sizeKey)
        }
        send()
    }

    private func change<Value: Equatable>(
        _ path: ReferenceWritableKeyPath<CompareSample, Stamped<Value>>, to value: Value, key: String
    ) {
        guard self[keyPath: path].value != value else { return }
        self[keyPath: path].change(to: value)
        defaults.set(self[keyPath: path].data, forKey: key)
        guard cloud != nil else { return }
        // Once the typing or the slider pauses: iCloud holds back an app that writes with every letter.
        pendingSend?.cancel()
        pendingSend = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled { self?.send() }
        }
    }

    /// Gives iCloud only what's later than it has, so two devices don't answer each other forever.
    private func send() {
        pendingSend?.cancel()
        guard let cloud else { return }
        if typed.time > Stamped<String>(cloud.data(forKey: Self.textKey))?.time ?? 0,
           typed.value.utf8.count <= Self.syncedLength {
            cloud.set(typed.data, forKey: Self.textKey)
        }
        if picked.time > Stamped<Double>(cloud.data(forKey: Self.sizeKey))?.time ?? 0 {
            cloud.set(picked.data, forKey: Self.sizeKey)
        }
    }
}

/// A value and when it was last changed, in seconds since 1970; 0 for one nobody has.
nonisolated private struct Stamped<Value: Codable & Sendable>: Codable, Sendable {
    private(set) var value: Value
    private(set) var time: TimeInterval = 0

    init(value: Value) {
        self.value = value
    }

    init?(_ data: Data?) {
        guard let data, let kept = try? JSONDecoder().decode(Self.self, from: data) else { return nil }
        self = kept
    }

    var data: Data? { try? JSONEncoder().encode(self) }

    /// A change comes after the one it follows, even if that came from a device whose clock is ahead.
    mutating func change(to value: Value) {
        self.value = value
        time = max(Date.now.timeIntervalSince1970, time + 0.001)
    }
}
