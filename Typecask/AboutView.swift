import SwiftUI

/// About and help, opened from the sidebar: the questions typecask.app/support answers, where to report a
/// problem, and the app's version, privacy and licensing.
struct AboutView: View {
    let catalog: Catalog
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                AboutHeader(fonts: catalog.casks.count)
                Section("Help") {
                    ForEach(HelpTopic.all) { topic in
                        DisclosureGroup(topic.question) {
                            VStack(alignment: .leading, spacing: 12) {
                                Text(topic.answer)
                                    .foregroundStyle(.secondary)
                                if let example = topic.example {
                                    HelpExample(example: example, catalog: catalog)
                                }
                            }
                        }
                    }
                }
                Section {
                    Link(destination: Links.support) {
                        Label("Support", systemImage: "questionmark.circle")
                    }
                    Link(destination: Links.issues) {
                        Label("Report a Problem or Request a Font", systemImage: "exclamationmark.bubble")
                    }
                    Link(destination: Links.review) {
                        Label("Write a Review", systemImage: "star")
                    }
                    ShareLink(item: Links.site) {
                        Label("Share Typecask", systemImage: "square.and.arrow.up")
                    }
                }
                Section {
                    Link(destination: Links.privacy) {
                        Label("Privacy Policy", systemImage: "hand.raised")
                    }
                    Link(destination: Links.licenses) {
                        Label("Font Licenses", systemImage: "doc.text")
                    }
                    Link(destination: Links.source) {
                        Label("Source Code", systemImage: "chevron.left.forwardslash.chevron.right")
                    }
                } footer: {
                    Text("""
                        Typecask collects no data. Every font belongs to its designers and ships under its own \
                        license, which you can read on its page. Typecask isn't affiliated with Homebrew, Google \
                        or Apple.
                        """)
                }
            }
            .navigationTitle("About")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .close) { dismiss() }
                }
            }
        }
    }

    private enum Links {
        static let site = URL(string: "https://typecask.app")!
        static let support = URL(string: "https://typecask.app/support/")!
        static let privacy = URL(string: "https://typecask.app/privacy/")!
        static let licenses = URL(string: "https://typecask.app/licenses/")!
        static let issues = URL(string: "https://github.com/dave-atx/typecask/issues")!
        static let source = URL(string: "https://github.com/dave-atx/typecask")!
        /// Opens the App Store's review sheet directly. The system's own prompt, `ReviewPrompt`, can't be asked
        /// for from a button: iOS may not show it, and a button that does nothing reads as broken.
        static let review = URL(string: "https://apps.apple.com/app/id6826936046?action=write-review")!
    }
}

/// The app's icon, name and version, centered above the list like Settings' own About pages.
private struct AboutHeader: View {
    let fonts: Int

    var body: some View {
        VStack(spacing: 8) {
            // scripts/icon.sh's render of AppIcon.icon at 88 points: an app's icon can't be loaded as an image.
            // The render has the icon's own shape and glass edge, so it needs no clip or border here.
            Image(.aboutIcon)
                .resizable()
                .frame(width: 88, height: 88)
                .accessibilityHidden(true)
            Text(verbatim: "Typecask")
                .font(.title.bold())
            Text("Version \(Self.version)")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text("""
                \(fonts, format: .number) free fonts for your iPhone and iPad, in any app that lets you pick \
                a font.
                """)
                .font(.callout)
                .multilineTextAlignment(.center)
                .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .listRowBackground(Color.clear)
        .accessibilityElement(children: .combine)
    }

    /// "1.0 (12)": the marketing version and the TestFlight build number.
    private static var version: String {
        let info = Bundle.main.infoDictionary ?? [:]
        let short = info["CFBundleShortVersionString"] as? String ?? "?"
        let build = info["CFBundleVersion"] as? String ?? "?"
        return "\(short) (\(build))"
    }
}

/// The common questions from typecask.app/support, kept short enough to read in a list.
private struct HelpTopic: Identifiable {
    /// A sample drawn in a real font under an answer, where seeing it says more than describing it.
    enum Example {
        case ligatures
        case nerdGlyphs
    }

    let question: LocalizedStringKey
    let answer: LocalizedStringKey
    let id: String
    var example: Example?

    static let all = [
        HelpTopic(question: "How do I install a font?", answer: """
            Open it, tap Install and approve the system's prompt. It shows up in Settings › General › Fonts, and \
            in any app that lets you pick a font.
            """, id: "install"),
        HelpTopic(question: "Can I add fonts I bought elsewhere?", answer: """
            Yes, in My Fonts, for any font the catalog doesn't have. Add TrueType or OpenType files, or zip archives \
            of them, with +, by dragging them in, or with Open With in Files. Each gets a page with its specimen and \
            Try It Out, and Install there walks you through installing it for every app.
            """, id: "myFonts"),
        HelpTopic(question: "Why does a font I added install through Settings?", answer: """
            iOS lets an app install fonts for every app only from its own catalog. A font you add installs the way \
            iOS allows for anyone's: Safari downloads a configuration profile, and you install it in Settings › \
            General › VPN & Device Management, under Downloaded Profile. Delete the profile there to remove the font. \
            Other apps get only a variable font's default style.
            """, id: "profiles"),
        HelpTopic(question: "Can I change my iPhone's system font?", answer: """
            No. iOS doesn't let any app replace the font Settings, the Home Screen and the rest of the system use. \
            Installed fonts are for apps that let you choose one for what you're making.
            """, id: "systemFont"),
        HelpTopic(question: "I installed a font and can't find it in an app", answer: """
            Not every app lets you change fonts. Pages, Keynote, Numbers, Procreate and plenty of others do; lots \
            of apps only use their own. If the font is listed in Settings › General › Fonts, it installed fine.
            """, id: "find"),
        HelpTopic(question: "Does deleting Typecask remove my fonts?", answer: """
            No. The system keeps its own copy, so fonts stay installed through updates and reinstalls. To remove \
            one, tap Uninstall on its page or use Settings › General › Fonts before you delete the app.
            """, id: "remove"),
        HelpTopic(question: "How do fonts get updated?", answer: """
            When a new release of Typecask carries a newer version of a font you've installed, its page shows an \
            Update button.
            """, id: "update"),
        HelpTopic(question: "A font says “Built into iOS” and won't install", answer: """
            iOS already ships a font under that same internal name, so installing another copy fails and every \
            app has the font anyway. Nothing is broken.
            """, id: "builtIn"),
        HelpTopic(question: "Can Typecask install Apple's fonts?", answer: """
            No. Apple Fonts lists what's built into iOS and what Settings can download, so you can see what you \
            already have. Only Settings › General › Fonts › More Fonts can install those for every app.
            """, id: "apple"),
        HelpTopic(question: "What are Nerd Fonts?", answer: """
            Fixed-width fonts patched with an extra icon set, so a shell prompt, status line or file tree renders \
            the glyphs it expects. If you don't already know what they're for, you don't need them.
            """, id: "nerd", example: .nerdGlyphs),
        HelpTopic(question: "What are ligatures?", answer: """
            Some coding fonts draw a run of characters as one symbol, so -> becomes an arrow and != a not-equal \
            sign. The characters underneath don't change, only how they're drawn, in apps that support it. The \
            Ligatures collection lists the fonts that do.
            """, id: "ligatures", example: .ligatures)
    ]
}

/// An answer's sample, drawn from a cask's preview font: a coding face's ligatures beside the characters they
/// join, or a Nerd Font's icons. Nothing shows if the catalog has no such cask.
private struct HelpExample: View {
    let example: HelpTopic.Example
    let catalog: Catalog
    @ScaledMetric(relativeTo: .title2) private var size: CGFloat = 24

    var body: some View {
        switch example {
        case .ligatures:
            if let cask = cask(where: { $0.ligatures == true }, preferring: "font-fira-code") {
                let sequences = "-> => != === <= >="
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                    GridRow {
                        Text("Typed")
                            .foregroundStyle(.secondary)
                        Text(verbatim: sequences)
                            .font(PreviewFonts.font(cask.previewFile, size: size, ligatures: false))
                    }
                    GridRow {
                        Text("Drawn")
                            .foregroundStyle(.secondary)
                        Text(verbatim: sequences)
                            .font(PreviewFonts.font(cask.previewFile, size: size))
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("In \(cask.name), -> is drawn as an arrow and != as a not-equal sign."))
            }
        case .nerdGlyphs:
            if let cask = cask(where: \.glyphs, preferring: "font-fira-code-nerd-font") {
                // Powerline's branch, then GitHub, Git, Apple, Linux, a folder, code and a gear.
                Text(verbatim: "\u{E0A0}  \u{F09B}  \u{E702}  \u{F179}  \u{F17C}  \u{F07C}  \u{F121}  \u{F013}")
                    .font(PreviewFonts.font(cask.previewFile, size: size))
                    .accessibilityLabel(Text("""
                        Icons from \(cask.name): a branch, GitHub, Git, Apple, Linux, a folder, code and a gear.
                        """))
            }
        }
    }

    /// The preferred cask if the catalog has it and it qualifies, else the most popular that does.
    private func cask(where qualifies: (Cask) -> Bool, preferring token: String) -> Cask? {
        if let preferred = catalog.casks.first(where: { $0.token == token }), qualifies(preferred) {
            return preferred
        }
        return catalog.casks.filter(qualifies).min { ($0.popularity ?? .max) < ($1.popularity ?? .max) }
    }
}

#Preview {
    AboutView(catalog: .bundled)
}

#Preview("AX1") {
    AboutView(catalog: .bundled)
        .dynamicTypeSize(.accessibility1)
}
