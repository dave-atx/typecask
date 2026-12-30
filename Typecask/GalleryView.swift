import SwiftUI

/// The gallery. On iPad the collections live in a sidebar, as in Font Book; where the layout is
/// compact they move into a toolbar menu so the fonts themselves stay the root view.
struct GalleryView: View {
    @Bindable var model: GalleryModel
    @Environment(FontInstaller.self) private var installer
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        // Both branches read the same model, so switching between them — rotating, resizing a Split View
        // — keeps the search text, the collection and the view mode.
        Group {
            NavigationSplitView {
                CollectionSidebar(model: model, isCompact: horizontalSizeClass == .compact)
            } detail: {
                NavigationStack(path: $model.path) {
                    Group {
                        switch model.root {
                        case .start: StartHereView(model: model)
                        case .collection: GalleryBrowser(model: model, showsCollectionMenu: false)
                        case .makers(let kind): MakerIndex(model: model, kind: kind)
                        case .shortlist: ShortlistView(model: model)
                        case .myFonts: MyFontsView()
                        }
                    }
                    .galleryDestinations(model: model)
                    // After the split view has reset the stack for a new root, so pages a link opened stay.
                    .task(id: model.root) { model.pushPendingPages() }
                }
            }
        }
        .onChange(of: installer.installed, initial: true) { _, installed in
            model.installed = installed
        }
    }
}

private struct GalleryBrowser: View {
    @Bindable var model: GalleryModel
    let showsCollectionMenu: Bool
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        ScrollView {
            if model.visibleItems.isEmpty {
                if model.searchText.isEmpty {
                    ContentUnavailableView("No Fonts", systemImage: model.collection.symbol,
                                           description: Text(emptyDescription))
                        .padding(.top, 60)
                } else {
                    ContentUnavailableView.search(text: model.searchText)
                        .padding(.top, 60)
                }
            } else {
                if model.viewMode == .grid {
                    GalleryGrid(items: model.visibleItems, catalog: model.catalog, summary: model.collection.summary)
                } else {
                    GallerySampleList(items: model.visibleItems, catalog: model.catalog,
                                      summary: model.collection.summary)
                }
            }
        }
        .safeAreaBar(edge: .top) {
            // On iPad they're in the sidebar.
            if horizontalSizeClass == .compact, let style = model.collection.designStyle,
               let finer = model.finerStyles[style] {
                FinerStyleChips(model: model, style: style, finer: finer)
            }
        }
        .navigationTitle(Text(model.collection.name))
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $model.searchText, isPresented: $model.isSearchPresented, prompt: Text("Search Fonts"))
        .toolbar {
            if showsCollectionMenu {
                ToolbarItem(placement: .topBarLeading) {
                    CollectionMenu(model: model)
                }
            }
            ToolbarItem(placement: .primaryAction) {
                SortMenu(model: model)
            }
            ToolbarItem(placement: .primaryAction) {
                ScriptMenu(model: model)
            }
            ToolbarItem(placement: .primaryAction) {
                ViewModePicker(model: model)
            }
            .visibilityPriority(.high)
            // Only for a collection the site has a page for: Installed, say, is yours alone.
            if let url = SiteLink.collection(model.collection) {
                ToolbarItem(placement: .primaryAction) {
                    PageShareLink(url: url, title: String(localized: model.collection.name))
                }
            }
        }
    }

    private var emptyDescription: LocalizedStringKey {
        if !model.selectedScripts.isEmpty {
            "No fonts in this collection cover the selected writing systems."
        } else if model.collection == .installed {
            "Fonts you install appear here."
        } else {
            "Nothing in this collection."
        }
    }
}

extension View {
    /// The pages the gallery's stack pushes, whichever root it starts from. A font's page is identified by its font:
    /// a link or shortcut that swaps the page for another font's, at the same place in the stack, otherwise kept its
    /// state, so the new page showed the old one's specimen.
    func galleryDestinations(model: GalleryModel) -> some View {
        navigationDestination(for: GalleryPage.self) { page in
            switch page {
            case .article(let article):
                ArticleView(article: article, model: model)
            case .item(.cask(let cask)):
                CaskDetailView(cask: cask, catalog: model.catalog)
                    .id(cask.token)
            case .item(.apple(let family)):
                AppleFontDetailView(family: family, sampleText: model.catalog.sampleText)
                    .id(family.id)
            case .maker(let maker):
                MakerPage(maker: maker, model: model)
            case .personal(let id):
                PersonalFontPage(id: id)
                    .id(id)
            case .sharedShortlist(let tokens):
                ShortlistView(model: model, shared: tokens)
                    .id(tokens)
            }
        }
    }
}

/// Grid or samples. Two buttons drawn as a segmented control, rather than the segmented picker itself, whose glass
/// flashed dark for a frame or two, as if pressed, when a page over the gallery was popped.
private struct ViewModePicker: View {
    let model: GalleryModel

    var body: some View {
        HStack(spacing: 0) {
            button("Grid", systemImage: "square.grid.2x2", mode: .grid)
            button("Sample", systemImage: "text.alignleft", mode: .sample)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("View"))
        .accessibilityIdentifier("viewMode")
    }

    private func button(_ title: LocalizedStringKey, systemImage: String, mode: GalleryModel.ViewMode) -> some View {
        Button { model.viewMode = mode } label: {
            Label(title, systemImage: systemImage)
                .labelStyle(.iconOnly)
                .font(.footnote)
                .frame(minWidth: 38, minHeight: 36)
                .background(.fill.tertiary.opacity(model.viewMode == mode ? 1 : 0), in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(model.viewMode == mode ? .isSelected : [])
    }
}

private struct SortMenu: View {
    @Bindable var model: GalleryModel

    var body: some View {
        Menu {
            Picker("Sort By", selection: $model.sortOrder) {
                ForEach(GalleryModel.SortOrder.allCases, id: \.self) { order in
                    Text(order.title).tag(order)
                }
            }
        } label: {
            // The button looks the same whatever the order, as Apple's do, with the order checked in the menu.
            // VoiceOver says it without opening the menu, "Sort By, Trending", from the label: a toolbar drops
            // an accessibility value. Voice Control still answers to "Sort By".
            Label("Sort By", systemImage: "arrow.up.arrow.down")
                .accessibilityLabel(Text("Sort By, \(model.sortOrder.title)"))
                .accessibilityInputLabels([Text("Sort By"), Text("Sort")])
        }
        .accessibilityIdentifier("sortOrder")
    }
}

/// Filters the gallery to fonts covering any of the scripts picked. It stays open as scripts are toggled,
/// so several can be picked at once.
private struct ScriptMenu: View {
    @Bindable var model: GalleryModel

    var body: some View {
        Menu {
            if !model.selectedScripts.isEmpty {
                Button("Any Writing System", systemImage: "xmark.circle") {
                    model.selectedScripts = []
                }
            }
            Section("Writing Systems") {
                ForEach(model.scripts) { script in
                    toggle(script)
                }
            }
            if !model.moreScripts.isEmpty {
                Menu("More Writing Systems") {
                    ForEach(model.moreScripts) { script in
                        toggle(script)
                    }
                }
            }
        } label: {
            Label("Writing System", systemImage: model.selectedScripts.isEmpty
                ? "line.3.horizontal.decrease.circle"
                : "line.3.horizontal.decrease.circle.fill")
        }
        .menuActionDismissBehavior(.disabled)
        .accessibilityIdentifier("scripts")
    }

    private func toggle(_ script: GalleryModel.Script) -> some View {
        Toggle(isOn: Binding {
            model.selectedScripts.contains(script.code)
        } set: { isOn in
            if isOn {
                model.selectedScripts.insert(script.code)
            } else {
                model.selectedScripts.remove(script.code)
            }
        }) {
            Text(script.name)
            Text("^[\(script.count) font](inflect: true)")
        }
    }
}

/// The compact-width stand-in for the sidebar.
private struct CollectionMenu: View {
    @Bindable var model: GalleryModel

    var body: some View {
        Menu {
            Picker("Collection", selection: $model.collection) {
                Text(FontCollection.allFonts.name).tag(FontCollection.allFonts)
                Text(FontCollection.installed.name).tag(FontCollection.installed)
                Section("Design Style") {
                    ForEach(model.styles, id: \.self) { style in
                        Text(style.name).tag(FontCollection.style(style))
                    }
                }
                Section("Collections") {
                    Text(FontCollection.nerdFonts.name).tag(FontCollection.nerdFonts)
                    Text(FontCollection.ligatures.name).tag(FontCollection.ligatures)
                    Text(FontCollection.legibility.name).tag(FontCollection.legibility)
                    Text(FontCollection.symbols.name).tag(FontCollection.symbols)
                    Text(FontCollection.appleFonts.name).tag(FontCollection.appleFonts)
                }
                if !model.holidays.isEmpty {
                    Section("Holidays") {
                        ForEach(model.holidays, id: \.self) { holiday in
                            Text(holiday.name).tag(FontCollection.holiday(holiday))
                        }
                    }
                }
            }
        } label: {
            Label("Collection", systemImage: model.collection == .allFonts
                ? "line.3.horizontal.decrease.circle"
                : "line.3.horizontal.decrease.circle.fill")
        }
        .accessibilityIdentifier("designStyle")
    }
}
#Preview {
    GalleryView(model: GalleryModel(catalog: .bundled))
        .environment(FontInstaller())
        .environment(PersonalFonts())
}

#Preview("AX5") {
    GalleryView(model: GalleryModel(catalog: .bundled))
        .environment(FontInstaller())
        .environment(PersonalFonts())
        .dynamicTypeSize(.accessibility5)
}

/// The gallery filtered to fonts for Arabic or Hebrew, with the script menu's button filled.
#Preview("Script Filter") {
    let model = GalleryModel(catalog: .bundled)
    model.selectedScripts = ["Arab", "Hebr"]
    return NavigationStack {
        GalleryBrowser(model: model, showsCollectionMenu: false)
            .galleryDestinations(model: model)
    }
    .environment(FontInstaller())
        .environment(PersonalFonts())
}
