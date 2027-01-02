import SwiftUI

/// The shortlist: its fonts one under another, all in the same words at the same size, to choose between them. Or
/// someone else's, from a link, which leaves your own alone until it's saved, as on the site.
struct ShortlistView: View {
    let model: GalleryModel
    /// The fonts of someone else's list, by token, or nil for your own.
    var shared: [Cask.ID]?
    @Environment(FontInstaller.self) private var installer
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var fonts = CompareFonts()
    @State private var confirmsInstall = false
    @State private var confirmsRemoval = false
    @FocusState private var isTyping: Bool

    var body: some View {
        let casks = model.catalog.casks(shared ?? model.shortlist.tokens)
        List {
            if shared != nil {
                banner(casks)
                    .listRowInsets(.horizontal, 20)
            }
            ForEach(casks) { cask in
                NavigationLink(value: GalleryPage.item(.cask(cask))) {
                    CompareRow(cask: cask, catalog: model.catalog, fonts: fonts, text: sample.text, size: shownSize)
                }
                .caskActions(cask, nerdVersion: model.catalog.nerdVersions[cask.token])
                // Beside the sidebar on iPad, a plain list's rows otherwise start at the very edge of the column.
                .listRowInsets(.horizontal, 20)
                .accessibilityIdentifier("shortlist.\(cask.token)")
            }
            .onDelete { offsets in
                model.shortlist.remove(offsets.map { casks[$0].token })
            }
            .onMove { source, destination in
                var moved = casks
                moved.move(fromOffsets: source, toOffset: destination)
                model.shortlist.reorder(moved.map(\.token))
            }
            // Someone else's list is only looked at.
            .deleteDisabled(shared != nil)
            .moveDisabled(shared != nil)
        }
        .listStyle(.plain)
        .scrollDismissesKeyboard(.interactively)
        .overlay {
            if casks.isEmpty {
                ContentUnavailableView {
                    Label("No Fonts Yet", systemImage: "heart")
                } description: {
                    Text("Tap the heart on any font to add it here, then compare them all in your own words.")
                }
            }
        }
        .safeAreaBar(edge: .bottom) {
            if !casks.isEmpty {
                controls
            }
        }
        .navigationTitle(shared == nil ? Text(Shortlist.title) : Text("Shared Shortlist"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar(casks) }
    }

    /// The words and size, kept with the list: another page in the sidebar takes this one's state with it.
    private var sample: CompareSample { model.shortlist.sample }

    private var shownSize: CGFloat { sample.size > 0 ? sample.size : sampleSize(horizontalSizeClass) }

    private func banner(_ casks: [Cask]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("^[\(casks.count) font](inflect: true) from a link. Save them to add them to your own shortlist.")
                .font(.callout)
                .foregroundStyle(Color(.captionText))
            Button {
                model.shortlist.add(casks.map(\.token))
                // Back to your own, which this page is over.
                model.show([], over: .shortlist)
            } label: {
                // Not a Label: a list draws its icon in the accent color, which on this button can't be seen, and in a
                // column as wide as the sidebar's.
                HStack(spacing: 6) {
                    Image(systemName: "heart")
                        .accessibilityHidden(true)
                    Text("Save to My Shortlist")
                }
            }
            .buttonStyle(.glassProminent)
            .accessibilityIdentifier("saveShortlist")
        }
        .padding(.vertical, 8)
        // Else it starts under the button's words.
        .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
    }

    private var controls: some View {
        @Bindable var sample = sample
        return VStack(spacing: 10) {
            HStack {
                TextField("Type something to compare", text: $sample.text)
                    .textFieldStyle(.plain)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .submitLabel(.done)
                    .focused($isTyping)
                    .accessibilityIdentifier("compareText")
                if !sample.text.isEmpty {
                    Button("Clear", systemImage: "xmark.circle.fill") { sample.text = "" }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.plain)
                        .foregroundStyle(Color(.captionText))
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .glassEffect(in: .capsule)
            Slider(value: Binding { shownSize } set: { sample.size = $0 }, in: 14...96) {
                Text("Size")
            } minimumValueLabel: {
                Image(systemName: "textformat.size.smaller")
                    .accessibilityHidden(true)
            } maximumValueLabel: {
                Image(systemName: "textformat.size.larger")
                    .accessibilityHidden(true)
            }
            .accessibilityValue(Text("\(Int(shownSize)) points"))
            .accessibilityIdentifier("compareSize")
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
    }

    @ToolbarContentBuilder private func toolbar(_ casks: [Cask]) -> some ToolbarContent {
        if !casks.isEmpty {
            ToolbarItem(placement: .primaryAction) {
                PageShareLink(url: Shortlist.link(to: casks), title: String(localized: Shortlist.title))
            }
            ToolbarItem(placement: .primaryAction) {
                menu(casks)
            }
            if shared == nil {
                ToolbarItem(placement: .primaryAction) {
                    EditButton()
                }
            }
        }
    }

    private func menu(_ casks: [Cask]) -> some View {
        let waiting = casks.filter { $0.isBundled && installer.status(of: $0) == .available }
        let bytes = waiting.reduce(0) { $0 + $1.bytes }
        // A dialog's title is drawn as a plain string, which would show the inflection's markup.
        let question = AttributedString(localized: "Install ^[\(waiting.count) Font](inflect: true)?")
        return Menu("More", systemImage: "ellipsis") {
            Button("Install All", systemImage: "arrow.down.circle") { confirmsInstall = true }
                .disabled(!installer.hasScanned || waiting.isEmpty)
            if shared == nil {
                Button("Remove All", systemImage: "trash", role: .destructive) { confirmsRemoval = true }
            }
        }
        .accessibilityIdentifier("shortlistMenu")
        .confirmationDialog(String(question.characters), isPresented: $confirmsInstall, titleVisibility: .visible) {
            Button("Install All") { install(waiting) }
        } message: {
            Text("They download \(bytes, format: .byteCount(style: .file)) in all.")
        }
        .confirmationDialog("Remove All Fonts from Your Shortlist?", isPresented: $confirmsRemoval,
                            titleVisibility: .visible) {
            Button("Remove All", role: .destructive) { model.shortlist.removeAll() }
        } message: {
            Text("They come off it on your other devices too. Fonts you've installed stay installed.")
        }
    }

    /// One after another, each as its own Install button does it. iOS asks to allow the first and remembers.
    private func install(_ casks: [Cask]) {
        Task {
            for cask in casks {
                await installer.run(.install, on: cask)
            }
        }
    }
}

/// A font on the shortlist: its name, then the text in it. The preview draws the text while it has the characters;
/// after that the full font does, loaded unasked where a font's page would load it, or else when asked.
private struct CompareRow: View {
    let cask: Cask
    let catalog: Catalog
    let fonts: CompareFonts
    let text: String
    let size: CGFloat
    @Environment(FontInstaller.self) private var installer

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SampleRowHeader(title: cask.name, status: installer.cardStatus(of: cask, in: catalog)) {
                CaskCardDetail(cask: cask)
            }
            if words.isEmpty {
                CaskSpecimenText(cask: cask, catalog: catalog, size: size, lineLimit: 2)
            } else if !needsFullFont {
                line(PreviewFonts.font(cask.previewFile, size: size))
            } else {
                full
            }
        }
        .padding(.vertical, 6)
        .task(id: needsFullFont && installer.loadsUnasked(cask)) {
            if needsFullFont, installer.loadsUnasked(cask) {
                await load()
            }
        }
    }

    private var words: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var needsFullFont: Bool { !words.isEmpty && !PreviewFonts.covers(words, in: cask.previewFile) }

    @ViewBuilder private var full: some View {
        switch fonts.phases[cask.token] {
        case .loaded(let descriptor):
            line(Font(CTFontCreateWithFontDescriptor(descriptor, size, nil)))
        case .loading:
            ProgressView("Loading the full font…")
                .font(.callout)
        case .failed:
            note("The full font couldn't be loaded.", button: "Try Again")
        case nil:
            if cask.isBundled {
                note("Some of these characters need the full font.",
                     button: "Load \(cask.bytes.formatted(.byteCount(style: .file)))")
            } else {
                note("This build doesn't have the full font.", button: nil)
            }
        }
    }

    private func line(_ font: Font) -> some View {
        Text(words)
            .font(font)
            .showsOverhang(size)
            .accessibilityIdentifier("compareLine")
    }

    private func note(_ text: LocalizedStringKey, button: LocalizedStringKey?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(text)
                .font(.callout)
                .foregroundStyle(Color(.captionText))
            if let button {
                Button(button) { Task { await load() } }
                    .buttonStyle(.bordered)
            }
        }
    }

    private func load() async {
        await fonts.load(cask, installed: installer.status(of: cask).isInstalled)
    }
}

#Preview {
    let model = GalleryModel(catalog: .bundled)
    NavigationStack {
        ShortlistView(model: model, shared: ["font-inter", "font-lexend", "font-roboto-slab"])
            .galleryDestinations(model: model)
    }
    .environment(FontInstaller())
    .environment(model.shortlist)
}
