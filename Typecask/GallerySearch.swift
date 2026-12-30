import SwiftUI

extension GalleryModel {
    /// Searches every font for `term`, from the gallery itself, as a search from Siri or Shortcuts does.
    func search(_ term: String) {
        showsAbout = false
        uncoverGallery()
        collection = .allFonts
        selectedScripts = []
        isSearchPresented = true
        searchText = term
        SearchField.openOnceShown()
    }

    /// Puts the keyboard in the showing page's search field, as ⌘F does, or from a page with none, the collection's
    /// it's over, or All Fonts'.
    func beginSearch() {
        guard !SearchField.open() else { return }
        uncoverGallery()
        if case .collection = root {} else { collection = .allFonts }
        SearchField.openOnceShown()
    }

    /// Takes away the pages over the gallery at once, for its search field to open. Sliding them away moved the
    /// toolbar's buttons and the field twice: into place, then aside as the field grew to take the keyboard.
    private func uncoverGallery() {
        isAtSidebar = false
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { path = [] }
    }
}
