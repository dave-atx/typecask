import XCTest

final class ShortlistTests: XCTestCase {
    /// The app on `page`, as `lastPage` spells it, with these fonts on the shortlist: a launch argument, so whatever
    /// an earlier test left there doesn't show.
    @MainActor
    private func launch(_ page: String, shortlist: [String] = []) -> XCUIApplication {
        let app = XCUIApplication.typecask()
        let list = shortlist.map { "\"\($0)\"" }.joined(separator: ",")
        app.launchArguments = ["-lastPage", page, "-shortlist", "(\(list))"]
        app.launch()
        return app
    }

    @MainActor
    private func row(_ token: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["shortlist.\(token)"].firstMatch
    }

    /// A font's page puts it on the shortlist and takes it off, and the button says which it'll do.
    @MainActor
    func testFontPageTogglesTheShortlist() {
        let app = launch("shortlist|font:font-lexend")
        let toggle = app.buttons["shortlistToggle"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 30))
        XCTAssertEqual(toggle.label, "Add to Shortlist")
        toggle.tap()
        XCTAssertTrue(app.buttons["Remove from Shortlist"].waitForExistence(timeout: 5))
        app.buttons["BackButton"].firstMatch.tap()
        XCTAssertTrue(row("font-lexend", in: app).waitForExistence(timeout: 10))
    }

    /// What's typed shows in every font on the list.
    @MainActor
    func testComparesTypedText() {
        let app = launch("shortlist", shortlist: ["font-inter", "font-lexend"])
        let field = app.textFields["compareText"]
        XCTAssertTrue(field.waitForExistence(timeout: 30))
        type("jumps over", into: field, in: app)
        let lines = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'jumps over'"))
        XCTAssertTrue(lines.element(boundBy: 1).waitForExistence(timeout: 10))
    }

    /// The words and the size are still there after another page, and after a relaunch.
    @MainActor
    func testRemembersTextAndSize() {
        let app = launch("shortlist", shortlist: ["font-inter", "font-lexend"])
        let field = app.textFields["compareText"]
        let slider = app.sliders["compareSize"]
        XCTAssertTrue(field.waitForExistence(timeout: 30))
        // Two places, so that whatever size an earlier run left, this one changes it.
        slider.adjust(toNormalizedSliderPosition: 0.1)
        slider.adjust(toNormalizedSliderPosition: 0.6)
        type("jumps over", into: field, in: app)
        field.typeText("\n")
        let size = slider.value as? String
        let allFonts = app.staticTexts["All Fonts"].firstMatch
        if !allFonts.exists {
            // iPhone's way back to the sidebar, or an iPad's in portrait, which hides it.
            let back = app.buttons["BackButton"].firstMatch
            (back.exists ? back : app.buttons["ToggleSidebar"].firstMatch).tap()
        }
        XCTAssertTrue(allFonts.waitForExistence(timeout: 10))
        allFonts.tap()
        XCTAssertTrue(field.waitForNonExistence(timeout: 10))
        app.terminate()
        app.launch()
        XCTAssertTrue(field.waitForExistence(timeout: 30))
        XCTAssertEqual(field.value as? String, "jumps over")
        XCTAssertEqual(slider.value as? String, size)
        app.buttons["Clear"].firstMatch.tap()
    }

    /// The question before installing them all counts the fonts in words, with none of the plural's markup.
    @MainActor
    func testInstallAllAsksInWords() {
        let app = launch("shortlist", shortlist: ["font-inter", "font-lexend"])
        let menu = app.buttons["shortlistMenu"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 30))
        menu.tap()
        app.buttons["Install All"].firstMatch.tap()
        let question = app.staticTexts.matching(NSPredicate(format: "label MATCHES 'Install [0-9]+ Fonts?\\\\?'"))
        XCTAssertTrue(question.firstMatch.waitForExistence(timeout: 10))
    }

    /// Types over whatever an earlier test left in the field, which the app remembers.
    @MainActor
    private func type(_ text: String, into field: XCUIElement, in app: XCUIApplication) {
        let clear = app.buttons["Clear"].firstMatch
        if clear.exists { clear.tap() }
        field.tap()
        field.typeText(text)
    }

    /// A link's list shows over your own, which has none of its fonts until it's saved.
    @MainActor
    func testSharedListIsApartUntilSaved() {
        let app = launch("shortlist", shortlist: ["font-inter"])
        XCTAssertTrue(row("font-inter", in: app).waitForExistence(timeout: 30))
        app.open(URL(string: "https://typecask.app/shortlist/#lexend,roboto")!)
        let save = app.buttons["saveShortlist"]
        XCTAssertTrue(save.waitForExistence(timeout: 10))
        XCTAssertTrue(row("font-lexend", in: app).exists)
        XCTAssertFalse(row("font-inter", in: app).exists)
        save.tap()
        XCTAssertTrue(save.waitForNonExistence(timeout: 10))
        for token in ["font-inter", "font-lexend", "font-roboto"] {
            XCTAssertTrue(row(token, in: app).waitForExistence(timeout: 5), token)
        }
    }

    /// A finer style shows only its fonts, from its chip on iPhone or its row in the sidebar on iPad.
    @MainActor
    func testFinerStyle() {
        let app = launch("collection:handwriting")
        let formal = app.descendants(matching: .any)["finerStyle.formal"].firstMatch
        if !formal.waitForExistence(timeout: 30) {
            // Folded under Handwriting in the sidebar, which an iPad in portrait hides.
            if !app.buttons["unfold.handwriting"].firstMatch.exists {
                app.buttons["ToggleSidebar"].firstMatch.tap()
            }
            app.buttons["unfold.handwriting"].firstMatch.tap()
        }
        XCTAssertTrue(formal.waitForExistence(timeout: 10))
        formal.tap()
        XCTAssertTrue(app.navigationBars["Formal"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.card(for: "font-allura").waitForExistence(timeout: 10))
    }

    /// On iPad a tap on a design style's row picks it, and its chevron unfolds its finer styles without picking it.
    @MainActor
    func testDesignStyleRowPicksAndItsChevronUnfolds() throws {
        let app = launch("shortlist", shortlist: ["font-lexend"])
        XCTAssertTrue(row("font-lexend", in: app).waitForExistence(timeout: 30))
        let chevron = app.buttons["unfold.sansSerif"].firstMatch
        if !chevron.exists, app.buttons["ToggleSidebar"].firstMatch.exists {
            app.buttons["ToggleSidebar"].firstMatch.tap()
        }
        try XCTSkipUnless(chevron.waitForExistence(timeout: 5), "iPhone has chips instead")
        let geometric = app.descendants(matching: .any)["finerStyle.geometric"].firstMatch
        chevron.tap()
        XCTAssertTrue(geometric.waitForExistence(timeout: 5))
        XCTAssertTrue(app.navigationBars["Shortlist"].exists)
        app.staticTexts["Sans Serif"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Sans Serif"].waitForExistence(timeout: 10))
        XCTAssertTrue(geometric.exists)
    }

    /// On iPhone, back at the sidebar from a finer style, its design style's row opens all of the style's fonts,
    /// though it's the row just left.
    @MainActor
    func testStyleOpensAgainAfterGoingBack() throws {
        let app = launch("collection:formal")
        try XCTSkipUnless(app.descendants(matching: .any)["finerStyle.formal"].firstMatch
            .waitForExistence(timeout: 30) && !app.buttons["unfold.handwriting"].firstMatch.exists,
            "iPad's sidebar stays beside its page")
        XCTAssertTrue(app.card(for: "font-allura").waitForExistence(timeout: 10))
        app.buttons["BackButton"].firstMatch.tap()
        let style = app.staticTexts["Handwriting"].firstMatch
        XCTAssertTrue(style.waitForExistence(timeout: 10))
        style.tap()
        XCTAssertTrue(app.navigationBars["Handwriting"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.card(for: "font-agrave-pro").waitForExistence(timeout: 10))
    }
}
