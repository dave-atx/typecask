import SwiftUI

/// A design style's finer styles, in a row over its fonts that scrolls sideways: iPhone's way to them, as the
/// sidebar is iPad's. Tapping the one that's on goes back to all the style's fonts.
struct FinerStyleChips: View {
    let model: GalleryModel
    let style: DesignStyle
    let finer: [FinerStyle]

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(finer, id: \.self) { finerStyle in
                        chip(finerStyle)
                            .accessibilityIdentifier("finerStyle.\(finerStyle.rawValue)")
                            .id(finerStyle)
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 6)
            }
            .scrollIndicators(.hidden)
            // One put back at launch, or opened from a link, can be off the row's end.
            .onAppear {
                if case .finerStyle(let shown) = model.collection {
                    proxy.scrollTo(shown, anchor: .center)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Finer Styles"))
    }

    /// Styled as Try It Out's chips are: filled and checked when on, so it doesn't show by color alone.
    @ViewBuilder private func chip(_ finerStyle: FinerStyle) -> some View {
        let isOn = model.collection == .finerStyle(finerStyle)
        let toggle = Toggle(isOn: Binding { isOn } set: { turnsOn in
            model.collection = turnsOn ? .finerStyle(finerStyle) : .style(style)
        }) {
            if isOn {
                Label { Text(finerStyle.name) } icon: { Image(systemName: "checkmark") }
            } else {
                Text(finerStyle.name)
            }
        }
        .toggleStyle(.button)
        .buttonBorderShape(.capsule)
        .controlSize(.small)
        if isOn {
            toggle.buttonStyle(.glassProminent)
        } else {
            toggle.buttonStyle(.glass)
                .tint(.primary)
        }
    }
}
