import SwiftUI

/// Adds a font to the shortlist or takes it off: in a card's menu, and as an action to VoiceOver and Voice Control.
/// The shortlist is passed in, since a menu may not share the environment.
struct ShortlistButton: View {
    let token: Cask.ID
    let shortlist: Shortlist

    var body: some View {
        let isOn = shortlist.contains(token)
        Button(isOn ? "Remove from Shortlist" : "Add to Shortlist", systemImage: isOn ? "heart.fill" : "heart") {
            shortlist.toggle(token)
        }
        .accessibilityIdentifier("shortlistToggle")
    }
}

/// The font page's heart, in its toolbar.
struct PageShortlistButton: View {
    let token: Cask.ID
    @Environment(Shortlist.self) private var shortlist: Shortlist?

    var body: some View {
        if let shortlist {
            ShortlistButton(token: token, shortlist: shortlist)
        }
    }
}

/// A card's heart, in its corner, or a sample row's, over the link rather than in it, which would open the font
/// instead. Hidden
/// from VoiceOver, where it would double the stops on the way through two thousand fonts: the card's own actions
/// have it.
struct CardHeart: View {
    /// What a card's footer or a sample row's name line leaves clear for it.
    static let width: CGFloat = 32
    let token: Cask.ID
    @Environment(Shortlist.self) private var shortlist: Shortlist?

    var body: some View {
        if let shortlist {
            let isOn = shortlist.contains(token)
            Button { shortlist.toggle(token) } label: {
                Image(systemName: isOn ? "heart.fill" : "heart")
                    .foregroundStyle(isOn ? AnyShapeStyle(.pink) : AnyShapeStyle(Color(.captionText)))
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            // As large as fits its 44 points: past this it ran over the card's corner.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .hoverEffect(.highlight)
            .sensoryFeedback(.selection, trigger: isOn)
            .padding(4)
            .accessibilityHidden(true)
        }
    }
}
