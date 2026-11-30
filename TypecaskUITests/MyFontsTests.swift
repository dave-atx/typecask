import XCTest

/// My Fonts: fonts someone adds from their own files. The document picker is out of a UI test's reach, so the app
/// adds them at launch from `TYPECASK_ADD_FONTS` (debug builds only): D2Coding's collection and Roboto's variable
/// font from the debug build's fonts, and a file that only claims to be a font.
final class MyFontsTests: XCTestCase {
    private static let fonts = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "Typecask/DebugFonts.xcassets")

    /// Adding reports the file that isn't a font, lists the families that are, and each one's page offers Install
    /// through the steps in Settings, Try It Out, and Delete, which takes it off the list.
    @MainActor
    func testAddedFontsGetPagesAndCanBeDeleted() throws {
        let fake = URL(filePath: NSTemporaryDirectory()).appending(path: "Not A Font.ttf")
        try Data("not a font".utf8).write(to: fake)
        let app = XCUIApplication.typecask()
        app.launchEnvironment["TYPECASK_ADD_FONTS"] = [
            Self.fonts.appending(path: "font-d2coding/D2Coding.dataset/D2Coding-Ver1.4.0-20261003.ttc"),
            Self.fonts.appending(path: "font-roboto/Roboto-Regular.dataset/Roboto[wdth,wght].ttf"),
            fake
        ].map(\.path).joined(separator: ":")
        app.launchArguments += ["-lastPage", "myFonts"]
        app.launch()

        let report = app.alerts["Some Files Weren't Added"]
        XCTAssertTrue(report.waitForExistence(timeout: 15), "no report of the file that isn't a font")
        XCTAssertTrue(report.staticTexts.containing(NSPredicate(format: "label CONTAINS 'Not A Font.ttf'"))
            .firstMatch.exists, "the report doesn't name the file")
        report.buttons["OK"].tap()

        let roboto = app.buttons["personal.Roboto"]
        XCTAssertTrue(roboto.waitForExistence(timeout: 10), "Roboto isn't listed")
        XCTAssertTrue(app.buttons["personal.D2Coding"].exists, "D2Coding isn't listed")

        roboto.tap()
        let install = app.buttons["installProfile"]
        XCTAssertTrue(install.waitForExistence(timeout: 10), "no Install on Roboto's page")
        XCTAssertTrue(app.buttons["tryItOut"].exists)
        XCTAssertTrue(app.staticTexts["Added by you"].exists)
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH 'This is a variable font.'"))
            .firstMatch.exists, "no note that other apps get a variable font's default style alone")
        keep(app.screenshot(), named: "my-fonts-roboto")

        install.tap()
        XCTAssertTrue(app.buttons["downloadProfile"].waitForExistence(timeout: 5), "no install steps")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'VPN & Device Management'"))
            .firstMatch.exists, "the steps don't say where in Settings")
        keep(app.screenshot(), named: "my-fonts-install-steps")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(install.waitForExistence(timeout: 5))

        for name in ["Roboto", "D2Coding"] {
            // Roboto's page is open already; D2Coding's opens from the list Deleting goes back to.
            let row = app.buttons["personal.\(name)"]
            let delete = app.buttons["deletePersonal"]
            if !delete.exists {
                XCTAssertTrue(row.waitForExistence(timeout: 5), "\(name) isn't listed")
                row.tap()
            }
            XCTAssertTrue(delete.waitForExistence(timeout: 10))
            delete.tap()
            // The dialog's Delete, not the page's.
            let confirm = app.buttons
                .matching(NSPredicate(format: "label == 'Delete' AND identifier != 'deletePersonal'")).firstMatch
            XCTAssertTrue(confirm.waitForExistence(timeout: 5))
            confirm.tap()
            XCTAssertTrue(app.buttons["addFonts"].waitForExistence(timeout: 10) ||
                          app.buttons["addFontsEmpty"].exists, "Deleting didn't go back to My Fonts")
            XCTAssertFalse(row.exists, "\(name) is still listed")
        }
    }

    private func keep(_ screenshot: XCUIScreenshot, named name: String) {
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
