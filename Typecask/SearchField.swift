import UIKit

/// Opens the showing page's search field with the keyboard in it. Where the toolbar has shrunk the field to a button,
/// as on an iPad held upright, SwiftUI's `isPresented` and `searchFocused` both read true afterward and nothing opens.
@MainActor
enum SearchField {
    /// False when the showing page has no search field.
    @discardableResult
    static func open() -> Bool {
        let windows = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }
        guard let search = windows.lazy.compactMap(\.rootViewController).compactMap(controller(in:)).first else {
            return false
        }
        search.isActive = true
        return search.searchBar.searchTextField.becomeFirstResponder()
    }

    /// Opens it after the page over the gallery has gone and the gallery is showing, for as long as that may take.
    static func openOnceShown() {
        Task {
            for _ in 0..<10 {
                try? await Task.sleep(for: .milliseconds(400))
                if open() { return }
            }
        }
    }

    private static func controller(in parent: UIViewController) -> UISearchController? {
        if parent.viewIfLoaded?.window != nil, let search = parent.navigationItem.searchController {
            return search
        }
        return parent.children.lazy.compactMap { controller(in: $0) }.first
    }
}
