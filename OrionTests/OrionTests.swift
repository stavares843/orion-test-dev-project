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
        let loaded = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in !self.sut.webView.isLoading }, object: nil)
        wait(for: [loaded], timeout: 10)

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
        let loaded = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in !self.sut.webView.isLoading }, object: nil)
        wait(for: [loaded], timeout: 10)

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

    func testCreatesWebViewWhenLoaded() {
        let controller = TopSitesViewController(extensionFileURL: URL(fileURLWithPath: "/tmp/test.xpi"))
        controller.loadViewIfNeeded()
        XCTAssertNotNil(controller.webView)
        XCTAssertEqual(controller.title, "Top Sites")
    }
}
