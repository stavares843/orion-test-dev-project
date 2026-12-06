import UIKit

/// Mock output of the installed add-on: WebKit cannot run the downloaded Firefox add-on,
/// so this shows a fixed list of sites as a native grid.
class TopSitesViewController: UIViewController, UICollectionViewDataSource, UICollectionViewDelegate {

    static let sites: [URL] = [
        "https://www.google.com",
        "https://www.youtube.com",
        "https://www.facebook.com",
        "https://www.wikipedia.org",
        "https://www.twitter.com",
        "https://www.amazon.com",
        "https://www.reddit.com",
        "https://www.instagram.com",
        "https://www.netflix.com",
        "https://www.linkedin.com"
    ].compactMap(URL.init(string:))

    /// Tile label: the host without "www." and without the top level domain ("google").
    static func tileLabel(for url: URL) -> String {
        var host = url.host?.lowercased() ?? ""
        if host.hasPrefix("www.") {
            host.removeFirst(4)
        }
        guard let lastDot = host.lastIndex(of: "."), lastDot != host.startIndex else { return host }
        return String(host[..<lastDot])
    }

    // MARK: - Properties

    private(set) var fileURL: URL?
    private(set) var addonName = InstallSheetViewController.defaultAddonName
    private(set) var collectionView: UICollectionView?

    /// Called when a tile is tapped, after this screen has closed.
    var onOpenSite: ((URL) -> Void)?

    // MARK: - Initialization

    convenience init(extensionFileURL: URL, addonName: String? = nil) {
        self.init(nibName: nil, bundle: nil)
        fileURL = extensionFileURL
        if let addonName = addonName {
            self.addonName = addonName
        }
    }

    // MARK: - View Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Theme.background
        navigationItem.largeTitleDisplayMode = .never

        let collectionView = UICollectionView(frame: view.bounds, collectionViewLayout: Self.makeLayout())
        collectionView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        collectionView.backgroundColor = Theme.background
        collectionView.accessibilityIdentifier = "topSitesCollection"
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(TopSiteCell.self, forCellWithReuseIdentifier: TopSiteCell.reuseIdentifier)
        collectionView.register(TopSitesHeaderView.self, forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader,
                                withReuseIdentifier: TopSitesHeaderView.reuseIdentifier)
        collectionView.register(TopSitesFooterView.self, forSupplementaryViewOfKind: UICollectionView.elementKindSectionFooter,
                                withReuseIdentifier: TopSitesFooterView.reuseIdentifier)
        view.addSubview(collectionView)
        self.collectionView = collectionView
    }

    private static func makeLayout() -> UICollectionViewCompositionalLayout {
        let item = NSCollectionLayoutItem(layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(0.25),
                                                                             heightDimension: .absolute(96)))
        let group = NSCollectionLayoutGroup.horizontal(layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1),
                                                                                          heightDimension: .absolute(96)),
                                                       subitem: item, count: 4)
        let section = NSCollectionLayoutSection(group: group)
        section.interGroupSpacing = 12
        section.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12)

        let estimated = NSCollectionLayoutSize(widthDimension: .fractionalWidth(1), heightDimension: .estimated(140))
        section.boundarySupplementaryItems = [
            NSCollectionLayoutBoundarySupplementaryItem(layoutSize: estimated, elementKind: UICollectionView.elementKindSectionHeader,
                                                        alignment: .top),
            NSCollectionLayoutBoundarySupplementaryItem(layoutSize: estimated, elementKind: UICollectionView.elementKindSectionFooter,
                                                        alignment: .bottom)
        ]
        return UICollectionViewCompositionalLayout(section: section)
    }

    // MARK: - Actions

    /// Deletes the installed add-on file and goes back to the browser.
    private func removeExtension() {
        if let fileURL = fileURL {
            do {
                try FileManager.default.removeItem(at: fileURL)
            } catch CocoaError.fileNoSuchFile {
                // Already gone.
            } catch {
                let alert = UIAlertController(title: "Could not remove", message: error.localizedDescription, preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: "OK", style: .default))
                present(alert, animated: true)
                return
            }
        }
        close()
    }

    private func close(completion: (() -> Void)? = nil) {
        if let navigationController = navigationController, navigationController.viewControllers.first !== self {
            navigationController.popViewController(animated: true)
            completion?()
        } else {
            dismiss(animated: true, completion: completion)
        }
    }

    // MARK: - UICollectionViewDataSource

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        Self.sites.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: TopSiteCell.reuseIdentifier, for: indexPath)
        (cell as? TopSiteCell)?.configure(label: Self.tileLabel(for: Self.sites[indexPath.item]))
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, viewForSupplementaryElementOfKind kind: String,
                        at indexPath: IndexPath) -> UICollectionReusableView {
        if kind == UICollectionView.elementKindSectionHeader {
            let header = collectionView.dequeueReusableSupplementaryView(ofKind: kind, withReuseIdentifier: TopSitesHeaderView.reuseIdentifier,
                                                                         for: indexPath)
            (header as? TopSitesHeaderView)?.configure(addonName: addonName) { [weak self] in
                self?.removeExtension()
            }
            return header
        }
        return collectionView.dequeueReusableSupplementaryView(ofKind: kind, withReuseIdentifier: TopSitesFooterView.reuseIdentifier,
                                                               for: indexPath)
    }

    // MARK: - UICollectionViewDelegate

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        let url = Self.sites[indexPath.item]
        let onOpenSite = onOpenSite
        close { onOpenSite?(url) }
    }
}

// MARK: - Views

private final class TopSiteCell: UICollectionViewCell {
    static let reuseIdentifier = "TopSiteCell"

    private let tile = UIView()
    private let letterLabel = UILabel()
    private let nameLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        Theme.styleCard(tile, cornerRadius: 16)
        letterLabel.font = .systemFont(ofSize: 24, weight: .bold)
        letterLabel.textColor = Theme.accent
        letterLabel.textAlignment = .center
        nameLabel.font = .systemFont(ofSize: 12, weight: .medium)
        nameLabel.textColor = Theme.secondaryText
        nameLabel.textAlignment = .center

        for subview in [tile, letterLabel, nameLabel] {
            subview.translatesAutoresizingMaskIntoConstraints = false
        }
        tile.addSubview(letterLabel)
        contentView.addSubview(tile)
        contentView.addSubview(nameLabel)

        NSLayoutConstraint.activate([
            tile.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 4),
            tile.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            tile.widthAnchor.constraint(equalToConstant: 62),
            tile.heightAnchor.constraint(equalToConstant: 62),
            letterLabel.centerXAnchor.constraint(equalTo: tile.centerXAnchor),
            letterLabel.centerYAnchor.constraint(equalTo: tile.centerYAnchor),
            nameLabel.topAnchor.constraint(equalTo: tile.bottomAnchor, constant: 8),
            nameLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            nameLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor)
        ])

        isAccessibilityElement = true
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override var isHighlighted: Bool {
        didSet { tile.alpha = isHighlighted ? 0.6 : 1 }
    }

    func configure(label: String) {
        letterLabel.text = label.first.map { String($0).uppercased() }
        nameLabel.text = label
        accessibilityLabel = label
    }
}

private final class TopSitesHeaderView: UICollectionReusableView {
    static let reuseIdentifier = "TopSitesHeaderView"

    private let bannerLabel = UILabel()
    private var onRemove: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)

        let check = UIImageView(image: UIImage(systemName: "checkmark.circle.fill"))
        check.tintColor = Theme.accent
        check.setContentHuggingPriority(.required, for: .horizontal)

        bannerLabel.font = .systemFont(ofSize: 15, weight: .semibold)
        bannerLabel.textColor = Theme.text
        bannerLabel.numberOfLines = 0

        let removeButton = UIButton(type: .system)
        removeButton.setTitle("Remove", for: .normal)
        removeButton.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
        removeButton.tintColor = Theme.accent
        removeButton.setContentHuggingPriority(.required, for: .horizontal)
        removeButton.addTarget(self, action: #selector(removeTapped), for: .touchUpInside)

        let banner = UIStackView(arrangedSubviews: [check, bannerLabel, removeButton])
        banner.spacing = 10
        banner.alignment = .center
        banner.isLayoutMarginsRelativeArrangement = true
        banner.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 10, leading: 14, bottom: 10, trailing: 14)
        let bannerBackground = UIView()
        bannerBackground.backgroundColor = Theme.softAccent
        bannerBackground.layer.cornerRadius = Theme.cardCornerRadius
        bannerBackground.layer.cornerCurve = .continuous
        bannerBackground.translatesAutoresizingMaskIntoConstraints = false
        banner.insertSubview(bannerBackground, at: 0)

        let titleLabel = UILabel()
        titleLabel.text = "Top Sites"
        titleLabel.font = .systemFont(ofSize: 34, weight: .bold)
        titleLabel.textColor = Theme.text
        titleLabel.accessibilityTraits = .header

        let stack = UIStackView(arrangedSubviews: [banner, titleLabel])
        stack.axis = .vertical
        stack.spacing = 20
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            bannerBackground.topAnchor.constraint(equalTo: banner.topAnchor),
            bannerBackground.bottomAnchor.constraint(equalTo: banner.bottomAnchor),
            bannerBackground.leadingAnchor.constraint(equalTo: banner.leadingAnchor),
            bannerBackground.trailingAnchor.constraint(equalTo: banner.trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 12),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -12),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -20)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func configure(addonName: String, onRemove: @escaping () -> Void) {
        bannerLabel.text = "\(addonName) added"
        self.onRemove = onRemove
    }

    @objc private func removeTapped() {
        onRemove?()
    }
}

private final class TopSitesFooterView: UICollectionReusableView {
    static let reuseIdentifier = "TopSitesFooterView"

    override init(frame: CGRect) {
        super.init(frame: frame)
        let label = UILabel()
        label.text = "Sample list from the demo add-on. Tap a site to open it."
        label.font = .systemFont(ofSize: 13)
        label.textColor = Theme.secondaryText
        label.numberOfLines = 0
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: topAnchor, constant: 16),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -16),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 20),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -20)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }
}
