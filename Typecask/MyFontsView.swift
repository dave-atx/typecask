import CoreText
import SwiftUI
import UniformTypeIdentifiers

/// Fonts someone brings themselves, which the catalog doesn't have, like ones bought from a foundry: from Files,
/// another app's share sheet or Open In, or dragged here, as fonts, zip archives of them or folders. Each gets a page
/// like a cask's, set from its files.
struct MyFontsView: View {
    @Environment(PersonalFonts.self) private var fonts
    @State private var picking = false
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        ScrollView {
            if fonts.families.isEmpty {
                ContentUnavailableView {
                    Label("Add Your Own Fonts", systemImage: PersonalFonts.symbol)
                } description: {
                    Text("""
                        For fonts that aren't in Typecask's catalog, like ones you've bought from a foundry or \
                        downloaded elsewhere. Add TrueType or OpenType files, or zip archives of them, to see each \
                        as a specimen, try it out, and install it for every app.
                        """)
                } actions: {
                    Button("Add Fonts", systemImage: "plus") { picking = true }
                        .buttonStyle(.glassProminent)
                        .accessibilityIdentifier("addFontsEmpty")
                }
                .padding(.top, 60)
            } else {
                LazyVStack(alignment: .leading, spacing: 0) {
                    CollectionSummary(text: """
                        Fonts you've added yourself, for those Typecask's catalog doesn't have, like ones you've \
                        bought from a foundry. Add TrueType or OpenType files, or zip archives of them, with + or by \
                        dragging them here, or open them in Typecask from Files. Install one to use it in every app.
                        """)
                        .padding([.horizontal, .top])
                    ForEach(fonts.families) { family in
                        NavigationLink(value: GalleryPage.personal(family.id)) {
                            PersonalFontRow(family: family, installed: fonts.installed.contains(family.id),
                                            waiting: fonts.waiting.contains(family.id),
                                            size: sampleSize(horizontalSizeClass))
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("personal.\(family.name)")
                        Divider()
                    }
                }
            }
        }
        .overlay {
            if fonts.isImporting {
                ProgressView("Adding Fonts…")
                    .padding()
                    .glassEffect(in: .rect(cornerRadius: 16))
            }
        }
        .navigationTitle(Text(PersonalFonts.title))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Add Fonts", systemImage: "plus") { picking = true }
                    .accessibilityIdentifier("addFonts")
            }
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: PersonalFontFile.contentTypes,
                      allowsMultipleSelection: true) { result in
            if case .success(let urls) = result {
                Task { await fonts.add(urls) }
            }
        }
        .dropDestination(for: PersonalFontFile.self) { files, _ in
            Task {
                await fonts.add(files.map(\.url))
                for file in files {
                    try? FileManager.default.removeItem(at: file.url.deletingLastPathComponent())
                }
            }
            return !files.isEmpty
        }
    }
}

/// A family's row: its name and how many styles, or that it's waiting to be installed in Settings, over its sample
/// set in it.
private struct PersonalFontRow: View {
    let family: PersonalFamily
    let installed: Bool
    let waiting: Bool
    let size: CGFloat
    @ScaledMetric(relativeTo: .largeTitle) private var scale: CGFloat = 1

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SampleRowHeader(title: family.name, status: installed ? .installed : nil) {
                if waiting {
                    Label("Finish Installing in Settings", systemImage: "clock.badge.exclamationmark")
                } else {
                    Text("^[\(family.faces) style](inflect: true)")
                }
            }
            Text(family.sample)
                .font(Font(family.font(size: size * scale)))
                .lineLimit(2)
                .accessibilityHidden(true)
        }
        .sampleRowLayout()
        .accessibilityElement(children: .combine)
    }
}

/// A personal family's page, laid out like a cask's: a masthead, Install and Try It Out, its facts, then the full
/// specimen, which its files are on hand for.
struct PersonalFontPage: View {
    let id: String
    @Environment(PersonalFonts.self) private var fonts

    var body: some View {
        if let family = fonts.family(id) {
            PersonalFontDetail(family: family)
        } else if fonts.hasRead {
            ContentUnavailableView("Font Not Found", systemImage: "questionmark.square.dashed",
                                   description: Text("It was deleted from My Fonts."))
        } else {
            // The families are still being read, at launch.
            ProgressView()
        }
    }
}

private struct PersonalFontDetail: View {
    let family: PersonalFamily
    @Environment(PersonalFonts.self) private var fonts
    @Environment(\.dismiss) private var dismiss
    @State private var loader = TryOutLoader()
    @State private var tryOut: TryOutStart?
    @Namespace private var tryOutNamespace
    @State private var showsSteps = false
    @State private var confirmsDelete = false
    @State private var installError: String?

    private var installed: Bool { fonts.installed.contains(family.id) }
    /// Whether Safari has downloaded the profile, which Settings has yet to install.
    private var waiting: Bool { fonts.waiting.contains(family.id) }

    var body: some View {
        ScrollView {
            // No spacing of its own: the gaps are views (see SpecimenGap).
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 20) {
                    masthead
                    WrappingRows(spacing: 12) { buttons }
                    status
                    facts
                }
                if case .loaded(let loaded) = loader.phase {
                    let specimen = loaded.specimen
                    SpecimenGap()
                    SpecimenStyles(specimen: specimen, sample: family.sample, ligatures: true)
                    // Each only where the face has it, or the gaps would double up.
                    if specimen.hasFeatures {
                        SpecimenGap()
                        SpecimenFeatures(specimen: specimen)
                    }
                    if specimen.hasSetting {
                        SpecimenGap()
                        SpecimenSetting(specimen: specimen, ligatures: true)
                    }
                    SpecimenGap()
                    SpecimenCharacters(specimen: specimen)
                    if specimen.hasLanguages {
                        SpecimenGap()
                        SpecimenLanguages(specimen: specimen)
                    }
                }
                if let license = family.license {
                    SpecimenGap()
                    VStack(alignment: .leading, spacing: 8) {
                        Divider()
                        DisclosureGroup("License") {
                            Text(license)
                                .font(.footnote)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.top, 8)
                        }
                    }
                }
            }
            .padding()
        }
        .navigationTitle(family.name)
        .navigationBarTitleDisplayMode(.inline)
        .environment(\.tryOut, TryOutOpener(token: "personal/\(family.id)", namespace: tryOutNamespace,
                                            open: { tryOut = $0 }))
        .sheet(item: $tryOut) { start in
            TryItOutView(fonts: .personal(family), loader: loader, start: start)
                // A page on iPad, not a form sheet: an editor wants the room.
                .presentationSizing(.page)
                .navigationTransition(.zoom(sourceID: start.source, in: tryOutNamespace))
        }
        .task { await loader.load(family, sample: family.sample) }
        .onAppear { fonts.refreshInstalled() }
        .sheet(isPresented: $showsSteps) {
            ProfileInstallSheet(family: family) {
                showsSteps = false
                install()
            }
        }
        .alert("Couldn't Make the Profile", isPresented: Binding { installError != nil } set: { _ in
            installError = nil
        }) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(installError ?? "")
        }
        .confirmationDialog("Delete \(family.name)?", isPresented: $confirmsDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                fonts.delete(family)
                dismiss()
            }
        } message: {
            Text(installed || waiting
                ? "Other apps keep it until you remove its profile in Settings › General › VPN & Device Management."
                : "This removes its files from Typecask.")
        }
    }

    private var masthead: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(poster)
                .font(Font(family.font(size: 144)))
                .lineLimit(1)
                .minimumScaleFactor(0.25)
                .accessibilityHidden(true)
            Text(family.name)
                .font(.largeTitle.bold())
                .accessibilityAddTraits(.isHeader)
            Text("Added by you")
                .font(.subheadline)
                .foregroundStyle(Color(.captionText))
        }
    }

    /// abc, as a cask's page has, or for a face without those letters, the first three it has.
    private var poster: String {
        ["a", "b", "c"].allSatisfy(family.sample.contains) ? "abc" : String(family.sample.filter(\.isLetter).prefix(3))
    }

    @ViewBuilder private var buttons: some View {
        if installed {
            // Green on the icon alone: green text is about 2:1 on white.
            Label {
                Text("Installed")
            } icon: {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Color(.installedBadge))
            }
        } else if !waiting {
            Button("Install", systemImage: "arrow.down.circle") { showsSteps = true }
                .buttonStyle(.glassProminent)
                .accessibilityHint(Text("Shows how to install this font for every app, through Safari and Settings."))
                .accessibilityIdentifier("installProfile")
        }
        Button("Try It Out", systemImage: "character.cursor.ibeam") {
            tryOut = TryOutStart(source: "button")
        }
        .buttonStyle(.glass)
        .accessibilityHint(Text("Type in this font."))
        .matchedTransitionSource(id: "button", in: tryOutNamespace)
        .accessibilityIdentifier("tryItOut")
        Button("Delete", systemImage: "trash", role: .destructive) { confirmsDelete = true }
            .buttonStyle(.glass)
            .accessibilityIdentifier("deletePersonal")
    }

    @ViewBuilder private var status: some View {
        if installed {
            Text("""
                Every app can use this font. To remove it, delete its profile in Settings › General › \
                VPN & Device Management.
                """)
                .font(.footnote)
                .foregroundStyle(.secondary)
        } else if waiting {
            // Not installed yet: Safari has the profile in Settings, which has yet to install it.
            VStack(alignment: .leading, spacing: 12) {
                Label {
                    Text("Not Installed Yet")
                } icon: {
                    Image(systemName: "clock.badge.exclamationmark")
                        .foregroundStyle(.orange)
                }
                .font(.headline)
                ProfileInstallSteps(name: family.name, from: 2)
                Button("Download Profile Again", systemImage: "arrow.clockwise") { install() }
                    .buttonStyle(.glass)
                    .accessibilityIdentifier("downloadProfileAgain")
            }
            .padding()
            .background(.orange.opacity(0.08), in: .rect(cornerRadius: 16))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("profileWaiting")
        }
        if !installed, family.isVariable {
            Label {
                Text(VariableFontNote.text)
            } icon: {
                Image(systemName: "info.circle")
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
    }

    private var facts: some View {
        VStack(spacing: 8) {
            if let designer = family.designer {
                LabeledContent("Designer", value: designer)
            }
            if let version = family.version {
                LabeledContent("Version", value: version)
            }
            LabeledContent("Styles", value: family.faces, format: .number)
            LabeledContent("Files", value: family.files.count, format: .number)
            LabeledContent("Size") { Text(family.bytes, format: .byteCount(style: .file)) }
            LabeledContent("Added") { Text(family.added, format: .dateTime.year().month().day()) }
            if let copyright = family.copyright {
                Text(copyright)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .labeledContentStyle(.detailRow)
    }

    private func install() {
        Task {
            do {
                try await FontProfile.install(family)
                fonts.downloadedProfile(of: family)
            } catch {
                installError = error.localizedDescription
            }
        }
    }
}

/// A font or zip archive dropped on My Fonts, copied out of the drop, which deletes its own copy once it's done.
nonisolated struct PersonalFontFile: Transferable {
    let url: URL

    static let contentTypes: [UTType] = [.font, .zip, .folder]

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .font) { try copy($0.file) }
        FileRepresentation(importedContentType: .zip) { try copy($0.file) }
    }

    private static func copy(_ file: URL) throws -> PersonalFontFile {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let copy = folder.appending(path: file.lastPathComponent)
        try FileManager.default.copyItem(at: file, to: copy)
        return PersonalFontFile(url: copy)
    }
}

extension View {
    /// Says what an import of personal fonts left out, or that it found none.
    func importReport() -> some View {
        modifier(ImportReportAlert())
    }
}

private struct ImportReportAlert: ViewModifier {
    @Environment(PersonalFonts.self) private var fonts

    func body(content: Content) -> some View {
        @Bindable var fonts = fonts
        content
            .alert(fonts.report?.added.isEmpty == false ? Text("Some Files Weren't Added") : Text("No Fonts Added"),
                   isPresented: Binding { fonts.report != nil } set: { if !$0 { fonts.report = nil } },
                   presenting: fonts.report) { _ in
                Button("OK", role: .cancel) {}
            } message: { report in
                let skipped = report.skipped.prefix(8).map { "\($0.name): \($0.reason.description)" }
                let more = report.skipped.count > 8
                    ? [String(localized: "and \(report.skipped.count - 8) more")] : []
                Text(skipped.isEmpty ? String(localized: "Nothing there was a font.")
                    : (skipped + more).joined(separator: "\n"))
            }
    }
}
