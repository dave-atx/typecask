import UIKit

/// What SwiftUI's commands can't do to the iPad menu bar: take out the items iPadOS gives every app that Typecask has
/// no use for, and put its own on their shortcuts. SwiftUI drops a command whose shortcut the system's items hold,
/// with "Conflicting keyboard shortcut" in the log, and the items come back when a `UIMainMenuSystem` configuration
/// leaves them out.
extension AppDelegate {
    override func buildMenu(with builder: any UIMenuBuilder) {
        super.buildMenu(with: builder)
        guard builder.system == .main else { return }
        // Open and Open Recent, which listed any zip archive, since My Fonts takes them; Find, for text; and the
        // text menus and Services, which nothing here fills.
        for menu: UIMenu.Identifier in [.open, .openRecent, .document, .find, .spelling, .substitutions,
                                        .transformations, .speech, .format, .services] {
            builder.remove(menu: menu)
        }
        let add = UIKeyCommand(title: String(localized: "Add Fonts…"), action: #selector(addFonts), input: "o",
                               modifierFlags: .command)
        builder.insertChild(UIMenu(options: .displayInline, children: [add]), atStartOfMenu: .file)
        let search = UIKeyCommand(title: String(localized: "Search Fonts"), action: #selector(searchFonts), input: "f",
                                  modifierFlags: .command)
        builder.insertChild(UIMenu(options: .displayInline, children: [search]), atEndOfMenu: .edit)
    }

    /// My Fonts, with the file picker open.
    @objc private func addFonts() {
        uncovered {
            QuickActions.gallery?.showMyFonts()
            QuickActions.personalFonts?.isPicking = true
        }
    }

    @objc private func searchFonts() {
        uncovered { QuickActions.gallery?.beginSearch() }
    }
}
