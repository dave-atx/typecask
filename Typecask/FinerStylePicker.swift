import SwiftUI

/// The menu on a design style's title, to go between all its fonts and one of its finer styles without going back to
/// the sidebar, where they're folded under it.
struct FinerStylePicker: View {
    @Bindable var model: GalleryModel
    let style: DesignStyle
    let finer: [FinerStyle]

    var body: some View {
        Picker("Finer Styles", selection: $model.collection) {
            Text("All \(Text(style.name))").tag(FontCollection.style(style))
            ForEach(finer, id: \.self) { finerStyle in
                Text(finerStyle.name)
                    .tag(FontCollection.finerStyle(finerStyle))
                    .accessibilityIdentifier("pickStyle.\(finerStyle.rawValue)")
            }
        }
        .pickerStyle(.inline)
        .labelsHidden()
    }
}
