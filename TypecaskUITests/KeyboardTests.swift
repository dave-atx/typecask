import XCTest

/// The menu bar's keyboard shortcuts for getting about (`TypecaskCommands`). InstallTests has Install's.
final class KeyboardTests: XCTestCase {
    /// ⌘F puts the keyboard in the search field, from a font's page and from one with no search of its own.
    @MainActor
    func testFindSearchesFromAnyPage() {
        for page in ["collection:allFonts", "collection:allFonts|font:font-roboto", "start", "myFonts"] {
            let app = launch(at: page)
            // The app's shortcuts reach iOS once a keyboard is attached, which for a test is its first key press.
            // Until then SpringBoard has a ⌘F of its own, and takes it.
            app.typeKey("c", modifierFlags: .command)
            app.typeKey("f", modifierFlags: .command)
            let search = app.searchFields.firstMatch
            XCTAssertTrue(search.waitForExistence(timeout: 10), "no search field from \(page)")
            // Typing fails the test itself where nothing has the keyboard.
            app.typeText("lexend")
            XCTAssertTrue(app.card(for: "font-lexend").waitForExistence(timeout: 10), "no search from \(page)")
            XCTAssertEqual(search.value as? String, "lexend", page)
            app.terminate()
        }
    }

    /// ⌘[ goes back a page at a time, and does nothing at the gallery.
    @MainActor
    func testBackLeavesThePage() {
        let app = launch(at: "collection:allFonts|font:font-roboto")
        let controls = app.controls(for: "font-roboto")
        XCTAssertTrue(controls.waitForExistence(timeout: 30))
        app.typeKey("[", modifierFlags: .command)
        XCTAssertTrue(controls.waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.buttons["sortOrder"].waitForExistence(timeout: 10))
        app.typeKey("[", modifierFlags: .command)
        XCTAssertTrue(app.buttons["sortOrder"].exists)
    }

    /// ⌘T opens Try It Out, and ⌘[ leaves the page under it alone.
    @MainActor
    func testTryItOutOpensAndHoldsItsPage() {
        let app = launch(at: "collection:allFonts|font:font-roboto")
        XCTAssertTrue(app.controls(for: "font-roboto").buttons["tryItOut"].waitForExistence(timeout: 30))
        app.typeKey("t", modifierFlags: .command)
        XCTAssertTrue(app.textViews["tryItOutText"].waitForExistence(timeout: 60))
        app.typeKey("[", modifierFlags: .command)
        app.buttons["Done"].tap()
        XCTAssertTrue(app.controls(for: "font-roboto").waitForExistence(timeout: 10))
    }

    /// ⌘1 to ⌘4 go to the sidebar's first four, and ⌘O to My Fonts with the file picker open.
    @MainActor
    func testGoShortcuts() {
        let app = launch(at: "collection:allFonts|font:font-roboto")
        for (key, title) in [("3", "Installed"), ("4", "My Fonts"), ("1", "Start Here"), ("2", "All Fonts")] {
            app.typeKey(key, modifierFlags: .command)
            XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 10), "⌘\(key) didn't show \(title)")
        }
        app.typeKey("o", modifierFlags: .command)
        XCTAssertTrue(app.navigationBars["My Fonts"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Cancel"].firstMatch.waitForExistence(timeout: 15), "no file picker")
    }

    @MainActor
    private func launch(at page: String) -> XCUIApplication {
        let app = XCUIApplication.typecask()
        app.launchArguments += ["-lastPage", page]
        app.launch()
        XCTAssertTrue(app.navigationBars.firstMatch.waitForExistence(timeout: 30))
        return app
    }
}
