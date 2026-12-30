import Foundation
import Observation

/// The fonts someone is choosing between, in the order they added them: kept on the device, and in their iCloud
/// account's key-value storage for their other devices (`ShortlistRecord`). The site keeps its own in a browser
/// (site/assets/js/lib/shortlist.js). The two don't sync, but the site's address for a list,
/// typecask.app/shortlist/#inter,lexend, carries one either way.
///
/// It holds catalog fonts only, since the site's list can't name one of Apple's or someone's own. A paired Nerd Font
/// version is kept as its plain cask, whose card and page it shares.
@Observable
final class Shortlist {
    static let title: LocalizedStringResource = "Shortlist"
    static let symbol = "heart.text.square"
    /// The most fonts the site takes from a link.
    static let linkLimit = 200
    private static let key = "shortlist"
    private static let recordKey = "shortlistRecord"

    /// The casks' tokens. One this catalog no longer has stays, unlisted, in case an update brings it back.
    private(set) var tokens: [Cask.ID] {
        didSet {
            if tokens != oldValue {
                defaults.set(tokens, forKey: Self.key)
                record.update(to: tokens)
                save()
            }
        }
    }

    /// The words and size the fonts are compared in, which sync as the list does.
    let sample: CompareSample
    @ObservationIgnored private var record: ShortlistRecord
    @ObservationIgnored private let defaults: UserDefaults
    /// Nil for a list given as a launch argument, as the UI tests do, which stays out of iCloud.
    @ObservationIgnored private let cloud: NSUbiquitousKeyValueStore?

    init(defaults: UserDefaults = .standard, cloud: NSUbiquitousKeyValueStore? = .default) {
        self.defaults = defaults
        let isArgument = defaults.volatileDomain(forName: UserDefaults.argumentDomain)[Self.key] != nil
        self.cloud = isArgument ? nil : cloud
        sample = CompareSample(defaults: defaults, cloud: isArgument ? nil : cloud)
        let listed = Self.unique(defaults.stringArray(forKey: Self.key) ?? [])
        let kept = isArgument ? nil : defaults.data(forKey: Self.recordKey).flatMap(Self.decoded)
        tokens = listed
        record = kept ?? ShortlistRecord(tokens: listed)
        // As when the app was stopped between saving the one and the other.
        record.update(to: listed)
        guard let cloud = self.cloud else { return }
        // The app's one list lives as long as it does, so nothing stops this.
        NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: cloud, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.mergeFromCloud() }
        }
        cloud.synchronize()
        mergeFromCloud()
    }

    /// Takes in what another device changed, and gives iCloud back anything it didn't have.
    private func mergeFromCloud() {
        guard let cloud else { return }
        sample.mergeFromCloud()
        if let theirs = cloud.data(forKey: Self.recordKey).flatMap(Self.decoded) {
            record = record.merged(with: theirs)
        }
        if tokens != record.tokens {
            // Which finds the record already there, and saves both.
            tokens = record.tokens
        } else {
            save()
        }
    }

    /// Keeps the record here and in iCloud, writing to iCloud only what it doesn't have: two devices that answered
    /// each other's every change would never stop.
    private func save() {
        guard let cloud else { return }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let data = try? encoder.encode(record) else { return }
        defaults.set(data, forKey: Self.recordKey)
        if cloud.data(forKey: Self.recordKey).flatMap(Self.decoded) != record, !record.changes.isEmpty {
            cloud.set(data, forKey: Self.recordKey)
        }
    }

    private static func decoded(_ data: Data) -> ShortlistRecord? {
        try? JSONDecoder().decode(ShortlistRecord.self, from: data)
    }

    func contains(_ token: Cask.ID) -> Bool {
        tokens.contains(token)
    }

    func toggle(_ token: Cask.ID) {
        if contains(token) {
            remove([token])
        } else {
            add([token])
        }
    }

    /// Adds the fonts after those already listed, leaving any it has where they are.
    func add(_ added: [Cask.ID]) {
        tokens = Self.unique(tokens + added)
    }

    func remove(_ removed: [Cask.ID]) {
        tokens.removeAll(where: removed.contains)
    }

    /// Puts the listed fonts in the order given.
    func reorder(_ listed: [Cask.ID]) {
        let known = listed.filter(contains)
        tokens = Self.unique(known + tokens)
    }

    func removeAll() {
        tokens = []
    }

    private static func unique(_ tokens: [Cask.ID]) -> [Cask.ID] {
        var seen = Set<Cask.ID>()
        return tokens.filter { seen.insert($0).inserted }
    }
}

extension Shortlist {
    /// The site's address for a list, whose fonts follow the # by their slugs, separated by commas.
    static func link(to casks: [Cask]) -> URL {
        var parts = URLComponents()
        parts.scheme = "https"
        parts.host = "typecask.app"
        parts.path = "/shortlist/"
        if !casks.isEmpty {
            parts.fragment = casks.prefix(linkLimit).map { DeepLink.slug(of: $0.token) }.joined(separator: ",")
        }
        return parts.url!
    }

    /// The fonts a link's # names, as the site reads it: in its order, without any the catalog doesn't have.
    static func tokens(inFragment fragment: String?, of catalog: Catalog) -> [Cask.ID] {
        guard let fragment, !fragment.isEmpty else { return [] }
        let bySlug = Dictionary(catalog.casks.map { (DeepLink.slug(of: $0.token), $0) }) { first, _ in first }
        let found = fragment.split(separator: ",").compactMap { bySlug[String($0)] }.map { catalog.shown($0).token }
        return Array(unique(found).prefix(linkLimit))
    }
}

extension Catalog {
    /// The casks with these tokens, in the tokens' order, without any this catalog doesn't have.
    func casks(_ tokens: [Cask.ID]) -> [Cask] {
        guard !tokens.isEmpty else { return [] }
        let wanted = Set(tokens)
        let found = Dictionary(casks.filter { wanted.contains($0.token) }.map { ($0.token, $0) }) { first, _ in first }
        return tokens.compactMap { found[$0] }
    }
}
