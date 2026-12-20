import CoreText
import SwiftUI

/// Finds the cask's full fonts for the editor: those installed, else its On-Demand Resources tag's, read from
/// the tag's data assets without installing them, so they're the app's alone and go with the editor.
@Observable
final class TryOutLoader {
    nonisolated struct Axis: Identifiable, Sendable {
        let id: Int
        let name: String
        let range: ClosedRange<Double>
        let defaultValue: Double
    }

    /// Core Text's descriptors are immutable, so a face can cross to the main actor.
    nonisolated struct Face: Identifiable, @unchecked Sendable {
        var id = 0
        let name: String
        let family: String
        let postScriptName: String
        let descriptor: CTFontDescriptor
        /// A variable face's named instances.
        let instances: [FontTables.Instance]
        let axes: [Axis]
        /// Width from normal, width, italic and weight, which faces are listed by.
        let order: [Double]
    }

    nonisolated struct Loaded: Sendable {
        /// Never empty, and for nearly every cask just one.
        let typefaces: [Typeface]
        /// The one the cask is previewed in.
        let primary: Typeface

        /// The typeface of that name, else the primary one.
        func typeface(named name: String?) -> Typeface {
            typefaces.first { $0.name == name } ?? primary
        }
    }

    enum Phase {
        case loading
        case loaded(Loaded)
        case failed(String)
    }

    private(set) var phase = Phase.loading
    private(set) var progress = 0.0
    /// Whether a load has begun, so the page and its editor, which share a loader, load once.
    private var started = false
    /// Whether the faces are the installed copies, which an update replaces and which need no download.
    private(set) var readsInstalled: Bool

    /// `installed` when the fonts to load are on the device already, so a page says so from its first frame.
    init(installed: Bool = false) {
        readsInstalled = installed
    }

    var isLoaded: Bool {
        if case .loaded = phase { true } else { false }
    }

    func load(_ cask: Cask, installed: Bool, sample: String) async {
        guard !started else { return }
        started = true
        readsInstalled = installed
        let prepared: Loaded?
        if installed {
            #if DEBUG
            // Holds back the installed fonts, for the UI tests to see a page reading them.
            if ProcessInfo.processInfo.environment["TYPECASK_SLOW_SPECIMEN"] != nil {
                try? await Task.sleep(for: .seconds(5))
            }
            #endif
            prepared = await Self.prepare(Self.installed(cask), sample: sample, glyphs: cask.glyphs,
                                          primaryFont: cask.primaryFont)
        } else {
            let request: NSBundleResourceRequest
            do {
                request = try await access(cask.pack ?? cask.token)
            } catch {
                phase = .failed(error.localizedDescription)
                return
            }
            // Copied out of the tag's pack, which the data assets map: ending access unmaps it, and the fonts made
            // from the mapping then read freed memory whenever anything draws them. Keeping the request while the
            // editor was open wasn't enough: UIKit lays out a text view's selection after its sheet has gone, and
            // build 17 crashed doing so in the background.
            let data = cask.assets.compactMap { name in
                NSDataAsset(name: name)?.data.withUnsafeBytes { Data(bytes: $0.baseAddress!, count: $0.count) }
            }
            request.endAccessingResources()
            prepared = await Self.prepare(.files(data), sample: sample, glyphs: cask.glyphs,
                                          primaryFont: cask.primaryFont)
        }
        guard let prepared else {
            phase = .failed(String(localized: "This build's copy of the fonts couldn't be read."))
            return
        }
        phase = .loaded(prepared)
    }

    /// Downloads the tag, trying once more if iOS loses its own download: just after an update of the app, it can fail
    /// to move the pack into place, saying it doesn't exist, and the next try works.
    private func access(_ tag: String, retries: Int = 1) async throws -> NSBundleResourceRequest {
        let request = NSBundleResourceRequest(tags: [tag])
        let observation = request.progress.observe(\.fractionCompleted) { @Sendable [weak self] progress, _ in
            let fraction = progress.fractionCompleted
            Task { @MainActor in self?.progress = fraction }
        }
        defer { observation.invalidate() }
        do {
            try await request.beginAccessingResources()
            return request
        } catch CocoaError.fileNoSuchFile where retries > 0 {
            try await Task.sleep(for: .seconds(1))
            return try await access(tag, retries: retries - 1)
        }
    }

    /// A family built into iOS, whose faces are on the device already. Never one from Settings' More Fonts: resolving
    /// one of those through Core Text downloads it.
    func load(_ family: AppleFontFamily, sample: String) async {
        guard !started, family.builtIn else { return }
        started = true
        let query = CTFontDescriptorCreateWithAttributes([kCTFontFamilyNameAttribute: family.name] as CFDictionary)
        let mandatory = Set([kCTFontFamilyNameAttribute as String]) as CFSet
        let descriptors = CTFontDescriptorCreateMatchingFontDescriptors(query, mandatory) as? [CTFontDescriptor] ?? []
        guard let prepared = await Self.prepare(.installed(descriptors), sample: sample, glyphs: false) else {
            phase = .failed(String(localized: "This font's styles couldn't be read."))
            return
        }
        phase = .loaded(prepared)
    }

    /// A family added from someone's own files, drawn from those files.
    func load(_ family: PersonalFamily, sample: String) async {
        guard !started else { return }
        started = true
        guard let prepared = await Self.prepare(.urls(family.files), sample: sample, glyphs: false) else {
            phase = .failed(String(localized: "This font's styles couldn't be read."))
            return
        }
        phase = .loaded(prepared)
    }

    nonisolated private enum Source: @unchecked Sendable {
        /// The font files themselves.
        case files([Data])
        /// Font files the app keeps, which Core Text reads as it draws.
        case urls([URL])
        /// Installed fonts, which the system keeps where the app can't read the files, but can draw.
        case installed([CTFontDescriptor])
    }

    /// The installed faces that share a file with any of the cask's assets, which are named after a file's first
    /// face, as FontInstaller's uninstall finds them. Until it's updated, a cask whose source has since renamed its
    /// fonts has only the old ones (`Cask.formerFonts`).
    private static func installed(_ cask: Cask) -> Source {
        let registered = CTFontManagerCopyRegisteredFontDescriptors(.persistent, true) as? [CTFontDescriptor] ?? []
        func url(_ descriptor: CTFontDescriptor) -> URL? {
            CTFontDescriptorCopyAttribute(descriptor, kCTFontURLAttribute) as? URL
        }
        func faces(_ names: [String]) -> [CTFontDescriptor] {
            let files = Set(registered.filter { descriptor in
                (CTFontDescriptorCopyAttribute(descriptor, kCTFontNameAttribute) as? String)
                    .map(names.contains) ?? false
            }.compactMap(url))
            return registered.filter { url($0).map(files.contains) ?? false }
        }
        let current = faces(cask.assets)
        return .installed(current.isEmpty ? faces(cask.formerFonts) : current)
    }

    /// The faces in reading order, regular before bold and upright before italic, the editor's text, made from the
    /// face nearest regular, and the page's specimen, for each typeface the fonts make. Off the main actor: a CJK
    /// face's character set, the ligature checks and the language checks take a moment.
    @concurrent
    nonisolated private static func prepare(_ source: Source, sample: String, glyphs: Bool,
                                            primaryFont: String? = nil) async -> Loaded? {
        let descriptors: [CTFontDescriptor] = switch source {
        case .files(let files):
            files.flatMap { CTFontManagerCreateFontDescriptorsFromData($0 as CFData) as? [CTFontDescriptor] ?? [] }
        case .urls(let urls):
            urls.flatMap { CTFontManagerCreateFontDescriptorsFromURL($0 as CFURL) as? [CTFontDescriptor] ?? [] }
        case .installed(let descriptors):
            descriptors
        }
        var seen = Set<String>()
        var faces = descriptors.compactMap { descriptor -> Face? in
            let font = CTFontCreateWithFontDescriptor(descriptor, 24, nil)
            let postScriptName = CTFontCopyPostScriptName(font) as String
            guard seen.insert(postScriptName).inserted else { return nil }
            let traits = CTFontCopyTraits(font) as? [CFString: Any] ?? [:]
            let weight = traits[kCTFontWeightTrait] as? Double ?? 0
            let width = traits[kCTFontWidthTrait] as? Double ?? 0
            let italic = CTFontGetSymbolicTraits(font).contains(.traitItalic) ? 1.0 : 0
            let name = CTFontCopyName(font, kCTFontStyleNameKey) as String? ?? postScriptName
            return Face(name: name, family: CTFontCopyFamilyName(font) as String, postScriptName: postScriptName,
                        descriptor: descriptor, instances: FontTables.namedInstances(of: font), axes: axes(of: font),
                        order: [abs(width), width, italic, weight])
        }
        .sorted { $0.order.lexicographicallyPrecedes($1.order) }
        for index in faces.indices {
            faces[index].id = index
        }
        let split = Typeface.split(faces)
        let typefaces = split.compactMap { name, faces in
            typeface(of: faces, named: name, among: split.count, sample: sample, glyphs: glyphs)
        }
        let primary = split.first { $0.faces.contains { $0.postScriptName == primaryFont } }?.name
        guard let first = typefaces.first(where: { $0.name == primary }) ?? typefaces.first else { return nil }
        return Loaded(typefaces: typefaces, primary: first)
    }

    /// The typeface these faces make, one of `count` the cask has.
    nonisolated private static func typeface(of faces: [Face], named name: String, among count: Int, sample: String,
                                             glyphs: Bool) -> Typeface? {
        // Regular is nearest zero weight and width, upright.
        func distance(_ order: [Double]) -> Double { order[0] + order[2] + abs(order[3]) }
        guard let regular = faces.min(by: { distance($0.order) < distance($1.order) }) else {
            return nil
        }
        let font = CTFontCreateWithFontDescriptor(regular.descriptor, 24, nil)
        let specimen = Specimen(faces: faces, typeface: count > 1 ? name : nil)
        let made = TryOutText.make(font: font, sample: sample, glyphs: glyphs)
        // A line for each feature the face has, to see it change when its switch is turned on.
        let lines = specimen.features.map(\.sampleLine)
        let text = lines.isEmpty ? made.text : made.text + "\n\n" + lines.joined(separator: "\n")
        return Typeface(name: name, specimen: specimen, text: text, hasLigatures: made.hasLigatures)
    }

    /// A variable face's axes that it doesn't hide, each with its name and range.
    nonisolated private static func axes(of font: CTFont) -> [Axis] {
        let axes = CTFontCopyVariationAxes(font) as? [[CFString: Any]] ?? []
        return axes.compactMap { axis in
            guard axis[kCTFontVariationAxisHiddenKey] as? Bool != true,
                  let id = axis[kCTFontVariationAxisIdentifierKey] as? Int,
                  let low = axis[kCTFontVariationAxisMinimumValueKey] as? Double,
                  let high = axis[kCTFontVariationAxisMaximumValueKey] as? Double, low < high else { return nil }
            // The axis's tag, wght or wdth, where it has no name.
            let tag = [24, 16, 8, 0].map { UInt8(truncatingIfNeeded: id >> $0) }
            let fallback = String(bytes: tag, encoding: .ascii) ?? ""
            return Axis(id: id, name: axis[kCTFontVariationAxisNameKey] as? String ?? fallback, range: low...high,
                        defaultValue: axis[kCTFontVariationAxisDefaultValueKey] as? Double ?? low)
        }
    }
}
