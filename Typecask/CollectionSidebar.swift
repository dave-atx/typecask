import SwiftUI

/// Font Book's collections: All Fonts and Installed, the design styles with their finer styles folded under them,
/// then Nerd Fonts, Ligatures, Legibility, Symbols and Apple's, and the holidays.
struct CollectionSidebar: View {
    @Bindable var model: GalleryModel
    /// Whether the sidebar is a page of its own, as on iPhone, which lists only the design styles: each one's page
    /// has its finer styles as chips. From the window, since a split view's sidebar column is always compact.
    let isCompact: Bool
    /// The design styles unfolded.
    @State private var unfolded: Set<DesignStyle> = []
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(PersonalFonts.self) private var personalFonts

    var body: some View {
        List(selection: selection) {
            if !model.articles.isEmpty {
                Label("Start Here", systemImage: "sparkles")
                    .tag(GalleryModel.Root.start)
                    .accessibilityIdentifier("startHere")
            }
            row(.allFonts)
            row(.installed)
            Label {
                Text(Shortlist.title)
            } icon: {
                Image(systemName: Shortlist.symbol)
            }
            .badge(dynamicTypeSize.isAccessibilitySize ? 0 : model.catalog.casks(model.shortlist.tokens).count)
            .tag(GalleryModel.Root.shortlist)
            .accessibilityIdentifier("shortlist")
            Label {
                Text(PersonalFonts.title)
            } icon: {
                Image(systemName: PersonalFonts.symbol)
            }
            .badge(dynamicTypeSize.isAccessibilitySize ? 0 : personalFonts.families.count)
            .tag(GalleryModel.Root.myFonts)
            .accessibilityIdentifier("myFonts")
            Section("Design Style") {
                ForEach(model.styles, id: \.self) { style in
                    styleRow(style)
                }
            }
            Section("Collections") {
                row(.nerdFonts)
                row(.ligatures)
                row(.legibility)
                row(.symbols)
                row(.appleFonts)
            }
            if !model.holidays.isEmpty {
                Section("Holidays") {
                    ForEach(model.holidays, id: \.self) { holiday in
                        row(.holiday(holiday))
                    }
                }
            }
            Section("Made By") {
                ForEach(Maker.Kind.allCases, id: \.self) { kind in
                    if !model.makers(kind).isEmpty {
                        Label {
                            Text(kind.title)
                        } icon: {
                            Image(systemName: kind.symbol)
                        }
                        .badge(dynamicTypeSize.isAccessibilitySize ? 0 : model.makers(kind).count)
                        .tag(GalleryModel.Root.makers(kind))
                        .accessibilityIdentifier("makers-\(kind.rawValue)")
                    }
                }
            }
        }
        .accessibilityIdentifier("sidebar")
        .navigationTitle("Typecask")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("About Typecask", systemImage: "info.circle") {
                    model.showsAbout = true
                }
                .accessibilityIdentifier("about")
            }
        }
        .sheet(isPresented: $model.showsAbout) {
            AboutView(catalog: model.catalog)
        }
        .onChange(of: model.root, initial: true) { _, root in
            // A finer style showing, as one put back at launch is, has its row in sight.
            if case .collection(.finerStyle(let style)) = root {
                unfolded.insert(style.parent)
            }
        }
    }

    /// The row picked. On iPhone a finer style, which has no row there, picks its design style's.
    private var selection: Binding<GalleryModel.Root?> {
        guard isCompact, case .collection(.finerStyle(let style)) = model.root else { return $model.selectedRoot }
        return Binding { .collection(.style(style.parent)) } set: { model.selectedRoot = $0 }
    }

    /// A design style, with its finer styles folded under it where it has any.
    @ViewBuilder private func styleRow(_ style: DesignStyle) -> some View {
        let finer = model.finerStyles[style] ?? []
        if isCompact || finer.isEmpty {
            row(.style(style))
        } else {
            DisclosureGroup(isExpanded: Binding {
                unfolded.contains(style)
            } set: { isUnfolded in
                if isUnfolded { unfolded.insert(style) } else { unfolded.remove(style) }
            }) {
                ForEach(finer, id: \.self) { finerStyle in
                    Text(finerStyle.name)
                        .badge(dynamicTypeSize.isAccessibilitySize ? 0 : model.count(of: .finerStyle(finerStyle)))
                        .tag(GalleryModel.Root.collection(.finerStyle(finerStyle)))
                        .accessibilityIdentifier("finerStyle.\(finerStyle.rawValue)")
                }
            } label: {
                row(.style(style))
            }
        }
    }

    private func row(_ collection: FontCollection) -> some View {
        Label {
            Text(collection.name)
        } icon: {
            if collection == .style(.serif) {
                // Serif's symbol, "Abc", is half again as wide as the others and overruns the icon column
                // at accessibility sizes. Sans Serif's "Aa" set in New York pairs with it and fits.
                Text(verbatim: "Aa")
                    .fontDesign(.serif)
                    .accessibilityHidden(true)
            } else {
                Image(systemName: collection.symbol)
            }
        }
        // No count at accessibility sizes: in the sidebar's fixed width, it broke "All Fonts" into "A", "ll",
        // "Font" and "s".
        .badge(dynamicTypeSize.isAccessibilitySize ? 0 : model.count(of: collection))
        .tag(GalleryModel.Root.collection(collection))
    }
}

/// The sidebar slid over the gallery on iPhone Duo's exterior display in portrait, at AX1.
#Preview("Sidebar, AX1", traits: .fixedLayout(width: 340, height: 1000)) {
    NavigationStack {
        CollectionSidebar(model: GalleryModel(catalog: .bundled), isCompact: false)
            .listStyle(.sidebar)
    }
    .environment(PersonalFonts())
    .dynamicTypeSize(.accessibility1)
}
