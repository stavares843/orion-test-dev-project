import UIKit
import WebKit

/// Forwards script messages to a weakly held handler. WKUserContentController retains
/// its message handlers strongly, so registering the view controller directly would leak it.
final class WeakScriptMessageHandler: NSObject, WKScriptMessageHandler {
    weak var delegate: WKScriptMessageHandler?

    init(delegate: WKScriptMessageHandler) {
        self.delegate = delegate
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        delegate?.userContentController(userContentController, didReceive: message)
    }
}

class BrowserViewController: UIViewController, WKNavigationDelegate, UITextFieldDelegate, WKScriptMessageHandler {

    static let messageHandlerName = "installExtension"

    /// Desktop Firefox user agent so addons.mozilla.org shows the "Add to Firefox" button.
    static let firefoxUserAgent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:161.0) Gecko/20100101 Firefox/161.0"

    static let defaultStartURL = URL(string: "https://addons.mozilla.org/en-US/firefox/addon/top-sites-button/")!

    /// Used when the install button on the page has no direct .xpi link.
    static let fallbackExtensionURL = URL(string: "https://addons.mozilla.org/firefox/downloads/latest/top-sites-button/latest.xpi")!

    /// Hooks the AMO install button (it can render late, so a MutationObserver retries)
    /// and sends the .xpi URL to the app instead of letting the page handle the click.
    static let installButtonScript = """
        (function() {
            if (location.hostname !== 'addons.mozilla.org') { return; }
            // Not .Button--action: AMO also uses it for contribute and review buttons.
            var selector = '.AMInstallButton-button, .InstallButtonWrapper-download-link';
            function hook() {
                document.querySelectorAll(selector).forEach(function(button) {
                    if (button.dataset.orionHooked) { return; }
                    button.dataset.orionHooked = '1';
                    button.textContent = '+ Add to Orion';
                    button.addEventListener('click', function(event) {
                        event.preventDefault();
                        event.stopPropagation();
                        var href = button.href && button.href.indexOf('.xpi') !== -1 ? button.href : '\(fallbackExtensionURL.absoluteString)';
                        window.webkit.messageHandlers.\(messageHandlerName).postMessage(href);
                    }, true);
                });
            }
            hook();
            new MutationObserver(hook).observe(document.body, { childList: true, subtree: true });
        })();
        """

    private(set) var webView: WKWebView!
    private(set) var urlTextField: UITextField!
    private let startURL: URL?
    private(set) var isInstalling = false

    init(startURL: URL? = BrowserViewController.defaultStartURL) {
        self.startURL = startURL
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        self.startURL = BrowserViewController.defaultStartURL
        super.init(coder: coder)
    }

    deinit {
        webView?.configuration.userContentController.removeScriptMessageHandler(forName: Self.messageHandlerName)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground

        let contentController = WKUserContentController()
        contentController.add(WeakScriptMessageHandler(delegate: self), name: Self.messageHandlerName)
        contentController.addUserScript(WKUserScript(source: Self.installButtonScript, injectionTime: .atDocumentEnd, forMainFrameOnly: true))

        let configuration = WKWebViewConfiguration()
        configuration.userContentController = contentController

        webView = WKWebView(frame: .zero, configuration: configuration)
        webView.customUserAgent = Self.firefoxUserAgent
        webView.navigationDelegate = self
        webView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(webView)

        let bar = makeURLBar()
        view.addSubview(bar)

        let guide = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            webView.topAnchor.constraint(equalTo: guide.topAnchor),
            webView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            webView.bottomAnchor.constraint(equalTo: bar.topAnchor),

            bar.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 8),
            bar.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -8),
            bar.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor, constant: -8),
            bar.heightAnchor.constraint(equalToConstant: 36)
        ])

        if let startURL = startURL {
            webView.load(URLRequest(url: startURL))
        }
    }

    private func makeURLBar() -> UIStackView {
        let backButton = UIButton(type: .system)
        backButton.setImage(UIImage(systemName: "chevron.left"), for: .normal)
        backButton.accessibilityLabel = "Back"
        backButton.addTarget(self, action: #selector(goBack), for: .touchUpInside)

        let newTabButton = UIButton(type: .system)
        newTabButton.setImage(UIImage(systemName: "plus"), for: .normal)
        newTabButton.accessibilityLabel = "New Tab"
        newTabButton.addTarget(self, action: #selector(newTab), for: .touchUpInside)

        let textField = UITextField()
        textField.borderStyle = .roundedRect
        textField.placeholder = "Enter address"
        textField.keyboardType = .URL
        textField.autocapitalizationType = .none
        textField.autocorrectionType = .no
        textField.returnKeyType = .go
        textField.clearButtonMode = .whileEditing
        textField.accessibilityIdentifier = "urlTextField"
        textField.delegate = self
        urlTextField = textField

        backButton.setContentHuggingPriority(.required, for: .horizontal)
        newTabButton.setContentHuggingPriority(.required, for: .horizontal)

        let stack = UIStackView(arrangedSubviews: [backButton, textField, newTabButton])
        stack.axis = .horizontal
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        return stack
    }

    // MARK: - URL handling

    /// Turns user input like "apple.com" into a loadable URL by defaulting to https.
    static func normalizedURL(from input: String) -> URL? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !text.contains(" ") else { return nil }

        if let url = URL(string: text), let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme), url.host != nil {
            return url
        }
        guard let url = URL(string: "https://" + text), let host = url.host, host.contains(".") || host == "localhost" else {
            return nil
        }
        return url
    }

    // MARK: - Extension install (mock)

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        // The handler is visible to every page and frame in the web view, not only where the
        // user script runs, so only accept messages from the AMO main frame with an AMO .xpi URL.
        let origin = message.frameInfo.securityOrigin
        guard message.name == Self.messageHandlerName,
              message.frameInfo.isMainFrame,
              origin.protocol == "https", origin.host == Self.extensionHost,
              let urlString = message.body as? String,
              let url = URL(string: urlString),
              Self.isAllowedExtensionURL(url) else {
            return
        }
        installExtension(from: url)
    }

    static let extensionHost = "addons.mozilla.org"

    /// Only https .xpi downloads from addons.mozilla.org may be installed.
    static func isAllowedExtensionURL(_ url: URL) -> Bool {
        url.scheme?.lowercased() == "https"
            && url.host?.lowercased() == extensionHost
            && url.port == nil
            && url.pathExtension.lowercased() == "xpi"
    }

    /// Downloads the .xpi and stores it in Application Support/Extensions. This is a mock
    /// install: WebKit cannot run Firefox add-ons, so the app then shows a stand-in Top Sites page.
    /// Returns false when an install is already running, so repeated taps do not start
    /// parallel downloads that each push a Top Sites page.
    @discardableResult
    func installExtension(from extensionURL: URL) -> Bool {
        guard !isInstalling else { return false }
        isInstalling = true
        let task = URLSession.shared.downloadTask(with: extensionURL) { [weak self] location, response, error in
            let result = Self.installResult(location: location, response: response, error: error, fallbackName: extensionURL.lastPathComponent)

            DispatchQueue.main.async {
                guard let self = self else { return }
                self.isInstalling = false
                switch result {
                case .success(let fileURL):
                    self.showInstalledExtension(at: fileURL)
                case .failure(let error):
                    self.showError(title: "Install failed", error: error)
                }
            }
        }
        task.resume()
        return true
    }

    /// Turns a finished download into the installed file, rejecting HTTP errors so an
    /// error page is never saved as an .xpi.
    static func installResult(location: URL?, response: URLResponse?, error: Error?, fallbackName: String) -> Result<URL, Error> {
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            return .failure(URLError(.badServerResponse))
        }
        guard let location = location else {
            return .failure(error ?? URLError(.unknown))
        }
        return Result { try moveDownloadedExtension(from: location, suggestedName: response?.suggestedFilename ?? fallbackName) }
    }

    static func extensionsDirectory() throws -> URL {
        let support = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        return support.appendingPathComponent("Extensions", isDirectory: true)
    }

    /// Moves a downloaded file into the extensions folder, replacing any previous copy.
    static func moveDownloadedExtension(from location: URL, suggestedName: String) throws -> URL {
        let fileManager = FileManager.default
        let directory = try extensionsDirectory()
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)

        var name = (suggestedName as NSString).lastPathComponent
        if name.isEmpty { name = "extension" }
        if !name.lowercased().hasSuffix(".xpi") { name += ".xpi" }

        let destination = directory.appendingPathComponent(name)
        if fileManager.fileExists(atPath: destination.path) {
            try fileManager.removeItem(at: destination)
        }
        try fileManager.moveItem(at: location, to: destination)
        return destination
    }

    private func showInstalledExtension(at fileURL: URL) {
        let topSites = TopSitesViewController(extensionFileURL: fileURL)
        if let navigationController = navigationController {
            navigationController.pushViewController(topSites, animated: true)
        } else {
            present(UINavigationController(rootViewController: topSites), animated: true)
        }
    }

    private func showError(title: String, error: Error) {
        guard viewIfLoaded?.window != nil, presentedViewController == nil else { return }
        let alert = UIAlertController(title: title, message: error.localizedDescription, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }

    // MARK: - Actions

    @objc private func newTab() {
        navigationController?.pushViewController(BrowserViewController(), animated: true)
    }

    @objc private func goBack() {
        if webView.canGoBack {
            webView.goBack()
        }
    }

    // MARK: - WKNavigationDelegate

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        urlTextField.text = webView.url?.absoluteString
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        handleNavigationError(error)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        handleNavigationError(error)
    }

    private func handleNavigationError(_ error: Error) {
        // Cancelled loads (for example a new URL typed while loading) are not real failures.
        if (error as NSError).code == NSURLErrorCancelled { return }
        showError(title: "Could not load page", error: error)
    }

    // MARK: - UITextFieldDelegate

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        guard let url = Self.normalizedURL(from: textField.text ?? "") else {
            showError(title: "Invalid address", error: URLError(.badURL))
            return false
        }
        webView.load(URLRequest(url: url))
        textField.resignFirstResponder()
        return true
    }
}
