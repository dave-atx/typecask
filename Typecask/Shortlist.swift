import Foundation
import Observation

/// The fonts someone is choosing between, in the order they added them: kept on this device only, as the site keeps
/// its own in a browser (site/assets/js/lib/shortlist.js). The two don't sync, but the site's address for a list,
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

    /// The casks' tokens. One this catalog no longer has stays, unlisted, in case an update brings it back.
    private(set) var tokens: [Cask.ID] {
        didSet {
            if tokens != oldValue {
                defaults.set(tokens, forKey: Self.key)
            }
        }
    }

    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        tokens = Self.unique(defaults.stringArray(forKey: Self.key) ?? [])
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
