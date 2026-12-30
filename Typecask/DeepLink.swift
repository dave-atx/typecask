import Foundation

/// The links that open a font's page or an article in the app: typecask.app's page for it, which the site's Smart
/// App Banner hands the app as its `app-argument`, and `typecask://font/TOKEN` or `typecask://start/SLUG`, which
/// the site's Open in Typecask links use. A font's token may leave off its `font-`, and the site's own path for
/// the font works there too. `typecask://start` and typecask.app/start/ open Start Here.
nonisolated enum DeepLink {
    static let scheme = "typecask"
    static let hosts: Set<String> = ["typecask.app", "www.typecask.app"]

    /// Where a link to the articles goes: Start Here, or one article.
    enum Start: Equatable {
        case startHere
        case article(Article)
    }

    /// Start Here or the article the link names, or nil for a link to anything else. An article the app doesn't
    /// have, one newer than this version, opens Start Here, the nearest page it has.
    static func start(for url: URL, in articles: [Article]) -> Start? {
        let path = url.pathComponents.filter { $0 != "/" }
        let slug: String?
        if url.scheme == scheme, url.host() == "start" {
            slug = path.first
        } else if let host = url.host(), hosts.contains(host), path.first == "start" {
            slug = path.dropFirst().first
        } else {
            return nil
        }
        return articles.first { $0.slug == slug }.map(Start.article) ?? .startHere
    }

    /// The cask the link names, or nil for a link to anything else, which just opens the app.
    static func cask(for url: URL, in catalog: Catalog) -> Cask? {
        let path = url.pathComponents.filter { $0 != "/" }
        let name: String
        if url.scheme == scheme, url.host() == "font", let first = path.first {
            name = first
        } else if let host = url.host(), hosts.contains(host), path.count >= 2, path[0] == "fonts" {
            name = path[1]
        } else {
            return nil
        }
        return catalog.casks.first { $0.token == name || $0.token == "font-" + name || slug(of: $0.token) == name }
    }

    /// A cask's path under typecask.app/fonts/, as site/layouts/_partials/cask-slug.html makes it: the token
    /// without `font-`, and a + spelled out, since Cloudflare redirects a + in a path.
    static func slug(of token: String) -> String {
        String(token.trimmingPrefix("font-")).replacing("+", with: "-plus")
    }
}

/// The rest of typecask.app's pages the app has, which Share sends and the site's apple-app-site-association opens
/// in the app, besides a font's and the articles (`DeepLink`): All Fonts, a design style's, a finer style's, or Nerd
/// Fonts' page, the foundries and designers, and a shortlist.
enum SitePage: Equatable {
    case collection(FontCollection)
    case makers(Maker.Kind)
    case maker(Maker)
    /// The fonts of the shortlist a link carries, by token: none for the bare page, or if this copy of the app has
    /// none of them.
    case shortlist([Cask.ID])
    /// A font's page for a font this copy of the app doesn't have, as the site lists a newer catalog's: a search
    /// for its name.
    case search(String)
}

extension GalleryModel {
    /// The page a typecask.app link names, if the app has one, as `SiteLink` makes the links: nil for a font's or an
    /// article's, which `DeepLink` finds, and for a page like the licenses, which only the site has.
    func sitePage(for url: URL) -> SitePage? {
        guard let host = url.host(), DeepLink.hosts.contains(host) else { return nil }
        let path = url.pathComponents.filter { $0 != "/" }
        let slug = path.dropFirst().first
        switch path.first {
        case "fonts":
            return slug.map { .search($0.replacing("-", with: " ")) } ?? .collection(.allFonts)
        case "styles":
            guard let slug else { return .collection(.allFonts) }
            if slug == "nerd-fonts" { return .collection(.nerdFonts) }
            if let style = DesignStyle.allCases.first(where: { $0.siteSlug == slug }) {
                return .collection(.style(style))
            }
            return FinerStyle.allCases.first { $0.siteSlug == slug }.map { .collection(.finerStyle($0)) }
        case "shortlist":
            return .shortlist(Shortlist.tokens(inFragment: url.fragment(percentEncoded: false), of: catalog))
        case let first?:
            guard let kind = Maker.Kind.allCases.first(where: { $0.sitePath == first }) else { return nil }
            // A maker this catalog doesn't credit, as a newer one might, gets the index.
            let maker = slug.flatMap { slug in makers(kind).first { Maker.slug(of: $0.maker.name) == slug } }
            return maker.map { .maker($0.maker) } ?? .makers(kind)
        case nil:
            return nil
        }
    }

    /// Shows the page over whatever was showing, as a font's link does.
    func open(_ page: SitePage) {
        switch page {
        case .collection(let collection): browse(collection)
        case .makers(let kind): show([], over: .makers(kind))
        case .maker(let maker): show([.maker(maker)], over: .makers(maker.kind))
        case .shortlist(let tokens):
            // Someone else's list goes over your own, which it leaves alone until it's saved, as on the site.
            let isOwn = tokens.isEmpty || tokens == catalog.casks(shortlist.tokens).map(\.token)
            show(isOwn ? [] : [.sharedShortlist(tokens)], over: .shortlist)
        case .search(let term): search(term)
        }
    }
}
