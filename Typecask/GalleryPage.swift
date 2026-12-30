import Foundation

/// A page pushed over the gallery: an article, a font's, a foundry's or designer's, a personal family's, by ID, or
/// someone else's shortlist, from a link, by its fonts' tokens.
enum GalleryPage: Hashable {
    case article(Article)
    case item(GalleryItem)
    case maker(Maker)
    case personal(String)
    case sharedShortlist([Cask.ID])
}
