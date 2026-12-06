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
