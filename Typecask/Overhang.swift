import SwiftUI

extension View {
    /// Draws the text in it past its own width, for a sample in a large size: a slanted or handwritten letter leans
    /// out over the space it's given, and SwiftUI cuts off what's beyond it. Caveat's "abc" lost the end of its c.
    /// The layout stays as it was.
    func showsOverhang(_ size: CGFloat) -> some View {
        textRenderer(OverhangRenderer(size: size))
    }
}

private struct OverhangRenderer: TextRenderer {
    /// The font's size, which the room around the text goes by.
    let size: CGFloat

    var displayPadding: EdgeInsets {
        EdgeInsets(top: size / 2, leading: size / 2, bottom: size / 2, trailing: size / 2)
    }

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        for line in layout {
            context.draw(line)
        }
    }
}
