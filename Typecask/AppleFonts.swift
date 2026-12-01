import CoreText
import SwiftUI
import UIKit

/// One of Apple's font families: built into iOS, or offered under Settings › General › Fonts ›
/// More Fonts. Listed in AppleFonts.json, which TypecaskUITests/ApplePreviewRenderer.swift generates in
/// the simulator.
///
/// An app can download a More Fonts family for its own use, but only Settings installs one for every
/// app, and nothing tells an app what Settings has installed. So downloadable families are previewed
/// from subsets shipped with the app, rather than downloaded as the gallery scrolls past them.
struct AppleFontFamily: Decodable, Identifiable, Hashable {
    let name: String
    let faces: Int
    /// PostScript name of the face previews are set in: the Regular, where the family has one.
    let previewFace: String
    let style: DesignStyle
    /// ISO 15924 codes of every script the preview face covers, which the script filter matches.
    let scripts: [String]
    /// Always installed, as opposed to downloadable from Settings.
    let builtIn: Bool
    /// A line in the family's own script, then the sample text where it has Latin letters too; nil for
    /// a Latin font.
    let sample: String?
    /// The family's preview face subset to its sample, from the Mac's copy, for a downloadable family.
    let previewFile: String?
    /// Base name of a rendered preview, for a downloadable family that has no subset: one the Mac
    /// lacks, or whose sample needs shaping that subsetting drops.
    let preview: String?

    var id: String { name }

    /// A built-in family set in its own face. Downloadable families draw from their preview images instead.
    func font(size: CGFloat) -> Font {
        Font(CTFontCreateWithName(previewFace as CFString, size, nil))
    }

    /// The rendered preview for a grid card or a sample row, or nil for a built-in family.
    func previewImage(_ kind: PreviewKind) -> UIImage? {
        preview.flatMap { UIImage(named: "\($0)-\(kind.rawValue)") }
    }

    enum PreviewKind: String {
        case card
        case row
    }

    /// The family's faces this device has, which Core Text draws without downloading anything: all of a built-in
    /// family's, and a downloadable family's once it's installed from Settings › General › Fonts › More Fonts.
    /// Listing the faces and reading whether each is downloaded downloads nothing; drawing one that isn't would.
    func facesOnDevice() -> [CTFontDescriptor] {
        let query = CTFontDescriptorCreateWithAttributes([kCTFontFamilyNameAttribute: name] as CFDictionary)
        let mandatory = Set([kCTFontFamilyNameAttribute as String]) as CFSet
        let faces = CTFontDescriptorCreateMatchingFontDescriptors(query, mandatory) as? [CTFontDescriptor] ?? []
        // PROBE
        for face in faces {
            NSLog("PROBE %@ %@ downloaded=%@ downloadable=%@ url=%@", name,
                  String(describing: CTFontDescriptorCopyAttribute(face, kCTFontNameAttribute)),
                  String(describing: CTFontDescriptorCopyAttribute(face, kCTFontDownloadedAttribute)),
                  String(describing: CTFontDescriptorCopyAttribute(face, kCTFontDownloadableAttribute)),
                  String(describing: CTFontDescriptorCopyAttribute(face, kCTFontURLAttribute)))
        }
        let dq = CTFontDescriptorCreateWithAttributes([kCTFontFamilyNameAttribute: name, kCTFontDownloadableAttribute: true] as CFDictionary)
        let dfaces = CTFontDescriptorCreateMatchingFontDescriptors(dq, Set([kCTFontFamilyNameAttribute as String]) as CFSet) as? [CTFontDescriptor] ?? []
        for face in dfaces {
            NSLog("PROBE downloadable-query %@ %@ downloaded=%@ url=%@", name,
                  String(describing: CTFontDescriptorCopyAttribute(face, kCTFontNameAttribute)),
                  String(describing: CTFontDescriptorCopyAttribute(face, kCTFontDownloadedAttribute)),
                  String(describing: CTFontDescriptorCopyAttribute(face, kCTFontURLAttribute)))
        }
        NSLog("PROBE downloadable-query %@ count=%d", name, dfaces.count)
        let registered = CTFontManagerCopyRegisteredFontDescriptors(.persistent, true) as? [CTFontDescriptor] ?? []
        NSLog("PROBE registered persistent count=%d chancery=%d", registered.count, registered.filter { (CTFontDescriptorCopyAttribute($0, kCTFontFamilyNameAttribute) as? String) == name }.count)
        let want = [CTFontDescriptorCreateWithAttributes([kCTFontFamilyNameAttribute: name] as CFDictionary)] as CFArray
        CTFontManagerRequestFonts(want) { unresolved in
            let after = CTFontCreateWithName(previewFace as CFString, 12, nil)
            NSLog("PROBE request unresolved=%d after=%@", CFArrayGetCount(unresolved), CTFontCopyPostScriptName(after) as String)
        }
        for probe in ["Apple-Chancery", "AndaleMono"] {
            let ds = [CTFontDescriptorCreateWithAttributes([kCTFontNameAttribute: probe] as CFDictionary)] as CFArray
            let started = CTFontDescriptorMatchFontDescriptorsWithProgressHandler(ds, nil) { @Sendable state, _ in
                NSLog("PROBE match %@ state=%d", probe, state.rawValue)
                return state != .willBeginDownloading
            }
            NSLog("PROBE match %@ started=%d", probe, started ? 1 : 0)
        }
        let byName = CTFontCreateWithName(previewFace as CFString, 12, nil)
        NSLog("PROBE %@ count=%d byName=%@ url=%@", name, faces.count, CTFontCopyPostScriptName(byName) as String,
              String(describing: CTFontCopyAttribute(byName, kCTFontURLAttribute)))
        guard !builtIn else { return faces }
        return faces.filter { (CTFontDescriptorCopyAttribute($0, kCTFontDownloadedAttribute) as? Bool) == true }
    }
}

/// An entry in the gallery: a cask, or one of Apple's families, which sort and filter alongside the casks.
enum GalleryItem: Identifiable, Hashable {
    case cask(Cask)
    case apple(AppleFontFamily)

    var id: String {
        switch self {
        case .cask(let cask): "cask/\(cask.token)"
        case .apple(let family): "apple/\(family.name)"
        }
    }

    var name: String {
        switch self {
        case .cask(let cask): cask.name
        case .apple(let family): family.name
        }
    }

    var style: DesignStyle {
        switch self {
        case .cask(let cask): cask.style
        case .apple(let family): family.style
        }
    }

    var scripts: [String] {
        switch self {
        case .cask(let cask): cask.scripts
        case .apple(let family): family.scripts
        }
    }

    /// What the UI tests find the item's card by: a cask's token, as Homebrew users know it, then its Nerd Font
    /// version's after a space when the card stands for both.
    var accessibilityIdentifier: String {
        switch self {
        case .cask(let cask): [cask.token, cask.nerdFont].compactMap(\.self).joined(separator: " ")
        case .apple(let family): family.name
        }
    }
}
