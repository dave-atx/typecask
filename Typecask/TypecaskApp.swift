import AppIntents
import SwiftUI

@main
struct TypecaskApp: App {
    @UIApplicationDelegateAdaptor private var appDelegate: AppDelegate
    @State private var installer: FontInstaller
    @State private var model: GalleryModel
    @State private var personalFonts: PersonalFonts
    @Environment(\.scenePhase) private var scenePhase

    /// Registers the installer and the gallery for shortcuts here, the first code to run on every launch:
    /// a shortcut can launch the app and run before any view appears.
    init() {
        let installer = FontInstaller()
        let model = GalleryModel(catalog: .bundled)
        _installer = State(initialValue: installer)
        _model = State(initialValue: model)
        let personalFonts = PersonalFonts()
        _personalFonts = State(initialValue: personalFonts)
        AppDependencyManager.shared.add(dependency: installer)
        AppDependencyManager.shared.add(dependency: model)
        TypecaskShortcuts.updateAppShortcutParameters()
        QuickActions.gallery = model
        QuickActions.personalFonts = personalFonts
        QuickActions.update()
    }

    /// Shows the font or article a link names; any other link just brings the app up as it was. A file is a font
    /// or a zip archive of them, opened in Typecask from another app, which goes in My Fonts.
    private func open(_ url: URL) {
        if url.isFileURL {
            Task {
                // Opened in place, so My Fonts copies it rather than moving it.
                let report = await personalFonts.add([url])
                model.showMyFonts(report.added.count == 1 ? report.added.first : nil)
            }
        } else if let cask = DeepLink.cask(for: url, in: model.catalog) {
            model.show(cask)
        } else if let start = DeepLink.start(for: url, in: model.articles) {
            model.showStart(start)
        } else if let page = model.sitePage(for: url) {
            model.open(page)
        }
    }

    var body: some Scene {
        WindowGroup {
            GalleryView(model: model)
                .importReport()
                // Here rather than in My Fonts, so the File menu's Add Fonts works from any page.
                .fileImporter(isPresented: $personalFonts.isPicking, allowedContentTypes: PersonalFontFile.contentTypes,
                              allowsMultipleSelection: true) { result in
                    if case .success(let urls) = result {
                        Task { await personalFonts.add(urls) }
                    }
                }
                .environment(installer)
                .environment(personalFonts)
                .environment(model.shortlist)
                .task {
                    await personalFonts.refresh()
                    #if DEBUG
                    // Fonts to add at launch, for the UI tests, which can't drive the document picker: paths
                    // separated by colons.
                    if let paths = ProcessInfo.processInfo.environment["TYPECASK_ADD_FONTS"] {
                        await personalFonts.add(paths.split(separator: ":").map { URL(filePath: String($0)) })
                    }
                    #endif
                }
                .task(priority: .background) { await FontSpotlight.update() }
                .onOpenURL { open($0) }
                // typecask.app's pages, as universal links (site/layouts/_partials/app-site-association.html).
                .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activity in
                    activity.webpageURL.map(open)
                }
        }
        .commands {
            TypecaskCommands(installer: installer, model: model)
        }
        // On every return to the foreground, not just at launch: fonts can be removed in Settings ›
        // General › Fonts while the app is in the background.
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active {
                Task { await installer.refresh(Catalog.bundled.casks) }
                // As after installing a family's profile in Settings.
                personalFonts.refreshInstalled()
            }
        }
    }
}
