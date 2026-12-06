import UIKit

/// Downloads one add-on file with progress and saves it to the extensions folder.
final class ExtensionDownloader: NSObject, URLSessionDownloadDelegate {

    var onProgress: ((_ written: Int64, _ expected: Int64) -> Void)?
    var onComplete: ((Result<URL, Error>) -> Void)?

    private var session: URLSession?
    private var result: Result<URL, Error>?

    func start(url: URL) {
        cancel()
        result = nil
        // The session retains its delegate until it is invalidated in finish or cancel.
        let session = URLSession(configuration: .default, delegate: self, delegateQueue: .main)
        self.session = session
        session.downloadTask(with: url).resume()
    }

    func cancel() {
        session?.invalidateAndCancel()
        session = nil
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard session === self.session else { return }
        onProgress?(totalBytesWritten, totalBytesExpectedToWrite)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        // The temporary file is deleted when this method returns, so move it now.
        let fallbackName = downloadTask.originalRequest?.url?.lastPathComponent ?? "extension.xpi"
        result = BrowserViewController.installResult(location: location, response: downloadTask.response,
                                                     error: nil, fallbackName: fallbackName)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard session === self.session else { return }
        let finalResult = result ?? .failure(error ?? URLError(.unknown))
        session.finishTasksAndInvalidate()
        self.session = nil
        onComplete?(finalResult)
    }
}

/// Bottom sheet that asks before installing the add-on and shows real download progress.
final class InstallSheetViewController: UIViewController, UIAdaptivePresentationControllerDelegate {

    static let defaultAddonName = "Top Sites Button"

    let extensionURL: URL
    let addonName: String

    /// Called once after the sheet is dismissed: the installed file, or nil when cancelled.
    var onFinish: ((URL?) -> Void)?

    private let downloader = ExtensionDownloader()
    private let subtitleLabel = UILabel()
    private let progressView = UIProgressView(progressViewStyle: .default)
    private let errorLabel = UILabel()
    private let installButton = UIButton(type: .system)
    private var didFinish = false

    init(extensionURL: URL, addonName: String?) {
        self.extensionURL = extensionURL
        self.addonName = addonName ?? Self.defaultAddonName
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .pageSheet
        if let sheet = sheetPresentationController {
            sheet.detents = [.medium()]
            sheet.prefersGrabberVisible = true
            sheet.preferredCornerRadius = 24
        }
        presentationController?.delegate = self
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    deinit {
        downloader.cancel()
    }

    static func subtitle(fileSize: Int64?) -> String {
        let source = "From \(BrowserViewController.extensionHost)"
        guard let fileSize = fileSize, fileSize > 0 else { return source }
        return source + " · " + ByteCountFormatter.string(fromByteCount: fileSize, countStyle: .file)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Theme.background

        let iconTile = UIView()
        iconTile.backgroundColor = Theme.softAccent
        iconTile.layer.cornerRadius = 14
        iconTile.layer.cornerCurve = .continuous
        let icon = UIImageView(image: UIImage(systemName: "square.grid.2x2",
                                              withConfiguration: UIImage.SymbolConfiguration(pointSize: 22, weight: .semibold)))
        icon.tintColor = Theme.accent
        icon.translatesAutoresizingMaskIntoConstraints = false
        iconTile.addSubview(icon)

        let titleLabel = makeLabel("Add \(addonName)?", font: .systemFont(ofSize: 20, weight: .bold), color: Theme.text)
        titleLabel.accessibilityIdentifier = "installSheetTitle"

        subtitleLabel.text = Self.subtitle(fileSize: nil)
        subtitleLabel.font = .systemFont(ofSize: 14)
        subtitleLabel.textColor = Theme.secondaryText

        let titles = UIStackView(arrangedSubviews: [titleLabel, subtitleLabel])
        titles.axis = .vertical
        titles.spacing = 2
        let header = UIStackView(arrangedSubviews: [iconTile, titles])
        header.spacing = 14
        header.alignment = .center

        progressView.progressTintColor = Theme.accent
        progressView.trackTintColor = Theme.softAccent

        let note = makeLabel("This demo saves the add-on file and shows its Top Sites list. It does not run Firefox add-on code.",
                             font: .systemFont(ofSize: 13), color: Theme.secondaryText)

        errorLabel.font = .systemFont(ofSize: 13, weight: .medium)
        errorLabel.textColor = .systemRed
        errorLabel.numberOfLines = 0
        errorLabel.isHidden = true

        let cancelButton = makeButton(title: "Cancel", background: Theme.softAccent, foreground: Theme.accent)
        cancelButton.addTarget(self, action: #selector(cancelTapped), for: .touchUpInside)
        styleButton(installButton, title: "Install", background: Theme.accent, foreground: .white)
        installButton.addTarget(self, action: #selector(installTapped), for: .touchUpInside)

        let buttons = UIStackView(arrangedSubviews: [cancelButton, installButton])
        buttons.spacing = 12
        buttons.distribution = .fillEqually

        let content = UIStackView(arrangedSubviews: [header, progressView, note, errorLabel, buttons])
        content.axis = .vertical
        content.spacing = 18
        content.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(content)

        NSLayoutConstraint.activate([
            iconTile.widthAnchor.constraint(equalToConstant: 52),
            iconTile.heightAnchor.constraint(equalToConstant: 52),
            icon.centerXAnchor.constraint(equalTo: iconTile.centerXAnchor),
            icon.centerYAnchor.constraint(equalTo: iconTile.centerYAnchor),
            buttons.heightAnchor.constraint(equalToConstant: 50),

            content.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 28),
            content.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 20),
            content.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -20)
        ])

        downloader.onProgress = { [weak self] written, expected in
            guard let self = self, expected > 0 else { return }
            self.progressView.setProgress(Float(written) / Float(expected), animated: true)
            self.subtitleLabel.text = Self.subtitle(fileSize: expected)
        }
        downloader.onComplete = { [weak self] result in
            self?.downloadFinished(result)
        }
    }

    // MARK: - Actions

    @objc private func installTapped() {
        errorLabel.isHidden = true
        progressView.setProgress(0, animated: false)
        setInstalling(true)
        downloader.start(url: extensionURL)
    }

    @objc private func cancelTapped() {
        downloader.cancel()
        finish(with: nil)
    }

    private func downloadFinished(_ result: Result<URL, Error>) {
        switch result {
        case .success(let fileURL):
            progressView.setProgress(1, animated: true)
            if let size = (try? fileURL.resourceValues(forKeys: [.fileSizeKey]))?.fileSize {
                subtitleLabel.text = Self.subtitle(fileSize: Int64(size))
            }
            finish(with: fileURL)
        case .failure(let error):
            setInstalling(false)
            progressView.setProgress(0, animated: false)
            errorLabel.text = "Install failed: \(error.localizedDescription)"
            errorLabel.isHidden = false
        }
    }

    private func setInstalling(_ installing: Bool) {
        installButton.isEnabled = !installing
        installButton.alpha = installing ? 0.6 : 1
        installButton.setTitle(installing ? "Installing" : "Install", for: .normal)
        // Only Cancel can close the sheet while downloading, so the download is never orphaned.
        isModalInPresentation = installing
    }

    private func finish(with fileURL: URL?) {
        guard !didFinish else { return }
        didFinish = true
        let onFinish = onFinish
        if presentingViewController != nil {
            dismiss(animated: true) { onFinish?(fileURL) }
        } else {
            onFinish?(fileURL)
        }
    }

    // Swiped down while not installing.
    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        downloader.cancel()
        guard !didFinish else { return }
        didFinish = true
        onFinish?(nil)
    }

    // MARK: - Views

    private func makeLabel(_ text: String, font: UIFont, color: UIColor) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = font
        label.textColor = color
        label.numberOfLines = 0
        return label
    }

    private func makeButton(title: String, background: UIColor, foreground: UIColor) -> UIButton {
        let button = UIButton(type: .system)
        styleButton(button, title: title, background: background, foreground: foreground)
        return button
    }

    private func styleButton(_ button: UIButton, title: String, background: UIColor, foreground: UIColor) {
        button.setTitle(title, for: .normal)
        button.setTitleColor(foreground, for: .normal)
        button.setTitleColor(foreground, for: .disabled)
        button.titleLabel?.font = .systemFont(ofSize: 17, weight: .semibold)
        button.backgroundColor = background
        button.layer.cornerRadius = Theme.cardCornerRadius
        button.layer.cornerCurve = .continuous
    }
}
