import CoreText
import SwiftUI

/// Every character the face has, by kind, with the one tapped shown large with its name and code point, as a
/// specimen's character grid.
struct SpecimenCharacters: View {
    let specimen: Specimen
    @State private var selected: Unicode.Scalar?
    @State private var expanded: Set<String> = []
    @ScaledMetric private var cell: CGFloat = 48
    @ScaledMetric(relativeTo: .subheadline) private var titleHeight: CGFloat = 22
    @ScaledMetric(relativeTo: .callout) private var buttonHeight: CGFloat = 26
    /// The section's width, which decides how many characters fit in a row.
    @State private var width: CGFloat = 0
    /// Which stretch of the grid is in sight, in steps of `stretch` points, which decides the rows it draws.
    @State private var inSight = 0
    /// Shown of each kind until asked for the rest: a CJK face has tens of thousands.
    private static let shown = 240
    private static let stretch: CGFloat = 400

    /// The header, the title and the character tapped shown large, stays under the navigation bar while the grid
    /// scrolls by, so a character's detail stays in sight as you go through them.
    ///
    /// The grid takes its full height, worked out from its rows' and titles', but draws only the rows in sight and
    /// a screen or so either side, so a face with tens of thousands of characters costs no more than one with a
    /// few hundred. So the page needn't be lazy, which it was for this grid's sake: a lazy page can only estimate
    /// the height of what it hasn't built, and On This Page's jumps landed screens away from their section, the
    /// rows built in the wrong place or not at all, and the scroll jumped back as estimates gave way to heights.
    var body: some View {
        let layout = CharacterGridLayout(groups: specimen.characters, expanded: expanded, shown: Self.shown,
                                         columns: columns,
                                         metrics: .init(cell: cell, title: titleHeight, button: buttonHeight))
        let gridHeight = layout.height
        VStack(alignment: .leading, spacing: 0) {
            header
                // The scroll view's space starts under the navigation bar.
                .visualEffect { content, proxy in
                    content.offset(y: min(max(-proxy.frame(in: .scrollView).minY, 0), gridHeight))
                }
                .zIndex(1)
            grid(layout)
        }
    }

    private var header: some View {
        let total = specimen.characters.reduce(0) { $0 + $1.scalars.count }
        return SpecimenSection("Characters", detail: specimen.detail(Text("\(total) characters")),
                               identifier: "section.characters") {
            // The one tapped, unless the page has switched to a typeface without it.
            let picked = selected.flatMap { specimen.covered.contains($0) ? $0 : nil }
            if let scalar = picked ?? specimen.characters.first?.scalars.first {
                inspector(scalar)
                    .opensTryOut(TryOutStart(source: "character", insert: String(scalar)),
                                 hint: Text("Opens Try It Out with this character."))
                    .accessibilityIdentifier("characterDetail")
            }
        }
        .padding(.bottom, 12)
        .background(Color(.systemBackground))
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }

    /// The grid at its full height, drawing what's in sight: from a stretch above it to a few below, more than a
    /// screen.
    private func grid(_ layout: CharacterGridLayout) -> some View {
        let top = CGFloat(inSight - 1) * Self.stretch
        let bottom = CGFloat(inSight + 5) * Self.stretch
        return ZStack(alignment: .topLeading) {
            ForEach(layout.items.filter { $0.top + $0.height > top && $0.top < bottom }) { item in
                Group {
                    switch item.kind {
                    case .title(let title):
                        Text(title)
                            .font(.subheadline.weight(.semibold))
                            .accessibilityAddTraits(.isHeader)
                    case .row(let scalars):
                        row(scalars)
                            .frame(height: cell)
                    case .showAll(let group):
                        Button("Show All \(group.scalars.count)") { expanded.insert(group.id) }
                            .font(.callout)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: item.height, alignment: .bottomLeading)
                .offset(y: item.top)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .frame(height: layout.height, alignment: .top)
        .onGeometryChange(for: Int.self) { proxy in
            Int(((proxy.bounds(of: .scrollView)?.minY ?? 0) / Self.stretch).rounded(.down))
        } action: { inSight = $0 }
    }

    /// As many characters to a row as fit at the cell's width or wider, two points apart.
    private var columns: Int {
        max(1, Int((width + 2) / (cell + 2)))
    }

    private func inspector(_ scalar: Unicode.Scalar) -> some View {
        HStack(alignment: .center, spacing: 16) {
            Text(String(scalar))
                .font(Font(font(size: 64)))
                .showsOverhang(64)
                .frame(width: 96, height: 96)
                .background(.fill.quaternary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(Self.name(of: scalar))
                    .font(.subheadline.weight(.semibold))
                Text(Self.codePoint(scalar))
                    .font(.caption.monospaced())
                    .foregroundStyle(Color(.captionText))
            }
            .accessibilityElement(children: .combine)
        }
    }

    /// A row of the grid, the last filled out with blanks so its characters line up with the rows above.
    private func row(_ scalars: [Unicode.Scalar]) -> some View {
        let font = Font(font(size: 26))
        return HStack(spacing: 2) {
            ForEach(scalars, id: \.self) { scalar in
                Button {
                    selected = scalar
                } label: {
                    Text(String(scalar))
                        .font(font)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(selected == scalar ? AnyShapeStyle(.tint.opacity(0.18))
                                                       : AnyShapeStyle(.fill.quinary),
                                    in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(Self.name(of: scalar)))
                .accessibilityAddTraits(selected == scalar ? .isSelected : [])
            }
            ForEach(scalars.count..<columns, id: \.self) { _ in
                Color.clear
                    .frame(maxWidth: .infinity)
                    .accessibilityHidden(true)
            }
        }
    }

    private func font(size: CGFloat) -> CTFont {
        CTFontCreateWithFontDescriptor(specimen.styles[specimen.regular].descriptor, size, nil)
    }

    /// The character's Unicode name in title case, "Latin Capital Letter A", or its code point where it has none,
    /// as a private-use icon doesn't.
    static func name(of scalar: Unicode.Scalar) -> String {
        guard let name = scalar.properties.nameAlias ?? scalar.properties.name else { return codePoint(scalar) }
        return name.lowercased().capitalized
    }

    static func codePoint(_ scalar: Unicode.Scalar) -> String {
        "U+" + String(scalar.value, radix: 16, uppercase: true).leftPadded(to: 4)
    }
}

/// Where the character grid's parts go: each group's title, its rows, and Show All where it has more than it
/// shows, one under another, each with the space above it included in its height.
private struct CharacterGridLayout {
    /// A row's, a title's and Show All's heights.
    struct Metrics {
        let cell: CGFloat
        let title: CGFloat
        let button: CGFloat
    }

    private(set) var items: [CharacterGridItem] = []
    private(set) var height: CGFloat = 0

    init(groups: [CharacterGroup], expanded: Set<String>, shown: Int, columns: Int, metrics: Metrics) {
        for (index, group) in groups.enumerated() {
            let scalars = expanded.contains(group.id) ? group.scalars : Array(group.scalars.prefix(shown))
            add(group.id, .title(group.title), height: (index == 0 ? SpecimenGap.height : 20) + metrics.title)
            for start in stride(from: 0, to: scalars.count, by: columns) {
                let row = Array(scalars[start..<min(start + columns, scalars.count)])
                add("\(group.id)/\(start)", .row(row), height: (start == 0 ? 8 : 2) + metrics.cell)
            }
            if group.scalars.count > shown, !expanded.contains(group.id) {
                add("\(group.id)/all", .showAll(group), height: 8 + metrics.button)
            }
        }
    }

    private mutating func add(_ id: String, _ kind: CharacterGridItem.Kind, height: CGFloat) {
        items.append(CharacterGridItem(id: id, kind: kind, top: self.height, height: height))
        self.height += height
    }
}

/// A part of the character grid, and where it goes.
private struct CharacterGridItem: Identifiable {
    enum Kind {
        case title(String)
        case row([Unicode.Scalar])
        case showAll(CharacterGroup)
    }

    let id: String
    let kind: Kind
    let top: CGFloat
    let height: CGFloat
}

private extension String {
    func leftPadded(to length: Int) -> String {
        count >= length ? self : String(repeating: "0", count: length - count) + self
    }
}
