import CoreText
import SwiftUI

/// The full fonts the shortlist draws what someone typed in, where a font's preview, which has only the few dozen
/// characters of its sample, doesn't have them all. Each is its cask's primary face alone, near Regular, and goes
/// with the page.
@Observable
final class CompareFonts {
    enum Phase {
        case loading
        case loaded(CTFontDescriptor)
        case failed
    }

    private(set) var phases: [Cask.ID: Phase] = [:]

    /// Reads the installed copy, or downloads the cask's On-Demand Resources tag, as Try It Out does. Once for each
    /// cask, unless it failed.
    func load(_ cask: Cask, installed: Bool) async {
        switch phases[cask.token] {
        case .loading, .loaded: return
        case .failed, nil: break
        }
        phases[cask.token] = .loading
        if installed, let descriptor = Self.installed(cask) {
            phases[cask.token] = .loaded(Self.regular(descriptor))
            return
        }
        guard cask.isBundled, let data = try? await PackFonts.data([cask.primaryFont], of: cask).first else {
            phases[cask.token] = .failed
            return
        }
        let descriptors = CTFontManagerCreateFontDescriptorsFromData(data as CFData) as? [CTFontDescriptor] ?? []
        // A collection holds several faces.
        let primary = descriptors.first { Self.name($0) == cask.primaryFont } ?? descriptors.first
        phases[cask.token] = primary.map { .loaded(Self.regular($0)) } ?? .failed
    }

    /// The primary face as this app installed it, among the fonts it registered: a name alone could find iOS's own.
    private static func installed(_ cask: Cask) -> CTFontDescriptor? {
        let registered = CTFontManagerCopyRegisteredFontDescriptors(.persistent, true) as? [CTFontDescriptor] ?? []
        return registered.first { name($0) == cask.primaryFont }
    }

    private static func name(_ descriptor: CTFontDescriptor) -> String? {
        CTFontDescriptorCopyAttribute(descriptor, kCTFontNameAttribute) as? String
    }

    /// The face at Regular, or as near as its weight axis goes: some variable fonts are Thin as they come.
    private static func regular(_ descriptor: CTFontDescriptor) -> CTFontDescriptor {
        let axes = CTFontCopyVariationAxes(CTFontCreateWithFontDescriptor(descriptor, 24, nil)) as? [[CFString: Any]]
        guard let weight = axes?.first(where: { $0[kCTFontVariationAxisIdentifierKey] as? Int == FontTables.wght }),
              let low = weight[kCTFontVariationAxisMinimumValueKey] as? Double,
              let high = weight[kCTFontVariationAxisMaximumValueKey] as? Double, low < high else { return descriptor }
        let variation = [FontTables.wght: min(max(400, low), high)]
        return CTFontDescriptorCreateCopyWithAttributes(
            descriptor, [kCTFontVariationAttribute: variation] as CFDictionary)
    }
}
