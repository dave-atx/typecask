import XCTest

/// A cask whose fonts were renamed since they were installed (`Cask.formerFonts`), with Roboto's standing for the old
/// ones.
final class FormerFontTests: XCTestCase {
    private let token = ProcessInfo.processInfo.environment["TYPECASK_CASK"] ?? "font-departure-mono"

    /// The cask's page shows the old fonts and offers an update, which installs its fonts and removes the old ones.
    @MainActor
    func testRenamedFontsUpdate() {
        let app = XCUIApplication.typecask()
        app.launch()
        for (cask, wanted) in [(token, "install"), ("font-roboto", "uninstall")] {
            app.openCask(cask)
            let controls = app.controls(for: cask)
            if !controls.buttons[wanted].waitForExistence(timeout: 10) {
                controls.buttons[wanted == "install" ? "uninstall" : "install"].tap()
                InstallTests().waitForInstall(of: cask, in: app) { controls.buttons[wanted].exists }
            }
            app.terminate()
            app.launch()
        }

        app.terminate()
        app.launchEnvironment["TYPECASK_FORMER"] = "\(token):Roboto-Regular"
        app.launch()
        app.openCask(token)
        let update = app.controls(for: token).buttons["update"]
        XCTAssertTrue(update.waitForExistence(timeout: 10), "no update for the font's old name")
        XCTAssertTrue(app.staticTexts["section.styles"].waitForExistence(timeout: 15), "no specimen of the old font")
        update.tap()
        InstallTests().waitForInstall(of: token, in: app) {
            app.controls(for: self.token).buttons["uninstall"].exists && !update.exists
        }

        app.terminate()
        app.launch()
        app.openCask(token)
        XCTAssertTrue(app.controls(for: token).buttons["uninstall"].waitForExistence(timeout: 10))
        XCTAssertFalse(update.exists, "still offers an update")
        app.terminate()
        app.launchEnvironment["TYPECASK_FORMER"] = nil
        app.launch()
        app.openCask("font-roboto")
        XCTAssertTrue(app.controls(for: "font-roboto").buttons["install"].waitForExistence(timeout: 10),
                      "the old font is still installed")
    }
}
