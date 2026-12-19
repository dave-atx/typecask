import CoreText
import Foundation
import UniformTypeIdentifiers

/// A family of fonts added from someone's own files, kept in a folder of the app's container. iOS installs a
/// font for every app only from an app's bundle or its On-Demand Resources, so Typecask draws these from their
/// files for their pages and Try It Out, and installs them for every app through a configuration profile.
nonisolated struct PersonalFamily: Identifiable, Equatable, @unchecked Sendable {
    /// Its folder's name, a UUID, which its configuration profile is identified by too.
    let id: String
    let name: String
    let files: [URL]
    let faces: Int
    let bytes: Int64
    let added: Date
    /// The face nearest regular, which its row and page are set in.
    let regular: CTFontDescriptor
    /// Each file's first PostScript name, to tell whether every app has the family.
    let postScriptNames: [String]
    /// Whether a file is a variable font with named styles, of which other apps get only the default (see
    /// `SingleFonts`).
    let isVariable: Bool
    /// A line to show it with: the catalog's sample where the face has every letter of it, or letters it has.
    let sample: String
    /// From the regular face's name table, where the font says.
    let designer: String?
    let version: String?
    let copyright: String?
    let license: String?

    static func == (lhs: PersonalFamily, rhs: PersonalFamily) -> Bool {
        lhs.id == rhs.id && lhs.files == rhs.files && lhs.bytes == rhs.bytes
    }

    func font(size: CGFloat) -> CTFont {
        CTFontCreateWithFontDescriptor(regular, size, nil)
    }
}

/// The fonts someone has added: reading them in from files and zip archives, keeping them, and telling which
/// every app can use, through a profile installed in Settings.
@Observable
final class PersonalFonts {
    private(set) var families: [PersonalFamily] = []
    /// The families every app can use, by ID.
    private(set) var installed: Set<String> = []
    /// The families whose profile Safari downloaded lately, by ID, which aren't installed yet: Settings holds a
    /// downloaded profile for about eight minutes, waiting to be installed.
    private(set) var waiting: Set<String> = []
    private(set) var isImporting = false
    /// Whether the file picker for adding fonts is open, from My Fonts' buttons or the File menu.
    var isPicking = false
    /// Whether the families have been read, at launch, so a page restored then can tell a family gone from one not
    /// read yet.
    private(set) var hasRead = false
    /// What the last import left out, for the page to say.
    var report: ImportReport?

    struct ImportReport: Identifiable {
        let id = UUID()
        /// The families added or added to, by ID.
        let added: [String]
        /// Files that weren't fonts this can use, each with why.
        let skipped: [Skipped]
    }

    nonisolated struct Skipped: Sendable {
        let name: String
        let reason: Reason
    }

    nonisolated enum Reason: Sendable {
        case notAFont, encrypted, unreadableArchive, archiveTooLarge, unreadable

        var description: String {
            switch self {
            case .notAFont: String(localized: "not a TrueType or OpenType font")
            case .encrypted: String(localized: "encrypted")
            case .unreadableArchive: String(localized: "not a zip archive this can open")
            case .archiveTooLarge: String(localized: "a zip64 archive, which this can't open")
            case .unreadable: String(localized: "couldn't be read")
            }
        }
    }

    static let title: LocalizedStringResource = "My Fonts"
    static let symbol = "folder.badge.person.crop"

    /// The folder holding a folder for each family.
    nonisolated static var folder: URL {
        URL.applicationSupportDirectory.appending(path: "Personal Fonts", directoryHint: .isDirectory)
    }

    /// Whether a family is still kept, as the last page restored at launch asks before the families are read.
    nonisolated static func exists(_ id: String) -> Bool {
        !id.isEmpty && !id.contains("/") && FileManager.default.fileExists(atPath: folder.appending(path: id).path)
    }

    func family(_ id: String) -> PersonalFamily? {
        families.first { $0.id == id }
    }

    func refresh() async {
        families = await Self.read(sample: Catalog.bundled.sampleText)
        hasRead = true
        refreshInstalled()
    }

    /// Which families every app has, looked up by name: Typecask never registers these itself, so a face that
    /// resolves is one a profile installed. Checked on every return to the app, as from installing one in Settings.
    func refreshInstalled() {
        let installed = Set(families.filter { family in
            family.postScriptNames.first.map { name in
                CTFontCopyPostScriptName(CTFontCreateWithName(name as CFString, 12, nil)) as String == name
            } ?? false
        }.map(\.id))
        if installed != self.installed {
            self.installed = installed
        }
        let now = Date.now.timeIntervalSince1970
        var offers = Self.offers.filter { !installed.contains($0.key) && now - $0.value < 600 }
        offers = offers.filter { id, _ in families.contains { $0.id == id } || !hasRead }
        Self.offers = offers
        let waiting = Set(offers.keys)
        if waiting != self.waiting {
            self.waiting = waiting
        }
    }

    /// Notes that Safari downloaded the family's profile, so it reads as waiting for Settings.
    func downloadedProfile(of family: PersonalFamily) {
        Self.offers[family.id] = Date.now.timeIntervalSince1970
        refreshInstalled()
    }

    /// When each family's profile was last downloaded, by ID, kept across launches: installing one in Settings can
    /// mean leaving the app long enough for iOS to end it.
    private static var offers: [String: Double] {
        get { UserDefaults.standard.dictionary(forKey: "personalFontProfiles") as? [String: Double] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "personalFontProfiles") }
    }

    /// Adds the fonts among the files: fonts, zip archives of them and folders, each font to the family of its
    /// name, kept or new. Returns the report, which `report` holds too where something was left out.
    @discardableResult
    func add(_ urls: [URL]) async -> ImportReport {
        isImporting = true
        defer { isImporting = false }
        let existing = Dictionary(families.map { ($0.name, $0.id) }) { first, _ in first }
        let (added, skipped) = await Self.write(urls, into: existing)
        await refresh()
        let report = ImportReport(added: added, skipped: skipped)
        if !skipped.isEmpty || added.isEmpty {
            self.report = report
        }
        return report
    }

    func delete(_ family: PersonalFamily) {
        try? FileManager.default.removeItem(at: Self.folder.appending(path: family.id))
        families.removeAll { $0.id == family.id }
        installed.remove(family.id)
        waiting.remove(family.id)
        Self.offers[family.id] = nil
    }

    // MARK: Reading and writing

    /// Keeps the fonts among the files, returning the families added to, by ID, and what was left out.
    @concurrent
    nonisolated private static func write(_ urls: [URL],
                                          into existing: [String: String]) async -> ([String], [Skipped]) {
        var importer = Importer(folders: existing)
        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            for file in files(at: url) {
                importer.read(file)
            }
        }
        return (importer.added, importer.skipped)
    }

    /// Reads files in and keeps the fonts among them, each in its family's folder as it's read.
    nonisolated private struct Importer {
        /// Each family's folder, by family name.
        var folders: [String: String]
        var added: [String] = []
        var skipped: [Skipped] = []

        mutating func read(_ file: URL) {
            let name = file.lastPathComponent
            guard let data = try? Data(contentsOf: file, options: .mappedIfSafe) else {
                skipped.append(Skipped(name: name, reason: .unreadable))
                return
            }
            guard ZipArchive.isArchive(data) else {
                keep(data, named: name)
                return
            }
            do {
                let archive = try ZipArchive(data)
                for entry in archive.entries where isFontName(entry.path) {
                    if let contents = archive.contents(of: entry) {
                        keep(contents, named: entry.name)
                    } else {
                        skipped.append(Skipped(name: entry.name, reason: entry.isEncrypted ? .encrypted : .unreadable))
                    }
                }
            } catch .tooLarge {
                skipped.append(Skipped(name: name, reason: .archiveTooLarge))
            } catch {
                skipped.append(Skipped(name: name, reason: .unreadableArchive))
            }
        }

        private mutating func keep(_ data: Data, named name: String) {
            guard let face = face(in: data) else {
                skipped.append(Skipped(name: name, reason: .notAFont))
                return
            }
            let id = folders[face.family] ?? UUID().uuidString
            folders[face.family] = id
            let folder = PersonalFonts.folder.appending(path: id, directoryHint: .isDirectory)
            let fileName = safeName(name)
            let manager = FileManager.default
            do {
                try manager.createDirectory(at: folder, withIntermediateDirectories: true)
                // The same face added again, under any file name, replaces the one kept.
                let kept = (try? manager.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
                for file in kept
                where file.lastPathComponent == fileName || firstPostScriptName(file) == face.postScriptName {
                    try manager.removeItem(at: file)
                }
                try data.write(to: folder.appending(path: fileName), options: .atomic)
                if !added.contains(id) {
                    added.append(id)
                }
            } catch {
                skipped.append(Skipped(name: name, reason: .unreadable))
            }
        }
    }

    /// The file itself, or a folder's files, however deep.
    nonisolated private static func files(at url: URL) -> [URL] {
        guard (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true else { return [url] }
        let enumerator = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.isRegularFileKey],
                                                        options: [.skipsHiddenFiles, .skipsPackageDescendants])
        return (enumerator?.allObjects as? [URL] ?? []).filter {
            (try? $0.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true
        }
        .sorted { $0.path < $1.path }
    }

    /// An archive's fonts, leaving out the resource forks a Mac's archiver adds, which share their names.
    nonisolated private static func isFontName(_ path: String) -> Bool {
        let name = path.split(separator: "/").last.map(String.init) ?? path
        return !path.hasPrefix("__MACOSX/") && !name.hasPrefix(".")
            && ["ttf", "otf", "ttc", "otc"].contains((name as NSString).pathExtension.lowercased())
    }

    /// A file name without a path in it, for one from an archive.
    nonisolated private static func safeName(_ name: String) -> String {
        let cleaned = name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        return cleaned.isEmpty || cleaned.hasPrefix(".") ? "Font-\(cleaned)" : cleaned
    }

    /// The family and PostScript name of the font's first face, if it's a TrueType or OpenType font or collection:
    /// what a profile can install. Core Text reads WOFF too, which a profile can't.
    nonisolated private static func face(in data: Data) -> (family: String, postScriptName: String)? {
        let signatures: [[UInt8]] = [[0, 1, 0, 0], Array("OTTO".utf8), Array("true".utf8), Array("ttcf".utf8)]
        guard signatures.contains(where: data.starts), data.count < 200_000_000,
              let descriptor = (CTFontManagerCreateFontDescriptorsFromData(data as CFData) as? [CTFontDescriptor])?
                .first else { return nil }
        let font = CTFontCreateWithFontDescriptor(descriptor, 12, nil)
        return (CTFontCopyFamilyName(font) as String, CTFontCopyPostScriptName(font) as String)
    }

    /// "2.015" from "Version 2.015; 2015-08-06; http://www.latofonts.com/", as the name table often has it.
    nonisolated private static func shortVersion(_ version: String) -> String {
        let first = version.split(separator: ";").first.map(String.init) ?? version
        return first.replacing(/^\s*Version\s+/.ignoresCase(), with: "").trimmingCharacters(in: .whitespaces)
    }

    nonisolated private static func firstPostScriptName(_ file: URL) -> String? {
        (CTFontManagerCreateFontDescriptorsFromURL(file as CFURL) as? [CTFontDescriptor])?.first.map {
            CTFontCopyPostScriptName(CTFontCreateWithFontDescriptor($0, 12, nil)) as String
        }
    }

    /// Every family kept, by name.
    @concurrent
    nonisolated private static func read(sample: String) async -> [PersonalFamily] {
        let manager = FileManager.default
        let keys: Set<URLResourceKey> = [.creationDateKey, .fileSizeKey]
        let folders = (try? manager.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(keys))) ?? []
        return folders.compactMap { folder -> PersonalFamily? in
            let files = ((try? manager.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(keys),
                                                            options: .skipsHiddenFiles)) ?? [])
                .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
            let faces = files.map {
                CTFontManagerCreateFontDescriptorsFromURL($0 as CFURL) as? [CTFontDescriptor] ?? []
            }
            let fonts = faces.joined().map { CTFontCreateWithFontDescriptor($0, 24, nil) }
            guard let first = fonts.first else {
                // Emptied, as by an import that failed partway; nothing to show.
                try? manager.removeItem(at: folder)
                return nil
            }
            // Regular is nearest zero weight and width, upright, as Try It Out picks it.
            func distance(_ font: CTFont) -> Double {
                let traits = CTFontCopyTraits(font) as? [CFString: Any] ?? [:]
                let italic = CTFontGetSymbolicTraits(font).contains(.traitItalic) ? 1.0 : 0
                return abs(traits[kCTFontWidthTrait] as? Double ?? 0) + italic
                    + abs(traits[kCTFontWeightTrait] as? Double ?? 0)
            }
            let regular = fonts.min { distance($0) < distance($1) } ?? first
            let names = FontTables.nameStrings(of: regular)
            let covered = CTFontCopyCharacterSet(regular) as CharacterSet
            let line = sample.split(separator: "\n").first.map(String.init) ?? sample
            // Letters it has, for a face without the sample's, like one for another script.
            func letters() -> String {
                String(String.UnicodeScalarView((0x21...0xFFFF).lazy.compactMap(Unicode.Scalar.init)
                    .filter { covered.contains($0) && $0.properties.isAlphabetic }.prefix(26)))
            }
            let values = folder.resourceValues(keys)
            return PersonalFamily(
                id: folder.lastPathComponent, name: CTFontCopyFamilyName(first) as String, files: files,
                faces: fonts.count,
                bytes: files.reduce(0) { $0 + Int64($1.resourceValues(keys)?.fileSize ?? 0) },
                added: values?.creationDate ?? .now, regular: CTFontCopyFontDescriptor(regular),
                postScriptNames: faces.compactMap(\.first).map {
                    CTFontCopyPostScriptName(CTFontCreateWithFontDescriptor($0, 12, nil)) as String
                },
                isVariable: files.contains { file in
                    (try? Data(contentsOf: file, options: .mappedIfSafe)).map(SingleFonts.hasNamedInstances) ?? false
                },
                sample: TryOutText.draws(line, covered) ? line : letters(),
                designer: names[9], version: names[5].map(shortVersion), copyright: names[0], license: names[13])
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

nonisolated private extension URL {
    func resourceValues(_ keys: Set<URLResourceKey>) -> URLResourceValues? {
        try? resourceValues(forKeys: keys)
    }
}
