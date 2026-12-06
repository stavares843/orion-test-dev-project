import XCTest
import WebKit

@testable import Orion

final class BrowserViewControllerTests: XCTestCase {

    private var sut: BrowserViewController!

    override func setUp() {
        super.setUp()
        // No start URL so the tests do not depend on the network.
        sut = BrowserViewController(startURL: nil)
        sut.loadViewIfNeeded()
    }

    override func tearDown() {
        sut = nil
        super.tearDown()
    }

    func testScriptRenamesOnlyTheInstallButton() {
        let html = """
            <html><body>
            <a class="Button Button--action AMInstallButton-button" href="https://addons.mozilla.org/firefox/downloads/file/1/a.xpi">Add to Firefox</a>
            <a class="Button Button--action ContributeCard-button" href="https://example.com/donate">Donate</a>
            </body></html>
            """
        sut.webView.loadHTMLString(html, baseURL: URL(string: "https://addons.mozilla.org/en-US/firefox/addon/x/"))
        // Wait for the navigation delegate to update the field, not for isLoading, which can stay true in a headless test.
        let shown = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            self.sut.urlTextField.text?.hasSuffix("example.com") == true
        }, object: nil)
        wait(for: [shown], timeout: 15)

        let evaluated = expectation(description: "javascript evaluated")
        let script = "[document.querySelector('.AMInstallButton-button').textContent, document.querySelector('.ContributeCard-button').textContent].join('|')"
        sut.webView.evaluateJavaScript(script) { result, error in
            XCTAssertNil(error)
            XCTAssertEqual(result as? String, "+ Add to Orion|Donate")
            evaluated.fulfill()
        }
        wait(for: [evaluated], timeout: 10)
    }

    func testUsesFirefoxDesktopUserAgent() {
        XCTAssertEqual(sut.webView.customUserAgent, BrowserViewController.firefoxUserAgent)
        XCTAssertTrue(BrowserViewController.firefoxUserAgent.contains("Firefox/"))
    }

    func testInstallButtonScriptIsInjectedAtDocumentEnd() {
        let scripts = sut.webView.configuration.userContentController.userScripts
        XCTAssertTrue(scripts.contains { $0.source == BrowserViewController.installButtonScript && $0.injectionTime == .atDocumentEnd })
    }

    func testMessageHandlerIsRegisteredBeforeAnyPageLoads() {
        sut.webView.loadHTMLString("<html><body></body></html>", baseURL: nil)
        // Wait for the navigation delegate to update the field, not for isLoading, which can stay true in a headless test.
        let shown = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            self.sut.urlTextField.text?.hasSuffix("example.com") == true
        }, object: nil)
        wait(for: [shown], timeout: 15)

        let evaluated = expectation(description: "javascript evaluated")
        let script = "typeof window.webkit.messageHandlers.\(BrowserViewController.messageHandlerName).postMessage"
        sut.webView.evaluateJavaScript(script) { result, error in
            XCTAssertNil(error)
            XCTAssertEqual(result as? String, "function")
            evaluated.fulfill()
        }
        wait(for: [evaluated], timeout: 10)
    }

    func testViewControllerIsReleased() {
        weak var weakController: BrowserViewController?
        autoreleasepool {
            let controller = BrowserViewController(startURL: nil)
            controller.loadViewIfNeeded()
            weakController = controller
        }
        XCTAssertNil(weakController, "BrowserViewController leaked (message handler retain cycle?)")
    }

    func testTypedAddressLoadsWithHTTPSDefault() {
        sut.urlTextField.text = "example.com"
        XCTAssertTrue(sut.textFieldShouldReturn(sut.urlTextField))
        // WebKit normalizes the URL (adds a trailing slash), so compare scheme and host.
        XCTAssertEqual(sut.webView.url?.scheme, "https")
        XCTAssertEqual(sut.webView.url?.host, "example.com")
    }

    func testNormalizedURL() {
        XCTAssertEqual(BrowserViewController.normalizedURL(from: "apple.com")?.absoluteString, "https://apple.com")
        XCTAssertEqual(BrowserViewController.normalizedURL(from: "  apple.com/mac ")?.absoluteString, "https://apple.com/mac")
        XCTAssertEqual(BrowserViewController.normalizedURL(from: "http://example.com")?.absoluteString, "http://example.com")
        XCTAssertEqual(BrowserViewController.normalizedURL(from: "https://addons.mozilla.org/en-US/firefox/")?.absoluteString, "https://addons.mozilla.org/en-US/firefox/")
        XCTAssertNil(BrowserViewController.normalizedURL(from: ""))
        XCTAssertNil(BrowserViewController.normalizedURL(from: "not a url"))
        XCTAssertNil(BrowserViewController.normalizedURL(from: "javascript:alert(1)"))
    }

    func testOnlyHTTPSAddonsMozillaXpiURLsAreAllowed() {
        func allowed(_ string: String) -> Bool {
            BrowserViewController.isAllowedExtensionURL(URL(string: string)!)
        }
        XCTAssertTrue(allowed("https://addons.mozilla.org/firefox/downloads/file/4273205/top_sites_button-1.6.xpi"))
        XCTAssertTrue(allowed(BrowserViewController.fallbackExtensionURL.absoluteString))
        XCTAssertFalse(allowed("http://addons.mozilla.org/firefox/downloads/file/1/a.xpi"))
        XCTAssertFalse(allowed("https://evil.example/a.xpi"))
        XCTAssertFalse(allowed("https://addons.mozilla.org.evil.example/a.xpi"))
        XCTAssertFalse(allowed("https://addons.mozilla.org/en-US/firefox/addon/top-sites-button/"))
        XCTAssertFalse(allowed("file:///etc/passwd.xpi"))
    }

    func testMoveDownloadedExtensionUsesXpiNameAndReplacesExistingFile() throws {
        let name = "orion-test-\(UUID().uuidString).xpi"
        let first = try makeTemporaryFile(contents: "one")
        let second = try makeTemporaryFile(contents: "two")

        let installed = try BrowserViewController.moveDownloadedExtension(from: first, suggestedName: name)
        defer { try? FileManager.default.removeItem(at: installed) }
        XCTAssertEqual(installed.lastPathComponent, name)

        let replaced = try BrowserViewController.moveDownloadedExtension(from: second, suggestedName: name)
        XCTAssertEqual(replaced, installed)
        XCTAssertEqual(try String(contentsOf: replaced, encoding: .utf8), "two")
    }

    func testMoveDownloadedExtensionAddsXpiExtension() throws {
        let file = try makeTemporaryFile(contents: "x")
        let installed = try BrowserViewController.moveDownloadedExtension(from: file, suggestedName: "orion-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: installed) }
        XCTAssertEqual(installed.pathExtension, "xpi")
    }

    func testHTTPErrorResponseIsNotInstalled() throws {
        let file = try makeTemporaryFile(contents: "<html>Not Found</html>")
        defer { try? FileManager.default.removeItem(at: file) }
        let url = URL(string: "https://addons.mozilla.org/firefox/downloads/file/1/missing.xpi")!
        let response = HTTPURLResponse(url: url, statusCode: 404, httpVersion: nil, headerFields: nil)
        let result = BrowserViewController.installResult(location: file, response: response, error: nil, fallbackName: "missing.xpi")
        XCTAssertThrowsError(try result.get())
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
    }

    func testSuccessfulResponseIsInstalled() throws {
        let file = try makeTemporaryFile(contents: "xpi")
        let url = URL(string: "https://addons.mozilla.org/firefox/downloads/file/1/ok.xpi")!
        let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)
        let name = "orion-test-\(UUID().uuidString).xpi"
        let installed = try BrowserViewController.installResult(location: file, response: response, error: nil, fallbackName: name).get()
        defer { try? FileManager.default.removeItem(at: installed) }
        XCTAssertEqual(try String(contentsOf: installed, encoding: .utf8), "xpi")
    }

    func testSecondInstallIsIgnoredWhileOneIsRunning() {
        let url = URL(string: "https://127.0.0.1:9/orion-test.xpi")!
        XCTAssertTrue(sut.installExtension(from: url))
        XCTAssertTrue(sut.isInstalling)
        XCTAssertFalse(sut.installExtension(from: url))
    }

    func testDisplayHostShowsOnlyTheHost() {
        XCTAssertEqual(BrowserViewController.displayHost(for: URL(string: "https://addons.mozilla.org/en-US/firefox/addon/top-sites-button/")), "addons.mozilla.org")
        XCTAssertEqual(BrowserViewController.displayHost(for: URL(string: "http://Example.COM/path?q=1")), "example.com")
        XCTAssertEqual(BrowserViewController.displayHost(for: nil), "")
    }

    func testAddressFieldShowsHostAfterLoading() {
        sut.webView.loadHTMLString("<html><body></body></html>", baseURL: URL(string: "https://example.com/some/page"))
        // Wait for the navigation delegate to update the field, not for isLoading, which can stay true in a headless test.
        let shown = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            self.sut.urlTextField.text?.hasSuffix("example.com") == true
        }, object: nil)
        wait(for: [shown], timeout: 15)
        XCTAssertTrue(sut.urlTextField.text?.hasSuffix("example.com") == true)
        XCTAssertFalse(sut.urlTextField.text?.contains("/some/page") == true)
    }

    func testSearchURLForNonAddressInput() {
        XCTAssertEqual(BrowserViewController.searchURL(for: " top sites ")?.absoluteString, "https://duckduckgo.com/?q=top%20sites")
        XCTAssertNil(BrowserViewController.searchURL(for: "  "))
    }

    func testInstallRequestReadsURLAndName() {
        let url = "https://addons.mozilla.org/firefox/downloads/file/1/a.xpi"
        let request = BrowserViewController.installRequest(from: ["url": url, "name": " Top Sites Button "])
        XCTAssertEqual(request?.url.absoluteString, url)
        XCTAssertEqual(request?.name, "Top Sites Button")
        XCTAssertNil(BrowserViewController.installRequest(from: ["url": url, "name": ""])?.name)
        XCTAssertEqual(BrowserViewController.installRequest(from: url)?.url.absoluteString, url)
        XCTAssertNil(BrowserViewController.installRequest(from: ["name": "No URL"]))
        XCTAssertNil(BrowserViewController.installRequest(from: 42))
    }

    func testInstallSheetTitleAndSubtitle() {
        let url = BrowserViewController.fallbackExtensionURL
        XCTAssertEqual(InstallSheetViewController(extensionURL: url, addonName: nil).addonName, "Top Sites Button")
        XCTAssertEqual(InstallSheetViewController(extensionURL: url, addonName: "Other").addonName, "Other")
        XCTAssertEqual(InstallSheetViewController.subtitle(fileSize: nil), "From addons.mozilla.org")
        XCTAssertTrue(InstallSheetViewController.subtitle(fileSize: 2_048).hasPrefix("From addons.mozilla.org · "))
    }

    private func makeTemporaryFile(contents: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".tmp")
        try contents.write(to: url, atomically: true, encoding: .utf8)
        return url
    }
}

final class TopSitesViewControllerTests: XCTestCase {

    func testDeallocatesWithoutLoadingView() {
        weak var weakController: TopSitesViewController?
        autoreleasepool {
            let controller = TopSitesViewController(extensionFileURL: URL(fileURLWithPath: "/tmp/test.xpi"))
            weakController = controller
        }
        XCTAssertNil(weakController)
    }

    func testShowsTenSitesWhenLoaded() throws {
        let controller = TopSitesViewController(extensionFileURL: URL(fileURLWithPath: "/tmp/test.xpi"), addonName: "Top Sites Button")
        controller.loadViewIfNeeded()
        let collectionView = try XCTUnwrap(controller.collectionView)
        XCTAssertEqual(collectionView.numberOfSections, 1)
        XCTAssertEqual(collectionView.numberOfItems(inSection: 0), 10)
        XCTAssertEqual(TopSitesViewController.sites.count, 10)
    }

    func testTileLabelDropsWwwAndTopLevelDomain() {
        let labels = TopSitesViewController.sites.map(TopSitesViewController.tileLabel(for:))
        XCTAssertEqual(labels, ["google", "youtube", "facebook", "wikipedia", "twitter",
                                "amazon", "reddit", "instagram", "netflix", "linkedin"])
        XCTAssertEqual(TopSitesViewController.tileLabel(for: URL(string: "https://news.ycombinator.com")!), "news.ycombinator")
        XCTAssertEqual(TopSitesViewController.tileLabel(for: URL(string: "http://localhost:8080")!), "localhost")
    }
}
