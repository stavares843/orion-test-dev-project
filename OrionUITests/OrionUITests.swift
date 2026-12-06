import XCTest

final class OrionUITests: XCTestCase {

    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launch()
    }

    override func tearDownWithError() throws {
        app = nil
    }

    func testBrowserChromeIsVisible() {
        XCTAssertTrue(app.textFields["urlTextField"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Back"].exists)
        XCTAssertTrue(app.buttons["New Tab"].exists)
        XCTAssertTrue(app.tabBars.buttons["Browser"].exists)
    }

    func testNewTabPushesAnotherBrowser() {
        app.buttons["New Tab"].tap()
        XCTAssertTrue(app.navigationBars.buttons.firstMatch.waitForExistence(timeout: 5))
    }
}
