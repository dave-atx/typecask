import SwiftUI

/// A part of a font's page that the index beside it on a wide iPad jumps to.
enum PageSection: Hashable, CaseIterable, Identifiable {
    case nerdFont, typefaces, styles, features, setting, characters, languages, about, license

    var id: Self { self }

    var title: LocalizedStringKey {
        switch self {
        case .nerdFont: "Nerd Font"
        case .typefaces: "Typefaces"
        case .styles: "Styles"
        case .features: "Features"
        case .setting: "Setting"
        case .characters: "Characters"
        case .languages: "Languages"
        case .about: "About"
        case .license: "License"
        }
    }
}

/// A font page's sections in a column beside it, each scrolling the page to it, with the one in view marked. The
/// column scrolls itself where large text makes it taller than the screen, which otherwise cut its last rows off.
struct SectionIndex: View {
    let sections: [PageSection]
    let current: PageSection?
    let jump: (PageSection) -> Void

    var body: some View {
        ScrollView {
            column
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(width: 180)
    }

    private var column: some View {
        VStack(alignment: .leading, spacing: 2) {
            // In ink, as the page's own section headings are: the caption gray, this small, fell just short of the
            // contrast text needs.
            Text("On This Page")
                .font(.caption.weight(.semibold))
                .textCase(.uppercase)
                .tracking(1.2)
                .padding(.bottom, 6)
                .accessibilityAddTraits(.isHeader)
            ForEach(sections) { section in
                Button { jump(section) } label: {
                    Text(section.title)
                        .font(.subheadline.weight(section == current ? .semibold : .regular))
                        .fixedSize(horizontal: false, vertical: true)
                        .foregroundStyle(section == current ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 6)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(section == current ? .isSelected : [])
                .accessibilityIdentifier("index.\(section)")
            }
        }
        .frame(width: 160, alignment: .leading)
        .padding(.top, 24)
        .padding(.trailing, 20)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("sectionIndex")
    }
}

/// Where a font's page has scrolled to, and where its sections start in it, for the index beside it. A plain class,
/// not state SwiftUI watches: it changes on every frame of a scroll, and as state it rebuilt the page as it moved.
final class PageGeometry {
    struct Scroll: Equatable {
        /// The scroll view's content offset.
        var offset: CGFloat = 0
        /// The height of what covers the top of the page, the navigation bar.
        var top: CGFloat = 0
        /// The furthest a scroll position goes, with the end of the page at the bottom.
        var end: CGFloat = 0
    }

    /// The page's content, which section starts are measured in.
    static let space = "page"
    var scroll = Scroll()
    /// Where each section starts, from the top of the page's content.
    var starts: [PageSection: CGFloat] = [:]
    /// The section the index last jumped to, which it marks until the page is scrolled by hand.
    var jumpedTo: PageSection?

    enum Target {
        /// The section's start is at the top already.
        case there
        /// The scroll position that puts it there.
        case offset(CGFloat)
        /// It hasn't reported where it is yet.
        case unknown
    }

    /// Where to scroll to put the section's start at the top, as far as the page goes for one near the end.
    func target(for section: PageSection) -> Target {
        guard let start = starts[section] else { return .unknown }
        // A scroll position starts under the navigation bar; the content offset is the scroll view's own.
        let target = min(start, scroll.end)
        return abs(target - scroll.top - scroll.offset) < 1 ? .there : .offset(target)
    }

    /// The section to mark, or nil to leave the mark alone, as after a jump: the last whose start is above a line
    /// near the top, or the first.
    func current(in sections: [PageSection]) -> PageSection? {
        guard jumpedTo == nil else { return nil }
        let line = scroll.offset + scroll.top + 40
        return sections.last { (starts[$0] ?? .infinity) <= line } ?? sections.first
    }
}
