import SwiftUI

/// A font page's navigation bar: the heart and Share, and once the page's own Install and Try It Out have scrolled
/// away, those.
struct PageToolbar: ToolbarContent {
    let cask: Cask
    /// Whether the page's own Install and Try It Out are on screen.
    let actionsVisible: Bool
    let isCompact: Bool

    var body: some ToolbarContent {
        // Beside Install and Try It Out on an iPhone's bar, the heart and Share left too little for the font's name:
        // the bar cuts its title short before it moves anything to the menu by itself.
        if isCompact, !actionsVisible {
            ToolbarOverflowMenu {
                PageShortlistButton(token: cask.token)
                PageShareLink(url: SiteLink.cask(cask), title: cask.name)
            }
        } else {
            ToolbarItem(placement: .topBarTrailing) {
                PageShortlistButton(token: cask.token)
            }
            ToolbarItem(placement: .topBarTrailing) {
                PageShareLink(url: SiteLink.cask(cask), title: cask.name)
            }
        }
        if !actionsVisible {
            ToolbarItemGroup(placement: .topBarTrailing) {
                PageToolbarActions(cask: cask)
            }
            // Not into the overflow menu on a narrow bar, as on iPhone Duo's outer display.
            .visibilityPriority(.high)
        }
    }
}

/// Try It Out and Install in the navigation bar, for once the page's own buttons have scrolled away, as the App
/// Store keeps Get in sight. Homepage stays in the masthead: it's wanted once, not while reading the specimen.
/// Identified apart from the page's buttons, which are still in the accessibility tree while scrolled off.
struct PageToolbarActions: View {
    let cask: Cask
    @Environment(FontInstaller.self) private var installer
    @Environment(\.tryOut) private var opener

    var body: some View {
        if let opener {
            Button("Try It Out", systemImage: "character.cursor.ibeam") {
                opener.open(TryOutStart(source: "toolbar"))
            }
            .matchedTransitionSource(id: "toolbar", in: opener.namespace)
            .accessibilityIdentifier("toolbarTryItOut")
        }
        install
    }

    @ViewBuilder private var install: some View {
        switch installer.status(of: cask) {
        case .available, .failed:
            if cask.isBundled {
                Button("Install") {
                    Task { await installer.run(.install, on: cask) }
                }
                .buttonStyle(.glassProminent)
                .disabled(!installer.hasScanned)
                .accessibilityIdentifier("toolbarInstall")
            }
        case .updateAvailable:
            if cask.isBundled {
                Button("Update") {
                    Task { await installer.run(.update, on: cask) }
                }
                .buttonStyle(.glassProminent)
                .accessibilityIdentifier("toolbarUpdate")
            }
        case .downloading:
            ProgressView(value: installer.progress(of: cask))
                .progressViewStyle(.circular)
                .accessibilityLabel("Downloading")
        case .installing, .updating, .uninstalling:
            ProgressView()
        case .installed, .builtIn:
            EmptyView()
        }
    }
}
