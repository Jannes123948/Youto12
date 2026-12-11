import UIKit

private func label(_ size: CGFloat, _ weight: UIFont.Weight, _ color: UIColor, lines: Int = 1) -> UILabel {
    let l = UILabel()
    l.font = UIFont.systemFont(ofSize: size, weight: weight)
    l.textColor = color
    l.numberOfLines = lines
    l.translatesAutoresizingMaskIntoConstraints = false
    return l
}

// MARK: - Video

final class VideoCell: UITableViewCell {
    static let reuse = "VideoCell"
    static let height: CGFloat = 106

    private let thumbWidth: CGFloat = UIScreen.main.bounds.width < 350 ? 128 : 160
    private let thumb = RemoteImageView()
    private let durationLabel = label(11, .bold, .white)
    private let titleLabel = label(15, .medium, Theme.text, lines: 3)
    private let metaLabel = label(12, .regular, Theme.secondary, lines: 2)
    private let progressBar = UIView()
    private var progressWidth: NSLayoutConstraint!
    private let moreButton = UIButton(type: .system)
    /// ⋮ on the right (download, subscribe, language …); hidden when nobody listens
    var onMore: (() -> Void)? {
        didSet { moreButton.isHidden = onMore == nil }
    }

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = Theme.bg
        selectedBackgroundView = Theme.selectionView()
        Icons.set(moreButton, Icons.more, tint: Theme.text)
        moreButton.tintColor = Theme.secondary
        moreButton.isHidden = true
        moreButton.translatesAutoresizingMaskIntoConstraints = false
        moreButton.addTarget(self, action: #selector(moreTapped), for: .touchUpInside)
        contentView.addSubview(moreButton)

        thumb.translatesAutoresizingMaskIntoConstraints = false
        thumb.contentMode = .scaleAspectFill
        thumb.clipsToBounds = true
        thumb.layer.cornerRadius = 6
        thumb.backgroundColor = Theme.card

        durationLabel.backgroundColor = UIColor(white: 0, alpha: 0.8)
        durationLabel.layer.cornerRadius = 3
        durationLabel.clipsToBounds = true
        durationLabel.textAlignment = .center

        progressBar.translatesAutoresizingMaskIntoConstraints = false
        progressBar.backgroundColor = Theme.accent

        contentView.addSubview(thumb)
        contentView.addSubview(titleLabel)
        contentView.addSubview(metaLabel)
        thumb.addSubview(durationLabel)
        thumb.addSubview(progressBar)

        progressWidth = progressBar.widthAnchor.constraint(equalToConstant: 0)
        NSLayoutConstraint.activate([
            thumb.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 12),
            thumb.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 8),
            thumb.widthAnchor.constraint(equalToConstant: thumbWidth),
            thumb.heightAnchor.constraint(equalToConstant: thumbWidth * 9 / 16),

            titleLabel.leadingAnchor.constraint(equalTo: thumb.trailingAnchor, constant: 10),
            titleLabel.trailingAnchor.constraint(equalTo: moreButton.leadingAnchor, constant: 0),
            titleLabel.topAnchor.constraint(equalTo: thumb.topAnchor),

            moreButton.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -2),
            moreButton.topAnchor.constraint(equalTo: thumb.topAnchor, constant: -8),
            moreButton.widthAnchor.constraint(equalToConstant: 36),
            moreButton.heightAnchor.constraint(equalToConstant: 36),

            metaLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            metaLabel.trailingAnchor.constraint(equalTo: titleLabel.trailingAnchor),
            metaLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 4),

            durationLabel.trailingAnchor.constraint(equalTo: thumb.trailingAnchor, constant: -4),
            durationLabel.bottomAnchor.constraint(equalTo: thumb.bottomAnchor, constant: -5),
            durationLabel.heightAnchor.constraint(equalToConstant: 16),
            durationLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: 34),

            progressBar.leadingAnchor.constraint(equalTo: thumb.leadingAnchor),
            progressBar.bottomAnchor.constraint(equalTo: thumb.bottomAnchor),
            progressBar.heightAnchor.constraint(equalToConstant: 3),
            progressWidth
        ])
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    @objc private func moreTapped() { onMore?() }

    override func prepareForReuse() {
        super.prepareForReuse()
        onMore = nil
    }

    func configure(_ v: Video, progress: Double = 0) {
        thumb.setURL(v.thumbnailURL)
        titleLabel.text = v.title
        let lines = [v.author ?? "", Fmt.meta(v)].filter { !$0.isEmpty }
        metaLabel.text = lines.joined(separator: "\n")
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
        let p = CGFloat(min(1, max(0, progress)))
        progressBar.isHidden = p <= 0
        progressWidth.constant = thumbWidth * p
    }
}

// MARK: - Kanal

final class ChannelCell: UITableViewCell {
    static let reuse = "ChannelCell"
    static let height: CGFloat = 72

    private let avatar = RemoteImageView()
    private let nameLabel = label(16, .semibold, Theme.text)
    private let subLabel = label(13, .regular, Theme.secondary)

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = Theme.bg
        selectedBackgroundView = Theme.selectionView()
        avatar.translatesAutoresizingMaskIntoConstraints = false
        avatar.layer.cornerRadius = 26
        avatar.clipsToBounds = true
        avatar.contentMode = .scaleAspectFill
        avatar.backgroundColor = Theme.card
        contentView.addSubview(avatar)
        contentView.addSubview(nameLabel)
        contentView.addSubview(subLabel)
        NSLayoutConstraint.activate([
            avatar.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 14),
            avatar.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            avatar.widthAnchor.constraint(equalToConstant: 52),
            avatar.heightAnchor.constraint(equalToConstant: 52),
            nameLabel.leadingAnchor.constraint(equalTo: avatar.trailingAnchor, constant: 12),
            nameLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -12),
            nameLabel.bottomAnchor.constraint(equalTo: contentView.centerYAnchor, constant: 1),
            subLabel.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),
            subLabel.trailingAnchor.constraint(equalTo: nameLabel.trailingAnchor),
            subLabel.topAnchor.constraint(equalTo: nameLabel.bottomAnchor, constant: 2)
        ])
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(name: String, thumbnail: String?, subtitle: String?) {
        nameLabel.text = name
        subLabel.text = subtitle
        avatar.setURL(J.url(thumbnail))
    }
}

// MARK: - Kanal-Kopf

final class ChannelHeaderView: UIView {
    let avatar = RemoteImageView()
    let nameLabel = label(19, .bold, Theme.text, lines: 2)
    let subLabel = label(13, .regular, Theme.secondary)
    let subscribeButton = UIButton(type: .system)
    let tabs = UISegmentedControl(items: ["Videos", "Shorts"])
    static let height: CGFloat = 132

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = Theme.bg
        avatar.translatesAutoresizingMaskIntoConstraints = false
        avatar.layer.cornerRadius = 30
        avatar.clipsToBounds = true
        avatar.contentMode = .scaleAspectFill
        avatar.backgroundColor = Theme.card
        subscribeButton.translatesAutoresizingMaskIntoConstraints = false
        subscribeButton.setContentHuggingPriority(.required, for: .horizontal)
        subscribeButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        addSubview(avatar)
        addSubview(nameLabel)
        addSubview(subLabel)
        addSubview(subscribeButton)
        tabs.selectedSegmentIndex = 0
        tabs.translatesAutoresizingMaskIntoConstraints = false
        addSubview(tabs)
        NSLayoutConstraint.activate([
            avatar.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            avatar.topAnchor.constraint(equalTo: topAnchor, constant: 14),
            tabs.topAnchor.constraint(equalTo: avatar.bottomAnchor, constant: 14),
            tabs.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            tabs.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            avatar.widthAnchor.constraint(equalToConstant: 60),
            avatar.heightAnchor.constraint(equalToConstant: 60),
            nameLabel.leadingAnchor.constraint(equalTo: avatar.trailingAnchor, constant: 12),
            nameLabel.trailingAnchor.constraint(equalTo: subscribeButton.leadingAnchor, constant: -10),
            nameLabel.bottomAnchor.constraint(equalTo: avatar.centerYAnchor, constant: 2),
            subLabel.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),
            subLabel.trailingAnchor.constraint(equalTo: nameLabel.trailingAnchor),
            subLabel.topAnchor.constraint(equalTo: nameLabel.bottomAnchor, constant: 2),
            subscribeButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            subscribeButton.centerYAnchor.constraint(equalTo: avatar.centerYAnchor)
        ])
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func setSubscribed(_ s: Bool) {
        Theme.pill(subscribeButton, title: s ? "Abonniert" : "Abonnieren", filled: !s)
    }
}

// VideoInfoCell: siehe VideoInfoCell.swift

// MARK: - Hinweise (leer, Fehler, Laden)

final class MessageView: UIView {
    private let text = label(15, .regular, Theme.secondary, lines: 0)
    private let spinner = UIActivityIndicatorView(style: .whiteLarge)

    init(message: String?, loading: Bool) {
        super.init(frame: .zero)
        text.textAlignment = .center
        text.text = message
        spinner.translatesAutoresizingMaskIntoConstraints = false
        addSubview(text)
        addSubview(spinner)
        NSLayoutConstraint.activate([
            text.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 28),
            text.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -28),
            text.centerYAnchor.constraint(equalTo: centerYAnchor, constant: -30),
            spinner.centerXAnchor.constraint(equalTo: centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: centerYAnchor, constant: -30)
        ])
        if loading { spinner.startAnimating() }
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}
