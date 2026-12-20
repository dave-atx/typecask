import AppIntents
import SwiftUI

/// A font's page, laid out as a type specimen: a masthead of its letters, name, Install and facts, then, from the
/// full fonts, each style, passages at reading sizes, the character set and the languages it covers.
/// The full fonts are the installed copies, or the cask's On-Demand Resources tag, as Try It Out downloads it:
/// as the page opens for most casks, or when asked for a big one; until then the page has only the preview's few
/// dozen glyphs.
struct CaskDetailView: View {
    let cask: Cask
    let catalog: Catalog
    @Environment(FontInstaller.self) private var installer
    /// Whether the samples draw a coding face's ligatures. Try It Out has the switch for them.
    private let ligatures = true
    /// The full fonts, once installed or asked for, which Try It Out shares.
    @State private var loader: TryOutLoader?
    /// The typeface picked, by name, of a cask that has several; nil for the one it's previewed in.
    @State private var typeface: String?
    /// Try It Out, while it's open, and what it opened to.
    @State private var tryOut: TryOutStart?
    @Namespace private var tryOutNamespace
    /// Whether the page's Install and Try It Out are on screen; once they aren't, the navigation bar has them.
    @State private var actionsVisible = true
    /// Whether the full specimen was asked for, so VoiceOver hears when it's ready and the page goes to it; most
    /// load unasked.
    @State private var announcesSpecimen = false
    /// Whether the installed fonts the full specimen was read from have since been updated.
    @State private var specimenIsStale = false
    /// Where the page has scrolled to and where its sections start (see `PageGeometry`).
    @State private var geometry = PageGeometry()
    /// The section the index marks as in view, set only when it changes.
    @State private var currentSection: PageSection?
    @State private var position = ScrollPosition()
    /// The page's width, index included, which decides whether there's room for the index.
    @State private var width: CGFloat = 0
    private var size = SpecimenSize()

    init(cask: Cask, catalog: Catalog) {
        self.cask = cask
        self.catalog = catalog
    }

    var body: some View {
        ScrollViewReader { proxy in
            HStack(alignment: .top, spacing: 0) {
                page
                // Beside the page where there's room for it, as on an iPad in landscape or with the sidebar hidden. A
                // narrower page keeps its width, since the character grid and passages need it more.
                if width >= 760 {
                    SectionIndex(sections: sections, current: currentSection) { section in
                        jump(to: section, with: proxy)
                    }
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            // The full specimen asked for from the actions row arrives below the fold, so the page goes to it.
            .onChange(of: specimen != nil) { _, loaded in
                if loaded, announcesSpecimen {
                    withAnimation { proxy.scrollTo(hasTypefaces ? PageSection.typefaces : .styles, anchor: .top) }
                }
            }
        }
        .navigationTitle(cask.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                PageShareLink(url: SiteLink.cask(cask), title: cask.name)
            }
            if !actionsVisible {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    PageToolbarActions(cask: cask)
                }
                // Not into the overflow menu on a narrow bar, as on iPhone Duo's outer display.
                .visibilityPriority(.high)
            }
        }
        // The bar holds Install and Try It Out while their own buttons are scrolled away, so it mustn't minimize
        // on scroll, which on iPhone Duo's outer display hid them until scrolling back up.
        .toolbarMinimizationBehavior(.never, for: .navigationBar)
        // The sample, each style and feature, the character shown large and the Try It Out button all open the
        // editor, set up for what was tapped, zooming from it.
        .offersTryOut(canTryOut ? TryOutOpener(token: cask.token, namespace: tryOutNamespace, open: openTryOut) : nil)
        .sheet(item: $tryOut) { start in
            if let loader {
                TryItOutView(fonts: .cask(cask), loader: loader, start: start)
                    // A page on iPad, not a form sheet: an editor wants the room.
                    .presentationSizing(.page)
                    .navigationTransition(.zoom(sourceID: start.source, in: tryOutNamespace))
            }
        }
        .task(id: loadsSpecimenUnasked) {
            if loadsSpecimenUnasked, loader == nil {
                loadSpecimen()
            }
        }
        .onChange(of: installer.status(of: cask)) { old, new in
            if old.isBusy, new == .installed, loader?.readsInstalled ?? false {
                specimenIsStale = true
            }
        }
        // Not under Try It Out, which shares the fonts and keeps the style picked by its place among them.
        .onChange(of: specimenIsStale && tryOut == nil) { _, refreshes in
            if refreshes {
                refreshSpecimen()
            }
        }
        .onChange(of: specimen != nil) { _, loaded in
            if loaded, announcesSpecimen {
                AccessibilityNotification.Announcement(String(localized: "Full specimen loaded.")).post()
            }
        }
        .promptsForReview(after: cask)
        // So Siri and Apple Intelligence take "this" to mean this font, as in "install this".
        .appEntityIdentifier(EntityIdentifier(for: FontEntity.self, identifier: cask.token))
        .focusedSceneValue(\.cask, cask)
        .onAppear { QuickActions.remember(cask) }
    }

    private var page: some View {
        ScrollView {
            // No spacing of its own: the section markers carry the gaps. Not lazy, so On This Page knows where
            // every section is (see SpecimenCharacters).
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 20) {
                    SpecimenMasthead(cask: cask, catalog: catalog)
                    CaskActions(cask: cask, fullSpecimen: fullSpecimenAction)
                        .onScrollVisibilityChange(threshold: 0.3) { visible in
                            withAnimation { actionsVisible = visible }
                        }
                    SpecimenFacts(cask: cask)
                }
                if let nerdVersion = catalog.nerdVersions[cask.token] {
                    anchor(.nerdFont)
                    NerdFontVersion(cask: nerdVersion, catalog: catalog)
                }
                if let loaded, let specimen {
                    if hasTypefaces {
                        anchor(.typefaces)
                        SpecimenTypefaces(typefaces: loaded.typefaces, selected: loaded.typeface(named: typeface)) {
                            typeface = $0.name
                        }
                    }
                    anchor(.styles)
                    SpecimenStyles(specimen: specimen, sample: sample, ligatures: ligatures)
                    // Each only where the face has it, or its marker's gaps would double up.
                    if specimen.hasFeatures {
                        anchor(.features)
                        SpecimenFeatures(specimen: specimen)
                    }
                    if specimen.hasSetting {
                        anchor(.setting)
                        SpecimenSetting(specimen: specimen, ligatures: ligatures)
                    }
                    anchor(.characters)
                    SpecimenCharacters(specimen: specimen)
                    if specimen.hasLanguages {
                        anchor(.languages)
                        SpecimenLanguages(specimen: specimen)
                    }
                } else if loader != nil {
                    // Its download's progress, or why it failed, once asked for from the actions row.
                    FullSpecimenPrompt(cask: cask, loader: loader) { showFullSpecimen() }
                        .padding(.top, SpecimenGap.height)
                }
                if let description = cask.description {
                    anchor(.about)
                    SpecimenSection("About") {
                        CaskDescription(markdown: description, designers: cask.descriptionBy ?? [])
                    }
                }
                // Every cask in the catalog has a license; build-catalog.py skips those without one.
                anchor(.license)
                VStack(alignment: .leading, spacing: 8) {
                    Divider()
                    DisclosureGroup("License") {
                        LicenseText(token: cask.token)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, 8)
                    }
                }
            }
            .padding()
            .coordinateSpace(.named(PageGeometry.space))
        }
        .scrollPosition($position)
        .onScrollGeometryChange(for: PageGeometry.Scroll.self) { scroll in
            PageGeometry.Scroll(offset: scroll.contentOffset.y, top: scroll.contentInsets.top,
                                end: scroll.contentSize.height + scroll.contentInsets.bottom
                                    - scroll.containerSize.height + scroll.contentInsets.top)
        } action: { _, scroll in
            geometry.scroll = scroll
            markCurrentSection()
        }
        // Scrolling by hand ends the index's mark on the section jumped to.
        .onScrollPhaseChange { _, phase in
            if phase == .interacting {
                geometry.jumpedTo = nil
                markCurrentSection()
            }
        }
    }

    /// Scrolls to the section's start, at once, or not at all if it's there already, as far as the page goes for
    /// one near the end. Not animated: the index is for getting about a long page quickly. The index marks the
    /// section until the page is scrolled by hand, not whatever passes under its line on the way, nor an earlier
    /// section for one near the end, which can't come up to the top.
    private func jump(to section: PageSection, with proxy: ScrollViewProxy) {
        geometry.jumpedTo = section
        if currentSection != section {
            currentSection = section
        }
        switch geometry.target(for: section) {
        case .there:
            break
        case .offset(let target):
            position.scrollTo(y: target)
        case .unknown:
            // Not measured yet: the page lays it out where it is, so it can find it.
            proxy.scrollTo(section, anchor: .top)
        }
    }

    private func markCurrentSection() {
        guard let current = geometry.current(in: sections), current != currentSection else {
            return
        }
        currentSection = current
    }

    /// Where a section starts, for the index to scroll to and to tell which section is in view, which it records in
    /// `geometry`, with the gaps between sections either side of it.
    private func anchor(_ section: PageSection) -> some View {
        Color.clear
            .frame(height: 0)
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(PageGeometry.space)).minY } action: { start in
                geometry.starts[section] = start
                markCurrentSection()
            }
            .padding(.vertical, SpecimenGap.height)
            .id(section)
    }

    /// The sections this page has, in order, for the index beside it.
    private var sections: [PageSection] {
        var sections: [PageSection] = catalog.nerdVersions[cask.token] == nil ? [] : [.nerdFont]
        if let specimen {
            sections += hasTypefaces ? [.typefaces, .styles] : [.styles]
            if specimen.hasFeatures {
                sections.append(.features)
            }
            if specimen.hasSetting {
                sections.append(.setting)
            }
            sections.append(.characters)
            if specimen.hasLanguages {
                sections.append(.languages)
            }
        }
        if cask.description != nil {
            sections.append(.about)
        }
        return sections + [.license]
    }

    /// Casks this size or smaller, nineteen in twenty, download their full specimen as their page opens.
    static let unaskedSpecimenLimit: Int64 = 10_000_000

    /// Whether the full specimen loads as the page opens: an installed cask's, whose fonts are on the device
    /// already, or a small one's, unless Low Data Mode is on. A bigger one's waits for the actions row's button,
    /// which says how much it downloads. Not before the installer knows what's installed: a page put back at launch
    /// otherwise downloaded fonts that were on the device.
    private var loadsSpecimenUnasked: Bool {
        guard installer.hasScanned else { return false }
        let status = installer.status(of: cask)
        return status.isInstalled || cask.isBundled && status != .builtIn && cask.bytes <= Self.unaskedSpecimenLimit
            && LowDataMode.shared.isOn == false
    }

    /// Whether the actions row offers the full specimen: for a cask this build carries, until it's loading.
    private var canShowFullSpecimen: Bool {
        cask.isBundled && loader == nil && installer.status(of: cask) != .builtIn
    }

    private var fullSpecimenAction: (() -> Void)? {
        guard canShowFullSpecimen else { return nil }
        return { showFullSpecimen() }
    }

    private func showFullSpecimen() {
        announcesSpecimen = true
        loadSpecimen()
    }

    private var sample: String { cask.sample ?? catalog.sampleText }

    private var loaded: TryOutLoader.Loaded? {
        guard case .loaded(let loaded) = loader?.phase else { return nil }
        return loaded
    }

    /// The full specimen, of the typeface picked where the cask has several.
    private var specimen: Specimen? { loaded?.typeface(named: typeface).specimen }

    private var hasTypefaces: Bool { (loaded?.typefaces.count ?? 0) > 1 }

    /// Whether Try It Out can open: as for its button, a cask this build carries or that's installed, and not one iOS
    /// has built in.
    private var canTryOut: Bool {
        let status = installer.status(of: cask)
        return (cask.isBundled || status.isInstalled) && status != .builtIn
    }

    /// Opens Try It Out at the page's sample size, starting the download the page's specimen shares if it hasn't.
    private func openTryOut(_ start: TryOutStart) {
        if loader == nil {
            loadSpecimen()
        }
        var start = start
        start.size = start.size ?? size.wrappedValue
        start.typeface = typeface
        tryOut = start
    }
}

private extension CaskDetailView {
    func loadSpecimen() {
        let installed = installer.status(of: cask).isInstalled
        let loader = TryOutLoader(installed: installed)
        self.loader = loader
        Task { await loader.load(cask, installed: installed, sample: sample) }
    }

    /// Reads the installed fonts again after an update, which can bring new styles. The page keeps the old specimen
    /// until the new one is ready, so it doesn't collapse and lose its place.
    func refreshSpecimen() {
        specimenIsStale = false
        let fresh = TryOutLoader(installed: true)
        Task {
            await fresh.load(cask, installed: true, sample: sample)
            if fresh.isLoaded {
                loader = fresh
            }
        }
    }
}

/// A detail page's facts: label and value side by side, or the value under its label at accessibility sizes,
/// where side by side hyphenated "Download" and wrapped a list of designers a word to a line.
struct DetailRowStyle: LabeledContentStyle {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    func makeBody(configuration: Configuration) -> some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 2) {
                configuration.label
                configuration.content
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        } else {
            LabeledContent(configuration)
        }
    }
}

extension LabeledContentStyle where Self == DetailRowStyle {
    static var detailRow: DetailRowStyle { DetailRowStyle() }
}

/// Google Fonts' description, which comes as paragraphs of Markdown with links. Often the designer's
/// own words, in the first person, so it reads as a quote attributed to them.
private struct CaskDescription: View {
    let markdown: String
    let designers: [String]

    var body: some View {
        // Inline-only parsing keeps the blank lines between paragraphs, which full parsing would merge.
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        VStack(alignment: .leading, spacing: 10) {
            Text((try? AttributedString(markdown: markdown, options: options)) ?? AttributedString(markdown))
                .font(.callout)
                .textSelection(.enabled)
            if !designers.isEmpty {
                Text("— \(designers.formatted(.list(type: .and))), on Google Fonts")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.leading, 14)
        .overlay(alignment: .leading) {
            Capsule()
                .fill(.tint.opacity(0.6))
                .frame(width: 3)
        }
        .accessibilityElement(children: .combine)
    }
}
