import XCTest

final class DeepLinkTests: XCTestCase {
    /// typecask://font/TOKEN opens the font's page, with or without the token's font-, over whatever was showing.
    @MainActor
    func testSchemeOpensTheFontsPage() {
        let app = XCUIApplication.typecask()
        app.launch()
        XCTAssertTrue(app.buttons["sortOrder"].waitForExistence(timeout: 30))
        app.open(URL(string: "typecask://font/fira-code")!)
        XCTAssertTrue(app.navigationBars["Fira Code"].waitForExistence(timeout: 10))
        app.open(URL(string: "typecask://font/font-roboto")!)
        XCTAssertTrue(app.navigationBars["Roboto"].waitForExistence(timeout: 10))
    }

    /// typecask://start/SLUG opens the article over Start Here, and typecask://start opens Start Here itself.
    @MainActor
    func testSchemeOpensAnArticle() {
        let app = XCUIApplication.typecask()
        app.launch()
        XCTAssertTrue(app.buttons["sortOrder"].waitForExistence(timeout: 30))
        app.open(URL(string: "typecask://start/workhorses")!)
        XCTAssertTrue(app.navigationBars["Workhorses"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.descendants(matching: .any)["specimen-font-inter"].waitForExistence(timeout: 10))
        app.open(URL(string: "typecask://start")!)
        XCTAssertTrue(app.buttons["article-workhorses"].waitForExistence(timeout: 10))
    }

    /// typecask.app's pages, as Share sends them and a universal link opens them, each over whatever was showing.
    /// `open` hands the app the URL itself, so this doesn't wait on Apple's CDN fetching the site's association file.
    @MainActor
    func testSitePagesOpenInTheApp() {
        let app = XCUIApplication.typecask()
        app.launch()
        XCTAssertTrue(app.buttons["sortOrder"].waitForExistence(timeout: 30))
        let pages = [
            ("https://typecask.app/fonts/lexend/", "Lexend"),
            ("https://typecask.app/start/workhorses/", "Workhorses"),
            ("https://typecask.app/styles/fixed-width/", "Fixed Width"),
            ("https://typecask.app/styles/nerd-fonts/", "Nerd Fonts"),
            ("https://typecask.app/styles/old-style/", "Old Style"),
            ("https://typecask.app/styles/inline-shaded/", "Inline & Shaded"),
            ("https://typecask.app/foundries/impallari-type/", "Impallari Type"),
            ("https://typecask.app/designers/", "Designers"),
            ("https://typecask.app/fonts/", "All Fonts")
        ]
        for (url, title) in pages {
            app.open(URL(string: url)!)
            XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 10), "\(url) didn't open \(title)")
        }
    }

    /// A font's page for a font this build doesn't have, as the site lists a newer catalog's, searches for it.
    @MainActor
    func testUnknownFontSearches() {
        let app = XCUIApplication.typecask()
        app.launch()
        XCTAssertTrue(app.buttons["sortOrder"].waitForExistence(timeout: 30))
        app.open(URL(string: "https://typecask.app/fonts/no-such-typeface/")!)
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        XCTAssertEqual(field.value as? String, "no such typeface")
    }
}
