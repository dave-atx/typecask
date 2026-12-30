import CoreText
import SwiftUI

/// The typefaces of a cask that has several, each named in itself, which switch the rest of the page between them.
struct SpecimenTypefaces: View {
    let typefaces: [Typeface]
    let selected: Typeface
    let select: (Typeface) -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .title) private var size: CGFloat = 28

    var body: some View {
        SpecimenSection("Typefaces", detail: Text("\(typefaces.count) typefaces"), identifier: "section.typefaces") {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(typefaces) { typeface in
                    let isSelected = typeface.id == selected.id
                    Button { select(typeface) } label: {
                        HStack {
                            Text(typeface.name)
                                .font(font(typeface))
                                .showsOverhang(size)
                                .multilineTextAlignment(.leading)
                                // A line each, shrunk to fit, but at the sizes where that cut names off, wrapped.
                                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                                .minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 1 : 0.5)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 8)
                            Image(systemName: "checkmark")
                                .font(.body.weight(.semibold))
                                .foregroundStyle(.tint)
                                .opacity(isSelected ? 1 : 0)
                                .accessibilityHidden(true)
                        }
                        .frame(minHeight: 44)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(verbatim: typeface.name))
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                    .accessibilityHint(Text("Shows this typeface on the page."))
                    .accessibilityIdentifier("typeface.\(typeface.name)")
                }
            }
        }
    }

    private func font(_ typeface: Typeface) -> Font {
        let specimen = typeface.specimen
        guard TryOutText.draws(typeface.name, specimen.covered) else { return .title }
        return Font(CTFontCreateWithFontDescriptor(specimen.styles[specimen.regular].descriptor, size, nil))
    }
}

/// Each style the cask has, its name set in itself, as a specimen shows a family's weights.
struct SpecimenStyles: View {
    let specimen: Specimen
    let sample: String
    let ligatures: Bool
    @State private var showsAll = false
    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = 34
    private static let shown = 12

    var body: some View {
        let styles = specimen.styles
        SpecimenSection("Styles", detail: specimen.detail(Text("\(styles.count) styles")),
                        identifier: "section.styles") {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(showsAll ? styles : Array(styles.prefix(Self.shown))) { style in
                    HStack {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(style.name)
                                .font(.caption)
                                .foregroundStyle(Color(.captionText))
                            Text(line(style))
                                .font(Font(font(style)))
                                .showsOverhang(size)
                                .lineLimit(1)
                                .minimumScaleFactor(0.5)
                                .accessibilityHidden(true)
                        }
                        Spacer(minLength: 8)
                        TryOutMark()
                    }
                    .opensTryOut(TryOutStart(source: "style-\(style.id)", style: style.id),
                                 hint: Text("Opens Try It Out in this style."))
                    .accessibilityIdentifier("specimenStyle.\(style.id)")
                }
                if styles.count > Self.shown {
                    Button(showsAll ? "Show Fewer Styles" : "Show All \(styles.count) Styles") {
                        withAnimation { showsAll.toggle() }
                    }
                    .font(.callout)
                }
            }
        }
    }

    /// The style's name, where the face can draw it, else the sample's first line.
    private func line(_ style: SpecimenStyle) -> String {
        if TryOutText.draws(style.name, specimen.covered) {
            return style.name
        }
        return sample.split(separator: "\n").first.map(String.init) ?? sample
    }

    private func font(_ style: SpecimenStyle) -> CTFont {
        let font = CTFontCreateWithFontDescriptor(style.descriptor, size, nil)
        return ligatures ? font : TryOutText.withoutLigatures(font)
    }
}

/// Passages at the sizes text is read at, from a display line down to small print, as a specimen's setting shows
/// how a face holds up in use. From the Universal Declaration of Human Rights, as specimen-builder sets.
struct SpecimenSetting: View {
    let specimen: Specimen
    let ligatures: Bool
    @Environment(\.horizontalSizeClass) private var sizeClass

    private struct Passage: Identifiable {
        let id: Int
        let role: LocalizedStringKey
        let style: Int
        let size: CGFloat
        let text: String
    }

    var body: some View {
        // Every passage is Latin, so a face for another script, which can't set them, leaves the section out.
        if TryOutText.draws(Self.paragraphs.joined(), specimen.covered) {
            SpecimenSection("Setting", identifier: "section.setting") {
                VStack(alignment: .leading, spacing: 24) {
                    ForEach(passages) { passage in
                        VStack(alignment: .leading, spacing: 6) {
                            let style = specimen.fullName(specimen.styles[passage.style])
                            Text("\(Text(passage.role)) · \(style) · \(Int(passage.size)) pt")
                                .font(.caption)
                                .foregroundStyle(Color(.captionText))
                                // "pt" read aloud is a word; the size in points isn't.
                                .accessibilityLabel(
                                    Text("\(Text(passage.role)), \(style), \(Int(passage.size)) points"))
                            setting(passage)
                        }
                    }
                }
            }
        }
    }

    private var passages: [Passage] {
        [
            Passage(id: 0, role: "Display", style: specimen.heavy, size: 40, text: Self.paragraphs[0]),
            Passage(id: 1, role: "Headline", style: specimen.medium, size: 26, text: Self.paragraphs[1]),
            Passage(id: 2, role: "Lead", style: specimen.light, size: 19, text: Self.paragraphs[2]),
            Passage(id: 3, role: "Body", style: specimen.regular, size: 15, text: Self.paragraphs[3]),
            Passage(id: 4, role: "Small", style: specimen.regular, size: 11, text: Self.paragraphs[4])
        ]
    }

    /// A passage, in two columns where there's room for small print to read comfortably that way.
    @ViewBuilder private func setting(_ passage: Passage) -> some View {
        let font = Font(font(passage))
        if passage.size < 13, sizeClass == .regular {
            let halves = Self.halves(passage.text)
            HStack(alignment: .top, spacing: 24) {
                Text(halves.0).font(font)
                Text(halves.1).font(font)
            }
            .accessibilityElement(children: .combine)
        } else {
            Text(passage.text)
                .font(font)
                .lineSpacing(passage.size * 0.2)
        }
    }

    private func font(_ passage: Passage) -> CTFont {
        let font = CTFontCreateWithFontDescriptor(specimen.styles[passage.style].descriptor, passage.size, nil)
        return ligatures ? font : TryOutText.withoutLigatures(font)
    }

    /// The text split at the sentence nearest its middle.
    private static func halves(_ text: String) -> (String, String) {
        let middle = text.index(text.startIndex, offsetBy: text.count / 2)
        let ends = text.ranges(of: ". ").map(\.upperBound)
        guard let split = ends.min(by: {
            abs(text.distance(from: middle, to: $0)) < abs(text.distance(from: middle, to: $1))
        }) else { return (text, "") }
        return (String(text[..<split]).trimmingCharacters(in: .whitespaces), String(text[split...]))
    }

    static let paragraphs = [
        "Everyone has the right to life, liberty and security of person.",
        "All human beings are born free and equal in dignity and rights.",
        "They are endowed with reason and conscience and should act towards one another in a spirit of "
            + "brotherhood. Everyone is entitled to all the rights and freedoms set forth in this Declaration, "
            + "without distinction of any kind.",
        "Everyone has the right to freedom of thought, conscience and religion; this right includes freedom to "
            + "change his religion or belief, and freedom, either alone or in community with others and in public "
            + "or private, to manifest his religion or belief in teaching, practice, worship and observance. "
            + "Everyone has the right to freedom of opinion and expression; this right includes freedom to hold "
            + "opinions without interference and to seek, receive and impart information and ideas through any "
            + "media and regardless of frontiers.",
        "Everyone has the right to rest and leisure, including reasonable limitation of working hours and periodic "
            + "holidays with pay. Everyone has the right to a standard of living adequate for the health and "
            + "well-being of himself and of his family, including food, clothing, housing and medical care and "
            + "necessary social services. Everyone has the right to education. Education shall be free, at least in "
            + "the elementary and fundamental stages. Elementary education shall be compulsory. Technical and "
            + "professional education shall be made generally available and higher education shall be equally "
            + "accessible to all on the basis of merit."
    ]
}

extension Specimen {
    /// A section's count, after the typeface's name where the cask has several.
    func detail(_ count: Text) -> Text {
        typeface.map { Text("\($0) · \(count)") } ?? count
    }

    /// The style's name, after the typeface's where the cask has several.
    func fullName(_ style: SpecimenStyle) -> String {
        typeface.map { "\($0) \(style.name)" } ?? style.name
    }

    /// Whether the face has a section of OpenType features to show, a setting of the passages, and languages.
    var hasFeatures: Bool { !features.isEmpty }
    var hasSetting: Bool { TryOutText.draws(SpecimenSetting.paragraphs.joined(), covered) }
    var hasLanguages: Bool { !languages.isEmpty }
}

/// The space between a specimen page's sections, where the page's stack has none of its own.
struct SpecimenGap: View {
    static let height: CGFloat = 32

    var body: some View {
        Color.clear
            .frame(height: Self.height)
            .accessibilityHidden(true)
    }
}

/// The languages whose every letter the face has, by CLDR's exemplar characters.
struct SpecimenLanguages: View {
    let names: [String]

    init(specimen: Specimen) {
        names = specimen.languages
            .map { Locale.current.localizedString(forIdentifier: $0) ?? $0 }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    var body: some View {
        if !names.isEmpty {
            SpecimenSection("Languages", detail: Text("\(names.count) languages"), identifier: "section.languages") {
                VStack(alignment: .leading, spacing: 10) {
                    Text(names.joined(separator: " · "))
                        .font(.callout)
                    Text("Each has every letter the Unicode Common Locale Data Repository lists for it.")
                        .font(.footnote)
                        .foregroundStyle(Color(.captionText))
                }
            }
        }
    }
}
