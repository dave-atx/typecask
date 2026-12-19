import XCTest

extension XCUIApplication {
    /// The app, with the App Store rating prompt held back: a debug build always shows it, over the next tap.
    @MainActor
    static func typecask() -> XCUIApplication {
        // Upright, whichever way an earlier test, or anything else, left the simulator: the tests expect portrait.
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["TYPECASK_NO_REVIEW"] = "1"
        // All Fonts, where the tests begin, rather than Start Here or wherever the last test left the app.
        app.launchArguments += ["-lastPage", "collection:allFonts"]
        return app
    }

    @MainActor
    func openCask(_ token: String) {
        findCask(token).tap()
    }

    /// Searches for the cask's card rather than scrolling to it: sorted by name, the catalog runs to hundreds
    /// of casks.
    @MainActor
    func findCask(_ token: String) -> XCUIElement {
        let search = searchFields.firstMatch
        // Where the toolbar has no room for the field, as on an 11-inch iPad, it's a Search button.
        let searchButton = buttons["Search"]
        let launched = Date.now
        while !search.exists, !searchButton.exists, Date.now.timeIntervalSince(launched) < 30 {
            _ = search.waitForExistence(timeout: 1)
        }
        if !search.exists {
            searchButton.tap()
        }
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        search.tap()
        search.typeText(token)
        let card = card(for: token)
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        return card
    }

    /// The cask's card: its own, or for a paired Nerd Font version its plain cask's, which the app identifies by
    /// both tokens, the plain one first.
    @MainActor
    func card(for token: String) -> XCUIElement {
        buttons.matching(NSPredicate(format: "identifier == %@ OR identifier ENDSWITH %@ OR identifier BEGINSWITH %@",
                                     token, " \(token)", "\(token) ")).firstMatch
    }

    /// The install controls of the cask on the page showing, which for a paired Nerd Font version are a section
    /// of its plain cask's page: both have an "install" button, so tests look for one within these.
    @MainActor
    func controls(for token: String) -> XCUIElement {
        descendants(matching: .any).matching(identifier: "controls.\(token)").firstMatch
    }
}

extension XCUIApplication {
    /// Opens the cask's page, asking for its full specimen if it doesn't load unasked, and waits for its styles.
    @MainActor
    static func openFullSpecimen(_ token: String) -> XCUIApplication {
        let app = XCUIApplication.typecask()
        app.launch()
        app.openCask(token)
        let styles = app.staticTexts["section.styles"]
        // A small or installed cask's page loads it unasked, as all of these do unless Low Data Mode is on.
        let button = app.buttons["fullSpecimen"]
        if !styles.waitForExistence(timeout: 10), button.exists {
            XCTAssertTrue(app.scroll(to: button), "no Show Full Specimen")
            button.tap()
        }
        XCTAssertTrue(styles.waitForExistence(timeout: 60), "the full specimen didn't load")
        return app
    }

    /// Swipes until the element is on screen.
    @MainActor
    func scroll(to element: XCUIElement, swipes: Int = 30, upward: Bool = false) -> Bool {
        for _ in 0..<swipes {
            if element.exists, element.isHittable {
                return true
            }
            if upward {
                swipeDown(velocity: .slow)
            } else {
                swipeUp(velocity: .slow)
            }
        }
        return element.exists && element.isHittable
    }
}

extension XCTestCase {
    /// Waits for `installed`, by default the Uninstall button, which only an installed cask's page has; with an
    /// Installed collection in the sidebar, the word alone proves nothing. Accepts the system's font consent
    /// sheet if it appears. The system asks only once per app, remembering the answer even across reinstalls,
    /// and the sheet ignores taps while animating in. Fails the test at the caller's line if the install doesn't
    /// finish, with a message the fonts workflow looks for to retry the test on an erased simulator.
    @MainActor
    func waitForInstall(of token: String, in app: XCUIApplication, file: StaticString = #filePath,
                        line: UInt = #line, until installed: (() -> Bool)? = nil) {
        let installed = installed ?? { app.controls(for: token).buttons["uninstall"].exists }
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        // Excludes the app's own Install button, which can linger for a moment after being tapped.
        let consent = NSPredicate(format: "label == 'Install' AND identifier != 'install'")
        // The sheet isn't consistently in either the app's or SpringBoard's hierarchy.
        let buttons = [app, springboard].map { $0.buttons.matching(consent).firstMatch }
        // Long enough for a CJK cask on a slow CI runner.
        let deadline = Date.now.addingTimeInterval(240)
        while Date.now < deadline {
            if installed() {
                return
            }
            if let button = buttons.first(where: { $0.exists && $0.isHittable }) {
                button.tap()
                _ = button.waitForNonExistence(timeout: 3)
            }
        }
        XCTFail("Timed out waiting for \(token) to install", file: file, line: line)
    }
}
