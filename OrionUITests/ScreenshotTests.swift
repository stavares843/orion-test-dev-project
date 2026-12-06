import XCTest

/// Captures the README screenshots. Needs network access to addons.mozilla.org, so it is
/// not part of the normal test run. Run it with the "Screenshots" workflow or from Xcode.
final class ScreenshotTests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testCaptureReadmeScreenshots() throws {
        let app = XCUIApplication()
        app.launch()

        // 1. Browser with the add-on page and the relabeled install button.
        let addButton = app.webViews.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS 'Add to Orion'")).firstMatch
        XCTAssertTrue(addButton.waitForExistence(timeout: 60), "AMO page or install button did not load")
        sleep(3) // let images and fonts settle
        capture(app, name: "01-browser")

        // 2. Install sheet.
        addButton.tap()
        let install = app.buttons["Install"]
        XCTAssertTrue(install.waitForExistence(timeout: 15), "Install sheet did not appear")
        sleep(1)
        capture(app, name: "02-install-sheet")

        // 3. Native Top Sites grid after the download finishes.
        install.tap()
        let grid = app.collectionViews["topSitesCollection"]
        XCTAssertTrue(grid.waitForExistence(timeout: 60), "Top Sites did not appear")
        sleep(2)
        capture(app, name: "03-top-sites")
    }

    private func capture(_ app: XCUIApplication, name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
