import Foundation

/// Following an article's links, and reopening where the app was last time.
extension GalleryModel {
    /// Follows a link in an article: to a collection, which it shows, or to a font, a foundry, a designer or another
    /// article, whose page it pushes. False for any other link, which opens in Safari.
    func follow(_ url: URL) -> Bool {
        switch url.scheme {
        case "collection":
            guard let collection = FontCollection(key: url.absoluteString.trimmingPrefix("collection:").description)
            else { return false }
            browse(collection)
            return true
        case "font", "apple":
            guard let item = item(for: url) else { return false }
            path.append(.item(item))
            return true
        case "foundry", "designer":
            let kind: Maker.Kind = url.scheme == "foundry" ? .foundry : .designer
            let slug = String(url.absoluteString.drop { $0 != ":" }.dropFirst())
            guard let entry = makers(kind).first(where: { Maker.slug(of: $0.maker.name) == slug }) else { return false }
            path.append(.maker(entry.maker))
            return true
        case "article":
            let slug = url.absoluteString.trimmingPrefix("article:")
            guard let article = articles.first(where: { $0.slug == slug }) else { return false }
            path.append(.article(article))
            return true
        default:
            return false
        }
    }

    /// The font a `font:TOKEN` link names, or the Apple family an `apple:NAME` link does.
    private func item(for url: URL) -> GalleryItem? {
        let name = String(url.absoluteString.drop { $0 != ":" }.dropFirst())
        if url.scheme == "apple" {
            return catalog.appleFonts.first { $0.name == name }.map(GalleryItem.apple)
        }
        return catalog.casks.first { $0.token == name }.map { .cask(catalog.shown($0)) }
    }

    /// Start Here, or an article over it, as a link from the site opens them, over whatever was showing.
    func showStart(_ start: DeepLink.Start) {
        let pages: [GalleryPage] = if case .article(let article) = start { [.article(article)] } else { [] }
        show(pages, over: .start)
    }

    /// The maker's page, if the catalog still credits them with a font.
    private func maker(_ maker: Maker) -> GalleryPage? {
        items(by: maker).isEmpty ? nil : .maker(maker)
    }

    /// Someone else's shortlist, if the catalog still has any of its fonts.
    private func sharedShortlist(_ tokens: [Cask.ID]) -> GalleryPage? {
        let known = catalog.casks(tokens).map(\.token)
        return known.isEmpty ? nil : .sharedShortlist(known)
    }

    // MARK: The last page

    /// Where the app was, as a launch argument can set it too: the root, then each page over it, joined by |,
    /// as "start|article:start-here|font:font-inter". The UI tests start on "collection:allFonts".
    private static let lastPageKey = "lastPage"

    func remember() {
        guard !isRestoring else { return }
        let pages = path.map { page in
            switch page {
            case .article(let article): "article:\(article.slug)"
            case .item(.cask(let cask)): "font:\(cask.token)"
            case .item(.apple(let family)): "apple:\(family.name)"
            case .maker(let maker): "\(maker.kind.rawValue):\(maker.name)"
            case .personal(let id): "personal:\(id)"
            case .sharedShortlist(let tokens): "sharedShortlist:\(tokens.joined(separator: ","))"
            }
        }
        UserDefaults.standard.set(([rememberedRoot] + pages).joined(separator: "|"), forKey: Self.lastPageKey)
    }

    private var rememberedRoot: String {
        switch root {
        case .start: "start"
        case .collection(let collection): "collection:\(collection.key)"
        case .makers(let kind): "makers:\(kind.rawValue)"
        case .shortlist: "shortlist"
        case .myFonts: "myFonts"
        }
    }

    /// The root a remembered page starts from, or Start Here for one gone, like a collection no longer there.
    private static func root(_ key: String) -> Root {
        if key.hasPrefix("collection:"),
           let collection = FontCollection(key: String(key.dropFirst("collection:".count))) {
            .collection(collection)
        } else if key.hasPrefix("makers:"), let kind = Maker.Kind(rawValue: String(key.dropFirst("makers:".count))) {
            .makers(kind)
        } else if key == "shortlist" {
            .shortlist
        } else if key == "myFonts" {
            .myFonts
        } else {
            .start
        }
    }

    /// The page remembered as "kind:name", if the app can still find it.
    private func page(_ kind: String, named name: String) -> GalleryPage? {
        switch kind {
        case "article": articles.first { $0.slug == name }.map(GalleryPage.article)
        case "font": catalog.casks.first { $0.token == name }.map { .item(.cask($0)) }
        case "apple": catalog.appleFonts.first { $0.name == name }.map { .item(.apple($0)) }
        case "foundry", "designer": maker(Maker(kind: Maker.Kind(rawValue: kind) ?? .foundry, name: name))
        case "personal": PersonalFonts.exists(name) ? .personal(name) : nil
        case "sharedShortlist": sharedShortlist(name.split(separator: ",").map(String.init))
        default: nil
        }
    }

    /// Back where the app was last time, as far as it can still find: Start Here the first time, or when the
    /// collection remembered is gone. A page it can't find, a font a fonts release dropped, ends the path there.
    func restore() {
        isRestoring = true
        defer { isRestoring = false }
        let parts = (UserDefaults.standard.string(forKey: Self.lastPageKey) ?? "start").split(separator: "|")
            .map(String.init)
        root = Self.root(parts.first ?? "start")
        var pages: [GalleryPage] = []
        for part in parts.dropFirst() {
            let (kind, name) = (part.prefix { $0 != ":" }, part.drop { $0 != ":" }.dropFirst())
            guard let page = page(String(kind), named: String(name)) else { break }
            pages.append(page)
        }
        path = pages
    }
}
