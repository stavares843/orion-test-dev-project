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
                        // The add-on title is "<name>" followed by a "by <author>" span.
                        var title = document.querySelector('.AddonTitle');
                        var name = title && title.firstChild ? title.firstChild.textContent.trim() : '';
                        window.webkit.messageHandlers.\(messageHandlerName).postMessage({ url: href, name: name });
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
        view.backgroundColor = Theme.background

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

        // The bar floats above the safe area and follows the keyboard when it appears.
        let guide = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            webView.topAnchor.constraint(equalTo: guide.topAnchor),
            webView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            webView.bottomAnchor.constraint(equalTo: bar.topAnchor, constant: -10),

            bar.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 12),
            bar.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -12),
            bar.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor, constant: -10),
            bar.heightAnchor.constraint(equalToConstant: Self.barHeight)
        ])

        if let startURL = startURL {
            webView.load(URLRequest(url: startURL))
        }
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        // The lock icon is an image in the text, so redraw it for light or dark mode.
        updateAddressDisplay()
    }

    private static let barHeight: CGFloat = 48

    private func makeURLBar() -> UIStackView {
        let backButton = makeBarButton(systemImage: "chevron.left", label: "Back", action: #selector(goBack))
        let newTabButton = makeBarButton(systemImage: "plus", label: "New Tab", action: #selector(newTab))

        let textField = UITextField()
        Theme.styleCard(textField)
        textField.textAlignment = .center
        textField.font = .systemFont(ofSize: 16, weight: .medium)
        textField.textColor = Theme.text
        textField.tintColor = Theme.accent
        textField.attributedPlaceholder = NSAttributedString(
            string: "Search or enter address",
            attributes: [.foregroundColor: Theme.secondaryText]
        )
        textField.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 12, height: Self.barHeight))
        textField.leftViewMode = .always
        // Matching padding on the right keeps the host centered; the clear button replaces it while editing.
        textField.rightView = UIView(frame: CGRect(x: 0, y: 0, width: 12, height: Self.barHeight))
        textField.rightViewMode = .unlessEditing
        textField.keyboardType = .webSearch
        textField.autocapitalizationType = .none
        textField.autocorrectionType = .no
        textField.returnKeyType = .go
        textField.clearButtonMode = .whileEditing
        textField.accessibilityIdentifier = "urlTextField"
        textField.delegate = self
        urlTextField = textField

        let stack = UIStackView(arrangedSubviews: [backButton, textField, newTabButton])
        stack.axis = .horizontal
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        return stack
    }

    private func makeBarButton(systemImage: String, label: String, action: Selector) -> UIButton {
        let button = UIButton(type: .system)
        Theme.styleCard(button)
        button.tintColor = Theme.text
        let symbol = UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold)
        button.setImage(UIImage(systemName: systemImage, withConfiguration: symbol), for: .normal)
        button.accessibilityLabel = label
        button.addTarget(self, action: action, for: .touchUpInside)
        NSLayoutConstraint.activate([
            button.widthAnchor.constraint(equalToConstant: Self.barHeight),
            button.heightAnchor.constraint(equalToConstant: Self.barHeight)
        ])
        return button
    }

    // MARK: - Address display

    /// What the address bar shows while not editing: only the host, like "addons.mozilla.org".
    static func displayHost(for url: URL?) -> String {
        url?.host?.lowercased() ?? ""
    }

    /// Shows the host (with a lock for https) while not editing. While editing the full URL is shown.
    private func updateAddressDisplay() {
        guard let textField = urlTextField, !textField.isEditing else { return }
        let url = webView.url
        let host = Self.displayHost(for: url)
        guard !host.isEmpty else {
            textField.text = nil
            return
        }

        let text = NSMutableAttributedString()
        let lockConfig = UIImage.SymbolConfiguration(pointSize: 12, weight: .semibold)
        if url?.scheme?.lowercased() == "https",
           let lock = UIImage(systemName: "lock.fill", withConfiguration: lockConfig)?
            .withTintColor(Theme.secondaryText.resolvedColor(with: traitCollection), renderingMode: .alwaysOriginal) {
            let attachment = NSTextAttachment()
            attachment.image = lock
            text.append(NSAttributedString(attachment: attachment))
            text.append(NSAttributedString(string: " "))
        }
        text.append(NSAttributedString(string: host))
        text.addAttributes([.font: textField.font ?? .systemFont(ofSize: 16), .foregroundColor: Theme.text],
                           range: NSRange(location: 0, length: text.length))
        textField.attributedText = text
        textField.textAlignment = .center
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

    /// Anything that is not an address is searched, as the placeholder promises.
    static func searchURL(for input: String) -> URL? {
        let query = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return nil }
        var components = URLComponents(string: "https://duckduckgo.com/")
        components?.queryItems = [URLQueryItem(name: "q", value: query)]
        return components?.url
    }

    // MARK: - Extension install (mock)

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        // The handler is visible to every page and frame in the web view, not only where the
        // user script runs, so only accept messages from the AMO main frame with an AMO .xpi URL.
        let origin = message.frameInfo.securityOrigin
        guard message.name == Self.messageHandlerName,
              message.frameInfo.isMainFrame,
              origin.protocol == "https", origin.host == Self.extensionHost,
              let request = Self.installRequest(from: message.body),
              Self.isAllowedExtensionURL(request.url) else {
            return
        }
        installExtension(from: request.url, name: request.name)
    }

    /// Reads the message body: `{ url, name }` from the user script, or a bare URL string.
    static func installRequest(from body: Any) -> (url: URL, name: String?)? {
        let dictionary = body as? [String: Any]
        guard let urlString = dictionary?["url"] as? String ?? body as? String,
              let url = URL(string: urlString) else {
            return nil
        }
        let name = (dictionary?["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let name = name, !name.isEmpty, name.count <= 80 else { return (url, nil) }
        return (url, name)
    }

    static let extensionHost = "addons.mozilla.org"

    /// Only https .xpi downloads from addons.mozilla.org may be installed.
    static func isAllowedExtensionURL(_ url: URL) -> Bool {
        url.scheme?.lowercased() == "https"
            && url.host?.lowercased() == extensionHost
            && url.port == nil
            && url.pathExtension.lowercased() == "xpi"
    }

    /// Asks in a bottom sheet before downloading the .xpi into Application Support/Extensions.
    /// This is a mock install: WebKit cannot run Firefox add-ons, so the app then shows a
    /// stand-in Top Sites page. Returns false when an install is already in progress, so
    /// repeated taps do not open more sheets or start parallel downloads.
    @discardableResult
    func installExtension(from extensionURL: URL, name: String? = nil) -> Bool {
        guard !isInstalling, presentedViewController == nil else { return false }
        isInstalling = true
        let sheet = InstallSheetViewController(extensionURL: extensionURL, addonName: name)
        let addonName = sheet.addonName
        sheet.onFinish = { [weak self] fileURL in
            guard let self = self else { return }
            self.isInstalling = false
            if let fileURL = fileURL {
                self.showInstalledExtension(at: fileURL, name: addonName)
            }
        }
        present(sheet, animated: true)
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

    private func showInstalledExtension(at fileURL: URL, name: String) {
        let topSites = TopSitesViewController(extensionFileURL: fileURL, addonName: name)
        topSites.onOpenSite = { [weak self] url in
            self?.webView.load(URLRequest(url: url))
        }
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
        updateAddressDisplay()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        updateAddressDisplay()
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

    func textFieldDidBeginEditing(_ textField: UITextField) {
        textField.text = webView.url?.absoluteString
        DispatchQueue.main.async { textField.selectAll(nil) }
    }

    func textFieldDidEndEditing(_ textField: UITextField) {
        updateAddressDisplay()
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        let input = textField.text ?? ""
        guard let url = Self.normalizedURL(from: input) ?? Self.searchURL(for: input) else {
            showError(title: "Invalid address", error: URLError(.badURL))
            return false
        }
        webView.load(URLRequest(url: url))
        textField.resignFirstResponder()
        return true
    }
}
