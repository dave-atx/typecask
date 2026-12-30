import SwiftUI

/// The sample view's type size: large enough to judge a face by, which on an iPhone's width is smaller,
/// or a row shows little more than "The quick".
func sampleSize(_ sizeClass: UserInterfaceSizeClass?) -> CGFloat {
    sizeClass == .compact ? 40 : 64
}

/// Font Book's sample view: one specimen per font, set large enough to judge the face by.
struct GallerySampleList: View {
    let items: [GalleryItem]
    let catalog: Catalog
    let summary: LocalizedStringResource?

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            if let summary {
                CollectionSummary(text: summary)
                    .padding([.horizontal, .top])
            }
            ForEach(items) { item in
                NavigationLink(value: GalleryPage.item(item)) {
                    switch item {
                    case .cask(let cask):
                        CaskSampleRow(cask: cask, catalog: catalog)
                    case .apple(let family):
                        AppleFontSampleRow(family: family, sampleText: catalog.sampleText)
                    }
                }
                .buttonStyle(.plain)
                .galleryItemAccessibility(item, catalog: catalog)
                .accessibilityIdentifier(item.accessibilityIdentifier)
                .overlay(alignment: .topTrailing) {
                    if case .cask(let cask) = item {
                        CardHeart(token: cask.token)
                            // Level with the name line.
                            .padding(.top, -3)
                    }
                }
                Divider()
            }
        }
    }
}

/// A sample row's name line: the name, a checkmark once installed, and a detail at the trailing edge. At
/// accessibility sizes the detail goes under the name, which gets three lines, rather than squeezing it.
struct SampleRowHeader<Detail: View>: View {
    let title: String
    var status: FontInstaller.Status?
    @ViewBuilder let detail: Detail
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let stacked = dynamicTypeSize.isAccessibilitySize
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(spacing: 6))
        layout {
            HStack(spacing: 6) {
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(stacked ? 3 : 1)
                InstallBadge(status: status)
                    .font(.caption)
            }
            if !stacked {
                Spacer(minLength: 0)
            }
            detail
                .font(.caption)
                .foregroundStyle(Color(.captionText))
        }
    }
}

/// Padding and hit area shared by every sample row.
extension View {
    func sampleRowLayout() -> some View {
        padding(.horizontal)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
            .hoverEffect(.highlight)
    }
}

private struct CaskSampleRow: View {
    let cask: Cask
    let catalog: Catalog
    @Environment(FontInstaller.self) private var installer
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SampleRowHeader(title: cask.name, status: installer.cardStatus(of: cask, in: catalog)) {
                CaskCardDetail(cask: cask)
            }
            .padding(.trailing, CardHeart.width)
            // Two lines: one line truncates after about "The quick".
            CaskSpecimen(cask: cask, catalog: catalog, size: sampleSize(horizontalSizeClass), relativeTo: .largeTitle,
                         lineLimit: 2)
        }
        .sampleRowLayout()
    }
}
