import Foundation

/// A finer style under one of the design styles, like Geometric under Sans Serif: from the tags Google Fonts gives
/// its families, corrected by hand in scripts/finer-styles.json. In the order the gallery lists them. A font can be
/// in several, and needn't have the design style they're under: Pixel has fixed-width fonts.
enum FinerStyle: String, CaseIterable, Hashable, Sendable {
    case geometric
    case grotesque
    case humanist
    case rounded
    case oldStyle
    case transitional
    case modern
    case slab
    case blackletter
    case inline
    case pixel
    case stencil
    case techno
    case weathered
    case woodtype
    case brush
    case casual
    case formal
    case school

    /// The design style the gallery lists it under.
    var parent: DesignStyle {
        switch self {
        case .geometric, .grotesque, .humanist, .rounded: .sansSerif
        case .oldStyle, .transitional, .modern, .slab: .serif
        case .blackletter, .inline, .pixel, .stencil, .techno, .weathered, .woodtype: .display
        case .brush, .casual, .formal, .school: .handwriting
        }
    }

    var name: LocalizedStringResource {
        switch self {
        case .geometric: "Geometric"
        case .grotesque: "Grotesque"
        case .humanist: "Humanist"
        case .rounded: "Rounded"
        case .oldStyle: "Old Style"
        case .transitional: "Transitional"
        case .modern: "Modern"
        case .slab: "Slab"
        case .blackletter: "Blackletter"
        case .inline: "Inline & Shaded"
        case .pixel: "Pixel"
        case .stencil: "Stencil"
        case .techno: "Techno"
        case .weathered: "Weathered"
        case .woodtype: "Wood Type"
        case .brush: "Brush"
        case .casual: "Casual"
        case .formal: "Formal"
        case .school: "School"
        }
    }

    /// What the gallery says at the top of the style's fonts.
    var summary: LocalizedStringResource {
        switch self {
        case .geometric:
            "Sans serifs built from circles and straight lines, with a round o and little change in stroke."
        case .grotesque:
            "Plain, even sans serifs in the line of the first ones, from 19th-century posters to Helvetica."
        case .humanist:
            "Sans serifs with the proportions of handwriting and old book faces, open and easy to read."
        case .rounded:
            "Sans serifs whose strokes end in curves, for a softer, friendlier look."
        case .oldStyle:
            "Serifs after the first roman types of the 1400s to 1600s, with slanted, pen-like contrast."
        case .transitional:
            "Serifs in the line of Baskerville: more upright and sharper than old style, and at home in long text."
        case .modern:
            "Serifs after Bodoni and Didot, with thick stems, hairline serifs, and strong contrast."
        case .slab:
            "Serifs as sturdy as the strokes they finish, from typewriters to posters."
        case .blackletter:
            "The dense, broken strokes of medieval scribes and the first printed books."
        case .inline:
            "Letters with a line cut through them, an outline around them, or a shadow behind."
        case .pixel:
            "Letters drawn on a grid of dots, like those of early screens and games."
        case .stencil:
            "Letters with gaps in their strokes, as if cut from a sheet to paint through."
        case .techno:
            "Squared, engineered letters that call up machines, screens, and science fiction."
        case .weathered:
            "Letters that look scratched, sketched, worn, or dripping."
        case .woodtype:
            "Wide, heavy, and ornate letters like those cut in wood for 19th-century posters."
        case .brush:
            "Letters painted with a brush or a broad marker, from sign writing to quick strokes."
        case .casual:
            "Everyday handwriting, from neat notes to quick scrawls."
        case .formal:
            "Flowing scripts after the pen, for invitations and certificates."
        case .school:
            "The handwriting children are taught, country by country, some with guides to trace."
        }
    }
}
