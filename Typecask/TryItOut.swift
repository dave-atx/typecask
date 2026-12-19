import CoreText
import SwiftUI

/// What Try It Out types in: a cask's fonts, one of the families built into iOS, or one added from a file.
enum TryOutFonts {
    case cask(Cask)
    case apple(AppleFontFamily)
    case personal(PersonalFamily)

    var name: String {
        switch self {
        case .cask(let cask): cask.name
        case .apple(let family): family.name
        case .personal(let family): family.name
        }
    }
}

/// Opens the Try It Out editor. Opt-in, since the editor needs the cask's full fonts: an installed cask's are on
/// the device already, but anything else downloads its On-Demand Resources tag, as Install does. On a font's own
/// page it opens the page's editor, which zooms from the button and shares the page's fonts; a paired Nerd Font
/// version's button opens one of its own.
struct TryItOutButton: View {
    let cask: Cask
    @Environment(FontInstaller.self) private var installer
    @Environment(\.tryOut) private var opener
    @State private var isPresented = false
    @State private var loader = TryOutLoader()

    var body: some View {
        if let opener, opener.token == cask.token {
            button { opener.open(TryOutStart(source: "button")) }
                .matchedTransitionSource(id: "button", in: opener.namespace)
        } else {
            button { isPresented = true }
                .sheet(isPresented: $isPresented) {
                    TryItOutView(fonts: .cask(cask), loader: loader)
                        // A page on iPad, not a form sheet: an editor wants the room.
                        .presentationSizing(.page)
                }
        }
    }

    private func button(_ action: @escaping () -> Void) -> some View {
        Button("Try It Out", systemImage: "character.cursor.ibeam", action: action)
            .buttonStyle(.glass)
            .accessibilityHint(installer.status(of: cask).isInstalled
                ? Text("Type in this font.")
                : Text("Downloads \(cask.bytes.formatted(.byteCount(style: .file))) to type in this font."))
            .accessibilityIdentifier("tryItOut")
    }
}

/// An editor set in the cask's own fonts, which starts with what the face has to show off (see TryOutText): its
/// ligatures, its OpenType features, its icons or another script's letters. The style and size are always to hand,
/// and so is a chip for each feature, so a face's features are seen rather than found; alignment, line height and a
/// variable face's axes are under Adjust, a side panel on iPad and a half sheet on iPhone, with the text in view.
struct TryItOutView: View {
    let fonts: TryOutFonts
    /// The full fonts, shared with the font's page when opened from there, so they download once.
    let loader: TryOutLoader
    @Environment(FontInstaller.self) private var installer
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var text = ""
    /// What the text starts with: the line of the feature or the character the editor was opened from.
    private let insert: String?
    /// The typeface picked, by name, of a cask that has several; nil for the one it's previewed in.
    @State private var typeface: String?
    /// The style picked, by index into the specimen's; nil for its regular.
    @State private var style: Int?
    @State private var size: Double
    @State private var ligatures = true
    /// The style's axes moved away from its own values, by axis identifier.
    @State private var moved: [Int: Double] = [:]
    /// The OpenType features turned on, by tag.
    @State private var features: Set<String>
    @State private var alignment = TextAlignment.leading
    @State private var lineHeight = 1.0
    @State private var adjusting = false
    @State private var editing = false

    init(fonts: TryOutFonts, loader: TryOutLoader, start: TryOutStart? = nil) {
        self.fonts = fonts
        self.loader = loader
        insert = start?.insert ?? start?.feature?.sampleLine
        _typeface = State(initialValue: start?.typeface)
        _style = State(initialValue: start?.style)
        _size = State(initialValue: min(max(start?.size ?? 24, 10), 96))
        _features = State(initialValue: Set([start?.feature?.tag].compactMap { $0 }))
    }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle(fonts.name)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                    }
                    if case .loaded(let loaded) = loader.phase {
                        ToolbarItem(placement: .primaryAction) {
                            Button("Adjust", systemImage: "slider.horizontal.3") {
                                adjusting.toggle()
                                // The half sheet is for watching the text change, which the keyboard would cover.
                                if adjusting {
                                    editing = false
                                }
                            }
                                .accessibilityIdentifier("tryItOutAdjust")
                        }
                        ToolbarItem(placement: .secondaryAction) {
                            Button("Restore Sample Text", systemImage: "arrow.counterclockwise") {
                                text = loaded.typeface(named: typeface).text
                            }
                        }
                    }
                }
        }
        .task {
            switch fonts {
            case .cask(let cask):
                await loader.load(cask, installed: installer.status(of: cask).isInstalled,
                                  sample: cask.sample ?? Catalog.bundled.sampleText)
            case .apple(let family):
                await loader.load(family, sample: family.sample ?? Catalog.bundled.sampleText)
            case .personal(let family):
                await loader.load(family, sample: family.sample)
            }
        }
        .task(id: loader.isLoaded) {
            if case .loaded(let loaded) = loader.phase, text.isEmpty {
                let sample = loaded.typeface(named: typeface).text
                text = insert.map { $0 + "\n\n" + sample } ?? sample
                // Beside the text where there's room for it, as Pages and Keynote keep theirs.
                adjusting = sizeClass == .regular
            }
        }
    }

    @ViewBuilder private var content: some View {
        switch loader.phase {
        case .loading:
            VStack(spacing: 12) {
                if case .cask(let cask) = fonts, !installer.status(of: cask).isInstalled {
                    ProgressView("Downloading \(cask.bytes.formatted(.byteCount(style: .file)))…",
                                 value: loader.progress)
                        .frame(maxWidth: 280)
                } else {
                    ProgressView("Loading…")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed(let message):
            ContentUnavailableView {
                Label("Couldn't Load the Fonts", systemImage: "exclamationmark.triangle")
            } description: {
                Text(message)
            }
        case .loaded(let loaded):
            HStack(spacing: 0) {
                editor(loaded)
                if adjusting, besideText {
                    Divider()
                    adjustments(loaded.typeface(named: typeface).specimen)
                        .frame(width: 320)
                }
            }
            // A sheet everywhere else, which in landscape on iPhone would cover the text it changes.
            .inspector(isPresented: Binding { adjusting && !besideText } set: { isPresented in
                // Not closed by turning to landscape, where the panel moves beside the text.
                if !besideText {
                    adjusting = isPresented
                }
            }) {
                adjustments(loaded.typeface(named: typeface).specimen)
                    // Never taller than half: a face with more axes than fit, like Shantell Sans's four, scrolls
                    // them in the half sheet rather than growing it over the text they change.
                    .presentationDetents([.medium])
                    .presentationContentInteraction(.scrolls)
                    // The text stays editable above the half sheet, to watch it change.
                    .presentationBackgroundInteraction(.enabled(upThrough: .medium))
            }
        }
    }

    /// Whether Adjust is a column beside the text that this view lays out itself: on iPhone in landscape, where a
    /// half sheet would be the whole height of the screen. On iPad the inspector is a column of its own.
    private var besideText: Bool {
        verticalSizeClass == .compact && sizeClass != .regular
    }

    private func editor(_ loaded: TryOutLoader.Loaded) -> some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                let current = loaded.typeface(named: typeface)
                if loaded.typefaces.count > 1 {
                    typefacePicker(loaded)
                        .padding(.horizontal)
                }
                styleAndSize(current.specimen)
                    .padding(.horizontal)
                chips(current)
            }
            .padding(.vertical, 10)
            Divider()
            TryOutEditor(text: $text, font: font(loaded), lineSpacing: size * (lineHeight - 1),
                         alignment: alignment, isEditing: $editing)
                // On iPhone, typing closes the half sheet, which would sit behind the keyboard; on iPad the
                // panel is beside the text, and stays.
                .onChange(of: editing) { _, editing in
                    if editing, sizeClass != .regular {
                        adjusting = false
                    }
                }
        }
    }

    private func styleAndSize(_ specimen: Specimen) -> some View {
        HStack(spacing: 16) {
            if specimen.styles.count > 1 {
                Picker("Style", selection: Binding { style ?? specimen.regular } set: { style = $0; moved = [:] }) {
                    ForEach(specimen.styles) { style in
                        Text(style.name).tag(style.id)
                    }
                }
                .pickerStyle(.menu)
                .fixedSize()
                .accessibilityIdentifier("tryItOutStyle")
            }
            Slider(value: $size, in: 10...96) {
                Text("Size")
            } minimumValueLabel: {
                Image(systemName: "textformat.size.smaller")
                    .accessibilityHidden(true)
            } maximumValueLabel: {
                Image(systemName: "textformat.size.larger")
                    .accessibilityHidden(true)
            }
            .accessibilityValue(Text("\(Int(size)) points"))
        }
    }

    /// Ligatures and each feature as a chip, in a row that scrolls sideways, so they're in sight however many.
    @ViewBuilder private func chips(_ typeface: Typeface) -> some View {
        if typeface.hasLigatures || !typeface.specimen.features.isEmpty {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    if typeface.hasLigatures {
                        chip("Ligatures", isOn: $ligatures)
                            .accessibilityIdentifier("tryItOutLigatures")
                    }
                    ForEach(typeface.specimen.features) { feature in
                        chip(feature.name, isOn: Binding { features.contains(feature.tag) } set: { isOn in
                            if isOn { features.insert(feature.tag) } else { features.remove(feature.tag) }
                        })
                        .accessibilityIdentifier("tryItOutFeature.\(feature.tag)")
                    }
                }
                .padding(.horizontal)
            }
            .scrollIndicators(.hidden)
        }
    }

    /// A feature's switch as a chip: clear glass when off, filled with the tint and checked when on, so it reads at
    /// a glance and not by color alone. Still a toggle to VoiceOver, which reads its state.
    @ViewBuilder private func chip(_ title: String, isOn: Binding<Bool>) -> some View {
        let toggle = Toggle(isOn: isOn) {
            if isOn.wrappedValue {
                Label(title, systemImage: "checkmark")
            } else {
                Text(title)
            }
        }
        .toggleStyle(.button)
        .buttonBorderShape(.capsule)
        .controlSize(.small)
        if isOn.wrappedValue {
            toggle.buttonStyle(.glassProminent)
        } else {
            // In the text color: the tint's blue on clear glass is about 4:1, short of the 4.5:1 text needs.
            toggle.buttonStyle(.glass)
                .tint(.primary)
        }
    }

    private func adjustments(_ specimen: Specimen) -> some View {
        let current = specimen.styles[style ?? specimen.regular]
        return Form {
            Section {
                Picker("Alignment", selection: $alignment) {
                    Label("Left", systemImage: "text.alignleft").tag(TextAlignment.leading)
                    Label("Center", systemImage: "text.aligncenter").tag(TextAlignment.center)
                    Label("Right", systemImage: "text.alignright").tag(TextAlignment.trailing)
                }
                .pickerStyle(.segmented)
                .labelStyle(.iconOnly)
            }
            Section {
                slider("Line Height") {
                    Slider(value: $lineHeight, in: 1...2)
                        .accessibilityValue(Text(lineHeight, format: .number.precision(.fractionLength(1))))
                }
            }
            if !current.face.axes.isEmpty {
                // Width, Weight and the rest name themselves; a header on the glass sheet was too faint to read.
                Section {
                    ForEach(current.face.axes) { axis in
                        let value = Binding { moved[axis.id] ?? current.variation[axis.id] ?? axis.defaultValue } set: {
                            moved[axis.id] = $0
                        }
                        slider(LocalizedStringKey(axis.name)) {
                            Slider(value: value, in: axis.range)
                                .accessibilityValue(Text(value.wrappedValue,
                                                         format: .number.precision(.fractionLength(0))))
                        }
                    }
                }
            }
        }
    }

    /// A slider with its name above it, as Settings sets Brightness: beside it, in a Form row, the slider squeezed the
    /// name to "Line Hei…", and at accessibility sizes there was no room for it at all.
    private func slider(_ label: LocalizedStringKey, @ViewBuilder slider: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .fixedSize(horizontal: false, vertical: true)
                // The slider carries the name instead, which VoiceOver otherwise reads as a separate element.
                .accessibilityHidden(true)
            slider()
                .accessibilityLabel(Text(label))
        }
    }

    /// The picked style at the size picked, its axes where they've been moved, its features on and its ligatures off
    /// as asked.
    private func font(_ loaded: TryOutLoader.Loaded) -> CTFont {
        let specimen = loaded.typeface(named: typeface).specimen
        let descriptor = specimen.styles[style ?? specimen.regular].descriptor(moving: moved)
        let font = CTFontCreateWithFontDescriptor(descriptor, size, nil)
        return SpecimenFeature.font(font, features: features, ligatures: ligatures)
    }
}

private extension TryItOutView {
    func typefacePicker(_ loaded: TryOutLoader.Loaded) -> some View {
        let current = loaded.typeface(named: typeface)
        return Picker("Typeface", selection: Binding { current.name } set: { name in
            change(from: current, to: loaded.typeface(named: name))
        }) {
            ForEach(loaded.typefaces) { typeface in
                Text(typeface.name).tag(typeface.name)
            }
        }
        .pickerStyle(.menu)
        .fixedSize()
        .accessibilityIdentifier("tryItOutTypeface")
    }

    /// Switches typeface, keeping what the new one has too, so the two can be compared: the style by name, the axes
    /// moved and the features on. Text that's been edited stays.
    func change(from old: Typeface, to new: Typeface) {
        if let picked = style {
            style = new.specimen.styles.firstIndex { $0.name == old.specimen.styles[picked].name }
        }
        let axes = new.specimen.styles[style ?? new.specimen.regular].face.axes.map(\.id)
        moved = moved.filter { axes.contains($0.key) }
        features.formIntersection(new.specimen.features.map(\.tag))
        if text == old.text {
            text = new.text
        }
        typeface = new.name
    }
}
