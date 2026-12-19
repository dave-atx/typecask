import XCTest

/// The page of a cask with more than one typeface, and of one whose faces share a style name.
final class TypefaceTests: XCTestCase {
    /// Monaspace Var's page has all five of its typefaces, starts in the one it's previewed in, and shows every style
    /// of the one picked, as Try It Out does from there.
    @MainActor
    func testEveryTypefaceOfACaskIsShown() {
        let app = XCUIApplication.openFullSpecimen("font-monaspace-var")
        let names = ["Argon", "Krypton", "Neon", "Radon", "Xenon"].map { "Monaspace \($0) Var" }
        XCTAssertTrue(app.scroll(to: app.buttons["typeface.\(names[4])"]), "not every typeface is listed")
        for name in names {
            let row = app.buttons["typeface.\(name)"]
            XCTAssertTrue(row.exists, "no \(name)")
            XCTAssertEqual(row.isSelected, name == "Monaspace Neon Var", "\(name) starts in the wrong state")
        }
        keep(app.screenshot(), named: "monaspace-var-neon")
        let radon = app.buttons["typeface.Monaspace Radon Var"]
        radon.tap()
        XCTAssertTrue(radon.wait(for: \.isSelected, toEqual: true, timeout: 5))
        XCTAssertFalse(app.buttons["typeface.Monaspace Neon Var"].isSelected)
        XCTAssertTrue(app.staticTexts["Monaspace Radon Var · 42 styles"].waitForExistence(timeout: 5))
        keep(app.screenshot(), named: "monaspace-var-radon")

        let style = app.descendants(matching: .any)["specimenStyle.3"]
        XCTAssertTrue(app.scroll(to: style))
        let styleName = style.label
        style.tap()
        let typeface = app.buttons["tryItOutTypeface"]
        XCTAssertTrue(typeface.waitForExistence(timeout: 10))
        XCTAssertTrue(typeface.label.hasSuffix("Monaspace Radon Var"), "Try It Out is in \(typeface.label)")
        keep(app.screenshot(), named: "monaspace-var-try-it-out")
        typeface.tap()
        // The menu's, not the page's row of the same name behind the editor.
        app.buttons.matching(NSPredicate(format: "label == %@ AND identifier != %@",
                                         names[4], "typeface.\(names[4])"))
            .firstMatch.tap()
        XCTAssertTrue(typeface.waitForExistence(timeout: 5))
        XCTAssertTrue(typeface.label.hasSuffix("Monaspace Xenon Var"), "Try It Out stayed in \(typeface.label)")
        XCTAssertTrue(app.buttons["tryItOutStyle"].label.hasSuffix(styleName), "the style changed with the typeface")
        keep(app.screenshot(), named: "monaspace-var-try-it-out-xenon")
    }

    /// Sudo is two typefaces whose styles have the same names.
    @MainActor
    func testSudoHasBothItsTypefaces() {
        let app = XCUIApplication.openFullSpecimen("font-sudo")
        let sudo = app.buttons["typeface.Sudo Var"]
        XCTAssertTrue(app.scroll(to: sudo))
        XCTAssertTrue(sudo.isSelected)
        XCTAssertTrue(app.buttons["typeface.Sudo UI Var"].exists)
    }

    /// Two of Tuffy's faces have the same style name, and both are listed, as one typeface.
    @MainActor
    func testFacesSharingAStyleNameAreBothListed() {
        let app = XCUIApplication.openFullSpecimen("font-tuffy")
        XCTAssertTrue(app.staticTexts["4 styles"].exists, "a style is missing")
        XCTAssertFalse(app.staticTexts["section.typefaces"].exists)
        let styles = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'specimenStyle.'")).allElementsBoundByIndex
        XCTAssertTrue(styles.contains { $0.label.contains("Regular") }, "no Regular in \(styles.map(\.label))")
    }

    /// Installed, a variable font is registered as a face for each of its named styles, and the page reads those.
    @MainActor
    func testInstalledTypefacesKeepTheirStyles() {
        let token = "font-monaspace-var"
        let app = XCUIApplication.openFullSpecimen(token)
        let controls = app.controls(for: token)
        XCTAssertTrue(app.scroll(to: controls.buttons["install"], upward: true))
        controls.buttons["install"].tap()
        waitForInstall(of: token, in: app)
        let uninstall = controls.buttons["uninstall"]

        app.terminate()
        app.launch()
        app.openCask(token)
        let radon = app.buttons["typeface.Monaspace Radon Var"]
        XCTAssertTrue(radon.waitForExistence(timeout: 30))
        XCTAssertTrue(app.buttons["typeface.Monaspace Neon Var"].isSelected)
        XCTAssertTrue(app.staticTexts["5 typefaces"].exists)
        XCTAssertTrue(app.scroll(to: radon))
        radon.tap()
        XCTAssertTrue(app.staticTexts["Monaspace Radon Var · 42 styles"].waitForExistence(timeout: 5))
        keep(app.screenshot(), named: "monaspace-var-installed-radon")

        XCTAssertTrue(app.scroll(to: uninstall, upward: true))
        uninstall.tap()
        XCTAssertTrue(controls.buttons["install"].waitForExistence(timeout: 30))
    }

    private func keep(_ screenshot: XCUIScreenshot, named name: String) {
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
