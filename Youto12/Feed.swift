import UIKit

// MARK: - Own logo in the top bar

final class BrandView: UIView {
    override init(frame: CGRect) {
        super.init(frame: CGRect(x: 0, y: 0, width: 120, height: 30))
        let icon = UIImageView(image: Icons.logo)
        icon.frame = CGRect(x: 0, y: 3, width: 24, height: 24)
        addSubview(icon)
        let label = UILabel(frame: CGRect(x: 29, y: 0, width: 95, height: 30))
        label.text = "Youto12"
        label.font = UIFont.systemFont(ofSize: 20, weight: .heavy)
        label.textColor = Theme.text
        addSubview(label)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var intrinsicContentSize: CGSize { return CGSize(width: 120, height: 30) }
}

extension UIViewController {
    /// Top bar like in a video app: logo on the left, search on the right.
    func installTopBar(logo: Bool) {
        if logo { navigationItem.leftBarButtonItem = UIBarButtonItem(customView: BrandView()) }
        let search = UIBarButtonItem(image: Icons.search, style: .plain, target: self, action: #selector(openSearchTapped))
        var items = navigationItem.rightBarButtonItems ?? []
        items.insert(search, at: 0)
        navigationItem.rightBarButtonItems = items
        installDownloadIndicator()
    }

    @objc func openSearchTapped() {
        navigationController?.pushViewController(SearchViewController(), animated: true)
    }

    /// ⋮ menu for a video.
    func showVideoMenu(_ v: Video) {
        var entries: [MenuEntry] = []
        let fav = Store.shared.isFavorite(v.videoId)
        entries.append(MenuEntry(fav ? "Aus „Gespeichert“ entfernen" : "Speichern", icon: fav ? "♥" : "♡") {
            Store.shared.toggleFavorite(v)
        })
        if let id = v.authorId {
            entries.append(MenuEntry("Zum Kanal", icon: "👤") { [weak self] in
                self?.openChannel(id: id, name: v.author ?? "")
            })
        }
        entries.append(MenuEntry(Downloads.shared.buttonText(v.videoId).replacingOccurrences(of: "⬇ ", with: ""), icon: "⬇") { [weak self] in
            self?.showDownloadMenu(v)
        })
        if let id = v.authorId {
            let subscribed = Store.shared.isSubscribed(id)
            entries.append(MenuEntry(subscribed ? "Kanal deabonnieren" : "Kanal abonnieren", icon: "👤") {
                if subscribed {
                    Store.shared.removeSubscription(id)
                } else {
                    Store.shared.toggleSubscription(ChannelRef(authorId: id, author: v.author ?? "", thumbnail: v.authorThumb))
                }
            })
        }
        // language only for this video (otherwise as in the settings)
        let own = AudioTracks.override(for: v.videoId)
        let current = own.flatMap { c in Settings.audioLanguages.first { $0.0 == c }?.1 } ?? "wie Einstellungen"
        entries.append(MenuEntry.sub("Sprache", icon: "🔊", detail: current) {
            var list = [MenuEntry("Wie in den Einstellungen (\(Settings.audioLanguageTitle))", checked: own == nil) {
                AudioTracks.clearOverride(for: v.videoId)
            }]
            for (code, name) in Settings.audioLanguages where code != "auto" {
                list.append(MenuEntry(name, checked: own == code) { AudioTracks.setOverride(code, for: v.videoId) })
            }
            return ("Sprache für dieses Video", list)
        })
        entries.append(MenuEntry("Teilen", icon: "↗︎") { [weak self] in
            guard let self = self, let url = v.shareURL else { return }
            let vc = UIActivityViewController(activityItems: [url], applicationActivities: nil)
            if let pop = vc.popoverPresentationController {
                pop.sourceView = self.view
                pop.sourceRect = CGRect(x: self.view.bounds.midX, y: self.view.bounds.maxY - 40, width: 1, height: 1)
            }
            self.present(vc, animated: true, completion: nil)
        })
        presentMenu(entries)
    }
}

// MARK: - Category chips

final class ChipBar: UIView {
    var onSelect: ((Int) -> Void)?
    private let scroll = UIScrollView()
    private let stack = UIStackView()
    private var buttons: [UIButton] = []
    private(set) var selected = 0

    init(titles: [String]) {
        super.init(frame: CGRect(x: 0, y: 0, width: 320, height: 50))
        backgroundColor = Theme.bg
        scroll.showsHorizontalScrollIndicator = false
        scroll.translatesAutoresizingMaskIntoConstraints = false
        addSubview(scroll)
        stack.axis = .horizontal
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: topAnchor),
            scroll.bottomAnchor.constraint(equalTo: bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.leadingAnchor.constraint(equalTo: scroll.leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: scroll.trailingAnchor, constant: -12),
            stack.centerYAnchor.constraint(equalTo: scroll.centerYAnchor),
            stack.heightAnchor.constraint(equalToConstant: 32)
        ])
        for (i, t) in titles.enumerated() {
            let b = UIButton(type: .custom)
            b.setTitle(t, for: .normal)
            b.titleLabel?.font = UIFont.systemFont(ofSize: 14, weight: .semibold)
            b.contentEdgeInsets = UIEdgeInsets(top: 0, left: 12, bottom: 0, right: 12)
            b.layer.cornerRadius = 8
            b.tag = i
            b.addTarget(self, action: #selector(tapped(_:)), for: .touchUpInside)
            stack.addArrangedSubview(b)
            buttons.append(b)
        }
        update()
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    @objc private func tapped(_ b: UIButton) {
        guard b.tag != selected else { return }
        selected = b.tag
        update()
        onSelect?(selected)
    }

    private func update() {
        for b in buttons {
            let on = b.tag == selected
            b.backgroundColor = on ? Theme.text : Theme.card
            b.setTitleColor(on ? Theme.bg : Theme.text, for: .normal)
        }
    }
}

// MARK: - Large video tile

final class FeedCell: UITableViewCell {
    static let reuse = "FeedCell"

    static func height(for width: CGFloat) -> CGFloat {
        return (width * 9 / 16).rounded() + 92
    }

    private let thumb = RemoteImageView()
    private let durationLabel = UILabel()
    private let progressBar = UIView()
    private var progressWidth: NSLayoutConstraint!
    private let avatar = RemoteImageView()
    private let titleLabel = UILabel()
    private let metaLabel = UILabel()
    private let moreButton = UIButton(type: .system)
    private var progress: CGFloat = 0

    var onMore: (() -> Void)?
    var onChannel: (() -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = Theme.bg
        selectedBackgroundView = Theme.selectionView()

        thumb.contentMode = .scaleAspectFill
        thumb.clipsToBounds = true
        thumb.backgroundColor = Theme.card
        durationLabel.font = UIFont.systemFont(ofSize: 12, weight: .semibold)
        durationLabel.textColor = .white
        durationLabel.textAlignment = .center
        durationLabel.layer.cornerRadius = 4
        durationLabel.clipsToBounds = true
        progressBar.backgroundColor = Theme.accent

        avatar.layer.cornerRadius = 18
        avatar.clipsToBounds = true
        avatar.contentMode = .scaleAspectFill
        avatar.backgroundColor = Theme.card
        avatar.isUserInteractionEnabled = true
        avatar.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(channelTapped)))

        titleLabel.font = UIFont.systemFont(ofSize: 15, weight: .medium)
        titleLabel.textColor = Theme.text
        titleLabel.numberOfLines = 2
        metaLabel.font = UIFont.systemFont(ofSize: 12)
        metaLabel.textColor = Theme.secondary
        metaLabel.numberOfLines = 1

        Icons.set(moreButton, Icons.more, tint: Theme.text)
        moreButton.addTarget(self, action: #selector(moreTapped), for: .touchUpInside)

        for v in [thumb, avatar, titleLabel, metaLabel, moreButton] as [UIView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            contentView.addSubview(v)
        }
        for v in [durationLabel, progressBar] as [UIView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            thumb.addSubview(v)
        }
        progressWidth = progressBar.widthAnchor.constraint(equalToConstant: 0)
        NSLayoutConstraint.activate([
            thumb.topAnchor.constraint(equalTo: contentView.topAnchor),
            thumb.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            thumb.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            thumb.heightAnchor.constraint(equalTo: thumb.widthAnchor, multiplier: 9.0 / 16.0),

            durationLabel.trailingAnchor.constraint(equalTo: thumb.trailingAnchor, constant: -8),
            durationLabel.bottomAnchor.constraint(equalTo: thumb.bottomAnchor, constant: -8),
            durationLabel.heightAnchor.constraint(equalToConstant: 20),
            durationLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: 40),

            progressBar.leadingAnchor.constraint(equalTo: thumb.leadingAnchor),
            progressBar.bottomAnchor.constraint(equalTo: thumb.bottomAnchor),
            progressBar.heightAnchor.constraint(equalToConstant: 4),
            progressWidth,

            avatar.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 12),
            avatar.topAnchor.constraint(equalTo: thumb.bottomAnchor, constant: 12),
            avatar.widthAnchor.constraint(equalToConstant: 36),
            avatar.heightAnchor.constraint(equalToConstant: 36),

            moreButton.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -2),
            moreButton.topAnchor.constraint(equalTo: thumb.bottomAnchor, constant: 4),
            moreButton.widthAnchor.constraint(equalToConstant: 40),
            moreButton.heightAnchor.constraint(equalToConstant: 40),

            titleLabel.leadingAnchor.constraint(equalTo: avatar.trailingAnchor, constant: 12),
            titleLabel.trailingAnchor.constraint(equalTo: moreButton.leadingAnchor, constant: -2),
            titleLabel.topAnchor.constraint(equalTo: thumb.bottomAnchor, constant: 11),

            metaLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            metaLabel.trailingAnchor.constraint(equalTo: titleLabel.trailingAnchor),
            metaLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 3)
        ])
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        progressWidth.constant = contentView.bounds.width * progress
    }

    func configure(_ v: Video, progress p: Double = 0) {
        thumb.setURL(v.largeThumbnailURL)
        titleLabel.text = v.title
        var parts: [String] = []
        if let a = v.author, !a.isEmpty { parts.append(a) }
        let meta = Fmt.meta(v)
        if !meta.isEmpty { parts.append(meta) }
        metaLabel.text = parts.joined(separator: " · ")
        avatar.setURL(J.url(v.authorThumb))
        avatar.isHidden = false
        if v.isShort == true {
            durationLabel.isHidden = false
            durationLabel.text = " SHORTS "
            durationLabel.backgroundColor = Theme.accent
        } else if v.liveNow == true {
            durationLabel.isHidden = false
            durationLabel.text = " LIVE "
            durationLabel.backgroundColor = Theme.accent
        } else if let l = v.lengthSeconds, l > 0 {
            durationLabel.isHidden = false
            durationLabel.text = " " + Fmt.duration(l) + " "
            durationLabel.backgroundColor = UIColor(white: 0, alpha: 0.8)
        } else {
            durationLabel.isHidden = true
        }
        progress = CGFloat(min(1, max(0, p)))
        progressBar.isHidden = progress <= 0
        setNeedsLayout()
    }

    @objc private func moreTapped() { onMore?() }
    @objc private func channelTapped() { onChannel?() }
}

// MARK: - Row of shorts in the feed

final class ShortsShelfCell: UITableViewCell, UICollectionViewDataSource, UICollectionViewDelegate {
    static let reuse = "ShortsShelfCell"
    static let height: CGFloat = 330

    var shorts: [Video] = [] {
        didSet { collection.reloadData() }
    }
    var onSelect: ((Int) -> Void)?
    var onMore: ((Int) -> Void)?

    private let collection: UICollectionView

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .horizontal
        layout.itemSize = CGSize(width: 150, height: 266)
        layout.minimumLineSpacing = 8
        layout.sectionInset = UIEdgeInsets(top: 0, left: 12, bottom: 0, right: 12)
        collection = UICollectionView(frame: .zero, collectionViewLayout: layout)
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = Theme.bg
        selectionStyle = .none

        let header = UILabel()
        let icon = NSTextAttachment()
        icon.image = Icons.shortsColored
        icon.bounds = CGRect(x: 0, y: -5, width: 22, height: 22)
        let title = NSMutableAttributedString(attributedString: NSAttributedString(attachment: icon))
        title.append(NSAttributedString(string: "  Shorts", attributes: [
            .font: UIFont.systemFont(ofSize: 18, weight: .bold), .foregroundColor: Theme.text]))
        header.attributedText = title
        header.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(header)

        collection.backgroundColor = .clear
        collection.showsHorizontalScrollIndicator = false
        collection.dataSource = self
        collection.delegate = self
        collection.register(ShortCardCell.self, forCellWithReuseIdentifier: ShortCardCell.reuse)
        collection.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(collection)
        NSLayoutConstraint.activate([
            header.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 12),
            header.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 14),
            collection.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 12),
            collection.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            collection.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            collection.heightAnchor.constraint(equalToConstant: 266)
        ])
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        return shorts.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: ShortCardCell.reuse, for: indexPath) as! ShortCardCell
        cell.configure(shorts[indexPath.item])
        let item = indexPath.item
        cell.onMore = { [weak self] in self?.onMore?(item) }
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        onSelect?(indexPath.item)
    }
}

final class ShortCardCell: UICollectionViewCell {
    static let reuse = "ShortCardCell"
    private let thumb = RemoteImageView()
    private let gradient = CAGradientLayer()
    private let title = UILabel()
    private let views = UILabel()
    private let moreButton = UIButton(type: .system)
    var onMore: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.layer.cornerRadius = 10
        contentView.clipsToBounds = true
        contentView.backgroundColor = Theme.card
        thumb.contentMode = .scaleAspectFill
        thumb.clipsToBounds = true
        thumb.frame = contentView.bounds
        thumb.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        contentView.addSubview(thumb)
        gradient.colors = [UIColor.clear.cgColor, UIColor(white: 0, alpha: 0.8).cgColor]
        contentView.layer.addSublayer(gradient)
        title.font = UIFont.systemFont(ofSize: 14, weight: .semibold)
        title.textColor = .white
        title.numberOfLines = 2
        views.font = UIFont.systemFont(ofSize: 12)
        views.textColor = UIColor(white: 0.85, alpha: 1)
        for l in [title, views] {
            l.translatesAutoresizingMaskIntoConstraints = false
            contentView.addSubview(l)
        }
        NSLayoutConstraint.activate([
            views.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 8),
            views.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -8),
            views.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -8),
            title.leadingAnchor.constraint(equalTo: views.leadingAnchor),
            title.trailingAnchor.constraint(equalTo: views.trailingAnchor),
            title.bottomAnchor.constraint(equalTo: views.topAnchor, constant: -2)
        ])
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let h = contentView.bounds.height * 0.45
        gradient.frame = CGRect(x: 0, y: contentView.bounds.height - h, width: contentView.bounds.width, height: h)
    }

    @objc private func moreTapped() { onMore?() }

    /// ⋮ at the top right of the card (added once, on first use)
    private func installMore() {
        guard moreButton.superview == nil else { return }
        Icons.set(moreButton, Icons.more)
        moreButton.layer.shadowColor = UIColor.black.cgColor
        moreButton.layer.shadowOpacity = 0.7
        moreButton.layer.shadowRadius = 2
        moreButton.layer.shadowOffset = .zero
        moreButton.translatesAutoresizingMaskIntoConstraints = false
        moreButton.addTarget(self, action: #selector(moreTapped), for: .touchUpInside)
        contentView.addSubview(moreButton)
        NSLayoutConstraint.activate([
            moreButton.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 2),
            moreButton.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -2),
            moreButton.widthAnchor.constraint(equalToConstant: 34),
            moreButton.heightAnchor.constraint(equalToConstant: 34)
        ])
    }

    func configure(_ v: Video) {
        installMore()
        thumb.setURL(v.portraitThumbnailURL)
        title.text = v.title
        views.text = v.viewText
    }
}
