import SwiftUI

extension FocusedValues {
    /// The cask whose page is showing, for the File menu.
    @Entry var cask: Cask?
}

/// The iPad menu bar's items, and with them the app's keyboard shortcuts, which holding ⌘ lists too. Add Fonts and
/// Search Fonts, whose shortcuts iPadOS has uses for, are in AppMenus.swift, which takes out what the app can't use.
struct TypecaskCommands: Commands {
    let installer: FontInstaller
    @Bindable var model: GalleryModel

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button("About Typecask") { uncovered { model.showsAbout = true } }
        }
        CommandGroup(after: .newItem) {
            FontCommands(installer: installer)
        }
        CommandGroup(before: .sidebar) {
            galleryItems
        }
        CommandMenu("Go") {
            goItems
        }
        CommandGroup(replacing: .help) {
            Link("Typecask Support", destination: SiteLink.support)
        }
    }

    /// How the gallery lists its fonts, while it's showing.
    @ViewBuilder private var galleryItems: some View {
        let showsGallery = if case .collection = model.root { model.path.isEmpty } else { false }
        Group {
            Picker("View", selection: $model.viewMode) {
                Text("as Grid").tag(GalleryModel.ViewMode.grid)
                Text("as Samples").tag(GalleryModel.ViewMode.sample)
            }
            .pickerStyle(.inline)
            .labelsHidden()
            Picker("Sort By", selection: $model.sortOrder) {
                ForEach(GalleryModel.SortOrder.allCases, id: \.self) { order in
                    Text(order.title).tag(order)
                }
            }
            .pickerStyle(.menu)
        }
        .disabled(!showsGallery)
        Divider()
    }

    @ViewBuilder private var goItems: some View {
        Button("Back") { uncovered { _ = model.path.popLast() } }
            .keyboardShortcut("[")
            .disabled(model.path.isEmpty)
        Divider()
        if !model.articles.isEmpty {
            go("Start Here", to: .start, key: "1")
        }
        go("All Fonts", to: .collection(.allFonts), key: "2")
        go("Installed", to: .collection(.installed), key: "3")
        go("My Fonts", to: .myFonts, key: "4")
        go("Shortlist", to: .shortlist, key: "5")
        Divider()
        ForEach(Maker.Kind.allCases, id: \.self) { kind in
            if !model.makers(kind).isEmpty {
                Button { uncovered { model.show([], over: .makers(kind)) } } label: { Text(kind.title) }
            }
        }
    }

    private func go(_ title: LocalizedStringKey, to root: GalleryModel.Root, key: KeyEquivalent) -> some View {
        Button(title) { uncovered { model.show([], over: root) } }
            .keyboardShortcut(key)
    }
}

/// Install or Update, Uninstall and Try It Out, for the font whose page is showing. SwiftUI enables each as the page
/// and its status change.
private struct FontCommands: View {
    let installer: FontInstaller
    @FocusedValue(\.cask) private var cask
    @FocusedValue(\.tryOut) private var tryOut

    var body: some View {
        let status = cask.map(installer.status(of:))
        let isBundled = installer.hasScanned && cask?.isBundled ?? false
        // ⌘D, as in download. iPadOS swallows ⌘I, Italic's, though the app has nothing to italicize, and
        // ⌘⌫ too, so Uninstall has no shortcut.
        if status == .updateAvailable {
            button("Update", action: .update)
                .keyboardShortcut("d")
                .disabled(!isBundled)
        } else {
            button("Install", action: .install)
                .keyboardShortcut("d")
                .disabled(!isBundled || !(status == .available || status?.isFailed == true))
        }
        button("Uninstall", action: .uninstall)
            .disabled(!(status?.isInstalled ?? false))
        Button("Try It Out") { uncovered { tryOut?.open(TryOutStart(source: "menu")) } }
            .keyboardShortcut("t")
            .disabled(tryOut == nil)
    }

    private func button(_ title: LocalizedStringKey, action: FontInstaller.Action) -> some View {
        Button(title) {
            if let cask {
                Task { await installer.run(action, on: cask) }
            }
        }
    }
}

/// Runs a command only when no sheet is open: the menu bar stays live over one, and ⌘[ in Try It Out would otherwise
/// take away the page it was opened from.
@MainActor
func uncovered(_ action: () -> Void) {
    let windows = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }
    if windows.allSatisfy({ $0.rootViewController?.presentedViewController == nil }) {
        action()
    }
}

private extension FontInstaller.Status {
    var isFailed: Bool {
        if case .failed = self { true } else { false }
    }
}
