import SwiftUI

/// Font Book's collections: All Fonts and Installed, the design styles with their finer styles folded under them,
/// then Nerd Fonts, Ligatures, Legibility, Symbols and Apple's, and the holidays.
struct CollectionSidebar: View {
    @Bindable var model: GalleryModel
    /// Whether the sidebar is a page of its own, as on iPhone. From the window, since a split view's sidebar column
    /// is always compact.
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
        // A new list when iPhone Duo folds. The one from the inner display showed its page again as going back
        // deselected its row, so it took two swipes to reach the sidebar.
        .id(isCompact)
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

    /// The row picked: on iPad always the page beside the sidebar's, and on iPhone none once back at the sidebar.
    private var selection: Binding<GalleryModel.Root?> {
        Binding { isCompact ? model.selectedRoot : model.root } set: { model.selectedRoot = $0 }
    }

    /// A design style, with its finer styles folded under it where it has any. Rows of the list's own, not a
    /// `DisclosureGroup`, where a tap anywhere on the style unfolded it and nothing picked it.
    @ViewBuilder private func styleRow(_ style: DesignStyle) -> some View {
        let finer = model.finerStyles[style] ?? []
        if finer.isEmpty {
            row(.style(style))
        } else {
            HStack(spacing: 4) {
                label(.style(style))
                Spacer(minLength: 0)
                // Not a badge, which would go after the chevron.
                if !dynamicTypeSize.isAccessibilitySize {
                    Text(model.count(of: .style(style)), format: .number)
                        .foregroundStyle(.secondary)
                }
                foldButton(style)
            }
            .tag(GalleryModel.Root.collection(.style(style)))
            if unfolded.contains(style) {
                ForEach(finer, id: \.self) { finerStyle in
                    // An unseen icon, so the name stands in from the design style's at every text size.
                    Label {
                        Text(finerStyle.name)
                            .padding(.leading, 12)
                    } icon: {
                        Image(systemName: style.symbol)
                            .hidden()
                    }
                        .badge(dynamicTypeSize.isAccessibilitySize ? 0 : model.count(of: .finerStyle(finerStyle)))
                        .tag(GalleryModel.Root.collection(.finerStyle(finerStyle)))
                        .accessibilityIdentifier("finerStyle.\(finerStyle.rawValue)")
                }
            }
        }
    }

    /// Unfolds the style's finer styles and folds them away, without picking the style.
    private func foldButton(_ style: DesignStyle) -> some View {
        let isUnfolded = unfolded.contains(style)
        return Button {
            withAnimation {
                if isUnfolded { unfolded.remove(style) } else { unfolded.insert(style) }
            }
        } label: {
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .rotationEffect(.degrees(isUnfolded ? 90 : 0))
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        // Borderless, or a tap anywhere on the row presses it.
        .buttonStyle(.borderless)
        .foregroundStyle(.primary)
        // As wide to the finger as it should be, without making the row taller or the chevron stand in from the edge.
        .padding(.vertical, -12)
        .padding(.trailing, -16)
        .accessibilityLabel(isUnfolded
            ? Text("Hide \(Text(style.name)) Styles") : Text("Show \(Text(style.name)) Styles"))
        .accessibilityIdentifier("unfold.\(style.rawValue)")
    }

    private func label(_ collection: FontCollection) -> some View {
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
    }

    private func row(_ collection: FontCollection) -> some View {
        label(collection)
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
