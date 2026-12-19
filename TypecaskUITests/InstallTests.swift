import AppIntentsTesting
import XCTest

final class InstallTests: XCTestCase {
    /// The cask to install, which needs font assets (see README); override with
    /// `TEST_RUNNER_TYPECASK_CASK=<token> xcodebuild test`.
    private let token = ProcessInfo.processInfo.environment["TYPECASK_CASK"] ?? "font-departure-mono"

    @MainActor
    func testInstalledCaskStaysInstalledAfterRelaunch() {
        let app = XCUIApplication.typecask()
        app.launch()
        app.openCask(token)
        app.controls(for: token).buttons["install"].tap()
        waitForInstall(of: token, in: app)

        app.terminate()
        app.launch()
        app.openCask(token)
        XCTAssertTrue(app.controls(for: token).buttons["uninstall"].waitForExistence(timeout: 10))
        // Nor does a fresh install read as missing any of its fonts.
        XCTAssertFalse(app.controls(for: token).buttons["update"].exists)
    }

    /// Installs the cask, uninstalls it, and checks it stays uninstalled after a relaunch. Run it on its own
    /// cask: it leaves that cask uninstalled.
    @MainActor
    func testUninstalledCaskStaysUninstalledAfterRelaunch() {
        let app = XCUIApplication.typecask()
        app.launch()
        app.openCask(token)
        if app.controls(for: token).buttons["install"].waitForExistence(timeout: 10) {
            app.controls(for: token).buttons["install"].tap()
            waitForInstall(of: token, in: app)
        }
        app.controls(for: token).buttons["uninstall"].tap()
        XCTAssertTrue(app.controls(for: token).buttons["install"].waitForExistence(timeout: 30))

        app.terminate()
        app.launch()
        app.openCask(token)
        XCTAssertTrue(app.controls(for: token).buttons["install"].waitForExistence(timeout: 10))
    }

    /// Installs the cask, relaunches with it marked outdated, and updates it. A debug build reads TYPECASK_OUTDATED,
    /// since a real update needs two releases of the font.
    @MainActor
    func testOutdatedCaskUpdates() {
        let app = XCUIApplication.typecask()
        app.launch()
        app.openCask(token)
        if app.controls(for: token).buttons["install"].waitForExistence(timeout: 10) {
            app.controls(for: token).buttons["install"].tap()
            waitForInstall(of: token, in: app)
        }

        app.terminate()
        app.launchEnvironment["TYPECASK_OUTDATED"] = token
        app.launch()
        app.openCask(token)
        XCTAssertTrue(app.controls(for: token).buttons["update"].waitForExistence(timeout: 10))
        app.controls(for: token).buttons["update"].tap()
        waitForInstall(of: token, in: app)
        XCTAssertFalse(app.controls(for: token).buttons["update"].exists)
    }

    /// Installs only the cask's primary face, as an earlier build that shipped fewer of its styles would have, then
    /// relaunches, which offers the rest as an update though the version is the same, and updates, which the page's
    /// list of styles then shows. Needs a cask of more than one file.
    @MainActor
    func testCaskMissingStylesUpdates() {
        let app = XCUIApplication.typecask()
        app.launchEnvironment["TYPECASK_PARTIAL"] = token
        app.launch()
        app.openCask(token)
        if app.controls(for: token).buttons["uninstall"].waitForExistence(timeout: 10) {
            app.controls(for: token).buttons["uninstall"].tap()
            XCTAssertTrue(app.controls(for: token).buttons["install"].waitForExistence(timeout: 30))
        }
        app.controls(for: token).buttons["install"].tap()
        waitForInstall(of: token, in: app)

        app.terminate()
        app.launchEnvironment["TYPECASK_PARTIAL"] = nil
        app.launch()
        app.openCask(token)
        XCTAssertTrue(app.controls(for: token).buttons["update"].waitForExistence(timeout: 10))
        let styles = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'specimenStyle.'"))
        XCTAssertTrue(styles.firstMatch.waitForExistence(timeout: 30))
        let stylesBefore = styles.count
        app.controls(for: token).buttons["update"].tap()
        XCTAssertTrue(app.controls(for: token).buttons["update"].waitForNonExistence(timeout: 30))
        waitForInstall(of: token, in: app)
        // The page lists the new styles without being left and reopened.
        let listed = NSPredicate { _, _ in styles.count > stylesBefore }
        let grew = XCTNSPredicateExpectation(predicate: listed, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [grew], timeout: 30), .completed,
                       "the page still lists \(stylesBefore) styles after the update")

        app.terminate()
        app.launch()
        app.openCask(token)
        XCTAssertTrue(app.controls(for: token).buttons["uninstall"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.controls(for: token).buttons["update"].exists)
    }

    /// Installs the cask the way Shortcuts and Siri do, through InstallFontIntent, which opens the cask's page
    /// for the consent sheet and the download. Uninstalls it first if an earlier test left it installed, then
    /// relaunches, so the shortcut starts from the gallery.
    @MainActor
    func testShortcutInstallsCask() async throws {
        let app = XCUIApplication.typecask()
        app.launch()
        app.openCask(token)
        if app.controls(for: token).buttons["uninstall"].waitForExistence(timeout: 10) {
            app.controls(for: token).buttons["uninstall"].tap()
            XCTAssertTrue(app.controls(for: token).buttons["install"].waitForExistence(timeout: 30))
        }
        app.terminate()
        app.launch()

        let definitions = IntentDefinitions(bundleIdentifier: "org.marquard.Typecask")
        let fonts = definitions.entities["FontEntity"]
        let intent = definitions.intents["InstallFontIntent"].makeIntent(font: fonts.makeReference(identifier: token))
        let run = Task.detached { try await intent.run() }
        waitForInstall(of: token, in: app)
        // A returned entity carries its properties but not its ID, so it's checked by name.
        let installed: String = try await run.value.value.name
        let found = try await fonts.entities(identifiers: [token])
        let expected: String = try XCTUnwrap(found.first).name
        XCTAssertEqual(installed, expected)
    }

    /// Installs the cask from its card's menu, without opening its page, then uninstalls it the same way. A paired
    /// Nerd Font version's items say so, on its plain cask's card. Run it on its own cask: the card shows one
    /// badge for both versions, so the other mustn't be installed.
    @MainActor
    func testCardMenuInstallsAndUninstallsCask() {
        let app = XCUIApplication.typecask()
        app.launch()
        let card = app.findCask(token)
        let isNerdVersion = !card.identifier.hasPrefix("\(token) ") && card.identifier != token
        let install = isNerdVersion ? "Install Nerd Font" : "Install"
        let uninstall = isNerdVersion ? "Uninstall Nerd Font" : "Uninstall"
        if card.value as? String == "Installed" {
            card.press(forDuration: 1)
            app.buttons[uninstall].tap()
            XCTAssertTrue(waitForValue(nil, of: card))
        }

        card.press(forDuration: 1)
        app.buttons[install].tap()
        waitForInstall(of: token, in: app) { card.value as? String == "Installed" }

        card.press(forDuration: 1)
        XCTAssertFalse(app.buttons[install].exists)
        app.buttons[uninstall].tap()
        XCTAssertTrue(waitForValue(nil, of: card))
    }

    /// A paired Nerd Font version installs from its own section of its plain cask's page, leaving the plain cask
    /// alone, and the card's one badge then says the family is installed. Uninstalls it again after.
    @MainActor
    func testNerdFontVersionInstallsFromPairedPage() {
        let nerdVersion = "font-departure-mono-nerd-font"
        let app = XCUIApplication.typecask()
        app.launch()
        let card = app.findCask(nerdVersion)
        XCTAssertEqual(card.identifier, "font-departure-mono \(nerdVersion)")
        card.tap()
        let nerdControls = app.controls(for: nerdVersion)
        if nerdControls.buttons["uninstall"].waitForExistence(timeout: 10) {
            nerdControls.buttons["uninstall"].tap()
        }
        XCTAssertTrue(nerdControls.buttons["install"].waitForExistence(timeout: 30))
        let plainInstalled = app.controls(for: "font-departure-mono").buttons["uninstall"].exists

        nerdControls.buttons["install"].tap()
        waitForInstall(of: nerdVersion, in: app)
        XCTAssertEqual(app.controls(for: "font-departure-mono").buttons["uninstall"].exists, plainInstalled)

        app.terminate()
        app.launch()
        let relaunchedCard = app.findCask(nerdVersion)
        XCTAssertTrue(waitForValue("Installed", of: relaunchedCard))
        relaunchedCard.tap()
        XCTAssertTrue(nerdControls.buttons["uninstall"].waitForExistence(timeout: 10))
        nerdControls.buttons["uninstall"].tap()
        XCTAssertTrue(nerdControls.buttons["install"].waitForExistence(timeout: 30))
    }

    /// ⌘D installs the cask whose page is showing, from the File menu, and does nothing once it's installed.
    @MainActor
    func testKeyboardInstallsCask() {
        let app = XCUIApplication.typecask()
        app.launch()
        app.openCask(token)
        if app.controls(for: token).buttons["uninstall"].waitForExistence(timeout: 10) {
            app.controls(for: token).buttons["uninstall"].tap()
            XCTAssertTrue(app.controls(for: token).buttons["install"].waitForExistence(timeout: 30))
        }
        app.typeKey("d", modifierFlags: .command)
        waitForInstall(of: token, in: app)
        app.typeKey("d", modifierFlags: .command)
        XCTAssertFalse(app.controls(for: token).buttons["uninstall"].waitForNonExistence(timeout: 3))
    }

    /// "Install this font with Typecask" on a font's page: given no font, the intent installs the one showing.
    @MainActor
    func testShortcutInstallsCaskOnScreen() async throws {
        let app = XCUIApplication.typecask()
        app.launch()
        app.openCask(token)
        if app.controls(for: token).buttons["uninstall"].waitForExistence(timeout: 10) {
            app.controls(for: token).buttons["uninstall"].tap()
            XCTAssertTrue(app.controls(for: token).buttons["install"].waitForExistence(timeout: 30))
        }

        let definitions = IntentDefinitions(bundleIdentifier: "org.marquard.Typecask")
        let intent = definitions.intents["InstallFontIntent"].makeIntent()
        let run = Task.detached { try await intent.run() }
        waitForInstall(of: token, in: app)
        let installed: String = try await run.value.value.name
        let found = try await definitions.entities["FontEntity"].entities(identifiers: [token])
        let expected: String = try XCTUnwrap(found.first).name
        XCTAssertEqual(installed, expected)
    }

    /// A cask whose primary face iOS already has under the same PostScript name can't be registered (Core Text
    /// error 305, duplicated name), so the app says it's built in instead of offering an Install that fails.
    @MainActor
    func testCaskBuiltIntoIOSOffersNoInstall() {
        let app = XCUIApplication.typecask()
        app.launch()
        app.openCask("font-noto-sans-armenian")
        XCTAssertTrue(app.staticTexts["Built into iOS"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["install"].exists)
    }

    /// Opens the cask's license, which the app inflates from Licenses.deflate when it's first shown.
    @MainActor
    func testLicenseShows() {
        let app = XCUIApplication.typecask()
        app.launch()
        app.openCask(token)
        // Not the License in the index beside a wide page, which only scrolls to it.
        let disclosure = app.buttons
            .matching(NSPredicate(format: "label == 'License' AND NOT (identifier BEGINSWITH 'index.')")).firstMatch
        // At the end of the page, after the full specimen an installed cask's page shows: every style, passage and
        // character, which the lazy page builds only as they near.
        // On screen by its frame: asking a button laid out below the screen whether it's hittable fails the test.
        let window = app.windows.firstMatch
        for _ in 0..<60 where !(disclosure.exists && window.frame.insetBy(dx: 0, dy: 100).contains(disclosure.frame)) {
            app.swipeUp()
        }
        disclosure.tap()
        let license = app.staticTexts["licenseText"]
        XCTAssertTrue(license.waitForExistence(timeout: 10))
        XCTAssertGreaterThan(license.label.count, 100)
    }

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

    /// Waits for a card's status, which VoiceOver reads as its value: nil, or empty, for an available cask.
    @MainActor
    private func waitForValue(_ value: String?, of card: XCUIElement, timeout: TimeInterval = 30) -> Bool {
        let deadline = Date.now.addingTimeInterval(timeout)
        while Date.now < deadline {
            let current = (card.value as? String).flatMap { $0.isEmpty ? nil : $0 }
            if current == value {
                return true
            }
            _ = card.waitForNonExistence(timeout: 1)
        }
        return false
    }
}

extension InstallTests {
    /// Reopening an installed cask's page doesn't offer to install it again while the app is still finding out.
    @MainActor
    func testInstalledCaskNeverOffersInstallAtLaunch() {
        let token = ProcessInfo.processInfo.environment["TYPECASK_CASK"] ?? "font-departure-mono"
        let app = XCUIApplication.typecask()
        app.launch()
        app.openCask(token)
        let controls = app.controls(for: token)
        if controls.buttons["install"].waitForExistence(timeout: 5) {
            controls.buttons["install"].tap()
            waitForInstall(of: token, in: app)
        }

        app.terminate()
        app.launchEnvironment["TYPECASK_SLOW_SCAN"] = "1"
        app.launchArguments += ["-lastPage", "collection:allFonts|font:\(token)"]
        app.launch()
        let install = controls.buttons["install"]
        XCTAssertTrue(install.waitForExistence(timeout: 10), "the scan finished before the page was seen")
        XCTAssertFalse(install.isEnabled, "offers to install an installed font")
        XCTAssertTrue(controls.buttons["uninstall"].waitForExistence(timeout: 15))
    }
}
