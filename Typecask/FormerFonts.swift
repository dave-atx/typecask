import Foundation

extension Cask {
    /// The PostScript names of fonts an earlier release installed for this cask that this build no longer ships, found
    /// by comparing the release tags' catalogs. A font is known only by its name once it's installed, so without these
    /// a cask whose source renamed its fonts read as not installed, and nothing could remove the old ones.
    var formerFonts: [String] {
        #if DEBUG
        // Lets the UI tests have one cask's font stand for another's under its old name, as "token:name".
        if let former = ProcessInfo.processInfo.environment["TYPECASK_FORMER"]?.split(separator: ":"),
           former.count == 2, former[0] == token {
            return [String(former[1])]
        }
        #endif
        return Self.formerFonts[token] ?? []
    }

    private static let formerFonts = [
        // 1.2, before Google's copy gave way to the maker's.
        "font-cardo": ["Cardo-Regular"],
        // 1.2, then 1.0 and 1.1, before Google's variable font.
        "font-eb-garamond": ["EBGaramond12-Regular", "EBGaramond12-Italic", "EBGaramond08-Regular",
                             "EBGaramond08-Italic"],
        // 1.0.
        "font-geist-serif": ["GeistSerifVF-Regular"],
        // 1.0 and 1.1.
        "font-ioskeley-mono-term-nerd-font": ["IoskeleyMonoTermNFM", "IoskeleyMonoTermNFM-Italic",
                                              "IoskeleyMonoTermNFM-Bold", "IoskeleyMonoTermNFM-BoldItalic"]
    ]
}
