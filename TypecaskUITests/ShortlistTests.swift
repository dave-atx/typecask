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

    /// A heart on a font's line in an article adds the font, without opening its page as the rest of the box does.
    @MainActor
    func testArticleLineHasAHeart() {
        let app = launch("shortlist|article:start-here")
        let line = app.descendants(matching: .any)["specimen-font-inter"].firstMatch
        XCTAssertTrue(line.waitForExistence(timeout: 30))
        // By its place: the heart is hidden from accessibility, where it's one of the line's actions.
        line.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0))
            .withOffset(CGVector(dx: -26, dy: 26)).tap()
        XCTAssertFalse(app.navigationBars["Inter"].waitForExistence(timeout: 3))
        app.buttons["BackButton"].firstMatch.tap()
        XCTAssertTrue(row("font-inter", in: app).waitForExistence(timeout: 10))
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
        showSidebar(in: app)
        app.staticTexts["All Fonts"].firstMatch.tap()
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
        // Beside the sidebar on iPad, it was at the very edge of the column.
        let note = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'from a link'")).firstMatch
        XCTAssertEqual(save.frame.minX, note.frame.minX, accuracy: 1)
        // Not the row's own frame, which on iPad starts under the sidebar.
        let name = row("font-lexend", in: app).staticTexts["Lexend"].firstMatch
        XCTAssertEqual(save.frame.minX, name.frame.minX, accuracy: 1)
        save.tap()
        XCTAssertTrue(save.waitForNonExistence(timeout: 10))
        for token in ["font-inter", "font-lexend", "font-roboto"] {
            XCTAssertTrue(row(token, in: app).waitForExistence(timeout: 5), token)
        }
    }

    /// The sidebar, from a page that covers it, as on iPhone and an iPad in portrait.
    @MainActor
    private func showSidebar(in app: XCUIApplication) {
        guard !app.staticTexts["All Fonts"].firstMatch.exists else { return }
        let back = app.buttons["BackButton"].firstMatch
        (back.exists ? back : app.buttons["ToggleSidebar"].firstMatch).tap()
        XCTAssertTrue(app.staticTexts["All Fonts"].firstMatch.waitForExistence(timeout: 10))
    }

    /// Scrolls the sidebar to a row that's below it, as on iPhone Duo's short outer display.
    @MainActor
    private func reach(_ row: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<4 where !(row.waitForExistence(timeout: 3) && row.isHittable) {
            app.descendants(matching: .any)["sidebar"].firstMatch.swipeUp(velocity: .slow)
        }
    }

    /// A finer style shows only its fonts, from its row in the sidebar, folded under its design style until then.
    @MainActor
    func testFinerStyle() {
        let app = launch("shortlist", shortlist: ["font-lexend"])
        XCTAssertTrue(row("font-lexend", in: app).waitForExistence(timeout: 30))
        showSidebar(in: app)
        let formal = app.descendants(matching: .any)["finerStyle.formal"].firstMatch
        XCTAssertFalse(formal.exists)
        let chevron = app.buttons["unfold.handwriting"].firstMatch
        reach(chevron, in: app)
        chevron.tap()
        reach(formal, in: app)
        formal.tap()
        XCTAssertTrue(app.navigationBars["Formal"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.card(for: "font-allura").waitForExistence(timeout: 10))
    }

    /// The menu on the title goes from a design style to one of its finer styles, and back to all of it.
    @MainActor
    func testTitleMenuSwitchesStyles() {
        let app = launch("collection:handwriting")
        for (shown, picked) in [("Handwriting", "Formal"), ("Formal", "Handwriting")] {
            let bar = app.navigationBars[shown]
            XCTAssertTrue(bar.waitForExistence(timeout: 30))
            let title = bar.buttons[shown].firstMatch
            (title.exists ? title : bar.staticTexts[shown].firstMatch).tap()
            let item = app.buttons[picked == "Handwriting" ? "All Handwriting" : picked].firstMatch
            XCTAssertTrue(item.waitForExistence(timeout: 10), picked)
            item.tap()
            XCTAssertTrue(app.navigationBars[picked].waitForExistence(timeout: 10), picked)
        }
    }

    /// A tap on a design style's row picks it, and its chevron unfolds its finer styles without picking it.
    @MainActor
    func testDesignStyleRowPicksAndItsChevronUnfolds() {
        let app = launch("shortlist", shortlist: ["font-lexend"])
        XCTAssertTrue(row("font-lexend", in: app).waitForExistence(timeout: 30))
        showSidebar(in: app)
        let geometric = app.descendants(matching: .any)["finerStyle.geometric"].firstMatch
        app.buttons["unfold.sansSerif"].firstMatch.tap()
        XCTAssertTrue(geometric.waitForExistence(timeout: 5))
        XCTAssertFalse(app.navigationBars["Sans Serif"].exists)
        app.staticTexts["Sans Serif"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Sans Serif"].waitForExistence(timeout: 10))
    }

    /// On iPhone, back at the sidebar from a collection, its row opens it again, though it's the row just left.
    @MainActor
    func testStyleOpensAgainAfterGoingBack() throws {
        let app = launch("collection:formal")
        XCTAssertTrue(app.card(for: "font-allura").waitForExistence(timeout: 30))
        let back = app.buttons["BackButton"].firstMatch
        try XCTSkipUnless(back.exists, "iPad's sidebar stays beside its page")
        back.tap()
        let formal = app.descendants(matching: .any)["finerStyle.formal"].firstMatch
        reach(formal, in: app)
        formal.tap()
        XCTAssertTrue(app.navigationBars["Formal"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.card(for: "font-allura").waitForExistence(timeout: 10))
    }
}
