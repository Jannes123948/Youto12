import UIKit

/// Information below the video: title, channel, action buttons, description card, comments card.
final class VideoInfoCell: UITableViewCell {
    static let reuse = "VideoInfoCell"

    private let titleLabel = UILabel()
    private let metaLabel = UILabel()
    private let avatar = RemoteImageView()
    private let authorLabel = UILabel()
    private let subsLabel = UILabel()
    private let subscribeButton = UIButton(type: .custom)
    private let likeButton = UIButton(type: .custom)
    private let shareButton = UIButton(type: .custom)
    private let saveButton = UIButton(type: .custom)
    private let qualityButton = UIButton(type: .custom)
    private let downloadButton = UIButton(type: .custom)
    private var downloadId: String?
    private let descCard = UIView()
    private let descStats = UILabel()
    private let descText = UILabel()
    private let commentsCard = UIView()
    private let commentsTitle = UILabel()
    private let commentAvatar = RemoteImageView()
    private let commentText = UILabel()

    var onChannel: (() -> Void)?
    var onSubscribe: (() -> Void)?
    var onLike: (() -> Void)?
    var onShare: ((UIView) -> Void)?
    var onSave: (() -> Void)?
    var onQuality: (() -> Void)?
    var onDownload: (() -> Void)?
    var onDescription: (() -> Void)?
    var onComments: (() -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = Theme.bg
        selectionStyle = .none

        titleLabel.font = UIFont.systemFont(ofSize: 18, weight: .bold)
        titleLabel.textColor = Theme.text
        titleLabel.numberOfLines = 2
        metaLabel.font = UIFont.systemFont(ofSize: 12)
        metaLabel.textColor = Theme.secondary
        metaLabel.numberOfLines = 1
        let titleBlock = UIStackView(arrangedSubviews: [titleLabel, metaLabel])
        titleBlock.axis = .vertical
        titleBlock.spacing = 4
        titleBlock.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(descTapped)))

        // Channel row
        avatar.layer.cornerRadius = 18
        avatar.clipsToBounds = true
        avatar.contentMode = .scaleAspectFill
        avatar.backgroundColor = Theme.card
        avatar.translatesAutoresizingMaskIntoConstraints = false
        avatar.widthAnchor.constraint(equalToConstant: 36).isActive = true
        avatar.heightAnchor.constraint(equalToConstant: 36).isActive = true
        authorLabel.font = UIFont.systemFont(ofSize: 15, weight: .semibold)
        authorLabel.textColor = Theme.text
        subsLabel.font = UIFont.systemFont(ofSize: 12)
        subsLabel.textColor = Theme.secondary
        let names = UIStackView(arrangedSubviews: [authorLabel, subsLabel])
        names.axis = .vertical
        names.spacing = 1
        names.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        authorLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        subsLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let channelTap = UIStackView(arrangedSubviews: [avatar, names])
        channelTap.axis = .horizontal
        channelTap.spacing = 10
        channelTap.alignment = .center
        channelTap.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(channelTapped)))
        channelTap.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        subscribeButton.heightAnchor.constraint(equalToConstant: 34).isActive = true
        subscribeButton.addTarget(self, action: #selector(subscribeTapped), for: .touchUpInside)
        let channelRow = UIStackView(arrangedSubviews: [channelTap, subscribeButton])
        channelRow.axis = .horizontal
        channelRow.spacing = 10
        channelRow.alignment = .center

        // Action buttons (scrollable, each button only as wide as its text)
        let actionStack = UIStackView(arrangedSubviews: [likeButton, shareButton, saveButton, downloadButton, qualityButton])
        actionStack.axis = .horizontal
        actionStack.spacing = 8
        actionStack.translatesAutoresizingMaskIntoConstraints = false
        for b in [likeButton, shareButton, saveButton, downloadButton, qualityButton] {
            b.heightAnchor.constraint(equalToConstant: 34).isActive = true
        }
        likeButton.addTarget(self, action: #selector(likeTapped), for: .touchUpInside)
        shareButton.addTarget(self, action: #selector(shareTapped), for: .touchUpInside)
        saveButton.addTarget(self, action: #selector(saveTapped), for: .touchUpInside)
        qualityButton.addTarget(self, action: #selector(qualityTapped), for: .touchUpInside)
        downloadButton.addTarget(self, action: #selector(downloadTapped), for: .touchUpInside)
        // progress of a running download, without reloading the whole page
        NotificationCenter.default.addObserver(self, selector: #selector(updateDownload), name: .downloadsChanged, object: nil)
        let actionScroll = UIScrollView()
        actionScroll.showsHorizontalScrollIndicator = false
        actionScroll.translatesAutoresizingMaskIntoConstraints = false
        actionScroll.addSubview(actionStack)
        NSLayoutConstraint.activate([
            actionScroll.heightAnchor.constraint(equalToConstant: 34),
            actionStack.leadingAnchor.constraint(equalTo: actionScroll.leadingAnchor),
            actionStack.trailingAnchor.constraint(equalTo: actionScroll.trailingAnchor),
            actionStack.topAnchor.constraint(equalTo: actionScroll.topAnchor),
            actionStack.bottomAnchor.constraint(equalTo: actionScroll.bottomAnchor),
            actionStack.heightAnchor.constraint(equalTo: actionScroll.heightAnchor)
        ])

        // Description card
        descStats.font = UIFont.systemFont(ofSize: 13, weight: .semibold)
        descStats.textColor = Theme.text
        descText.font = UIFont.systemFont(ofSize: 13)
        descText.textColor = Theme.text.withAlphaComponent(0.85)
        descText.numberOfLines = 3
        let more = UILabel()
        more.text = "…mehr"
        more.font = UIFont.systemFont(ofSize: 13, weight: .semibold)
        more.textColor = Theme.text
        let descStack = UIStackView(arrangedSubviews: [descStats, descText, more])
        descStack.axis = .vertical
        descStack.spacing = 4
        card(descCard, content: descStack)
        descCard.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(descTapped)))

        // Comments card
        commentsTitle.font = UIFont.systemFont(ofSize: 14, weight: .bold)
        commentsTitle.textColor = Theme.text
        commentAvatar.layer.cornerRadius = 12
        commentAvatar.clipsToBounds = true
        commentAvatar.backgroundColor = Theme.bg
        commentAvatar.contentMode = .scaleAspectFill
        commentAvatar.translatesAutoresizingMaskIntoConstraints = false
        commentAvatar.widthAnchor.constraint(equalToConstant: 24).isActive = true
        commentAvatar.heightAnchor.constraint(equalToConstant: 24).isActive = true
        commentText.font = UIFont.systemFont(ofSize: 13)
        commentText.textColor = Theme.text.withAlphaComponent(0.85)
        commentText.numberOfLines = 2
        let commentRow = UIStackView(arrangedSubviews: [commentAvatar, commentText])
        commentRow.axis = .horizontal
        commentRow.spacing = 10
        commentRow.alignment = .center
        let commentsStack = UIStackView(arrangedSubviews: [commentsTitle, commentRow])
        commentsStack.axis = .vertical
        commentsStack.spacing = 8
        card(commentsCard, content: commentsStack)
        commentsCard.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(commentsTapped)))

        let stack = UIStackView(arrangedSubviews: [titleBlock, channelRow, actionScroll, descCard, commentsCard])
        stack.axis = .vertical
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -12),
            stack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 12),
            stack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -14)
        ])
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func card(_ v: UIView, content: UIView) {
        v.backgroundColor = Theme.card
        v.layer.cornerRadius = 12
        content.translatesAutoresizingMaskIntoConstraints = false
        v.addSubview(content)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: v.leadingAnchor, constant: 12),
            content.trailingAnchor.constraint(equalTo: v.trailingAnchor, constant: -12),
            content.topAnchor.constraint(equalTo: v.topAnchor, constant: 10),
            content.bottomAnchor.constraint(equalTo: v.bottomAnchor, constant: -10)
        ])
    }

    func configure(video: Video, details: VideoDetails?, subscribed: Bool, favorite: Bool, liked: Bool,
                   quality: String?, commentPreview: Comment?, hasComments: Bool) {
        titleLabel.text = video.title
        var stats: [String] = []
        if let t = video.viewText, !t.isEmpty { stats.append(t) }
        if let t = details?.dateText ?? video.publishedText, !t.isEmpty { stats.append(t) }
        metaLabel.text = stats.joined(separator: " · ") + (stats.isEmpty ? "…mehr" : "  …mehr")

        authorLabel.text = video.author ?? ""
        subsLabel.text = details?.subText
        subsLabel.isHidden = details?.subText == nil
        avatar.setURL(J.url(details?.authorThumb ?? video.authorThumb))
        subscribeButton.isHidden = video.authorId == nil
        Theme.chip(subscribeButton, subscribed ? "Abonniert" : "Abonnieren", light: !subscribed)

        Theme.chip(likeButton, details?.likeText ?? "Mag ich", light: liked, icon: Icons.vec(18, Icons.drawThumbUp))
        Theme.chip(shareButton, "Teilen", icon: Icons.vec(18, Icons.drawShare))
        Theme.chip(saveButton, favorite ? "Gespeichert" : "Speichern",
                   icon: Icons.vec(18, favorite ? Icons.drawBookmarkFilled : Icons.drawBookmark))
        Theme.chip(qualityButton, quality ?? "Qualität", icon: Icons.vec(18, Icons.drawGear))
        downloadId = video.videoId
        updateDownload()

        descStats.text = stats.joined(separator: "   ")
        descStats.isHidden = stats.isEmpty
        let desc = details?.description ?? ""
        descText.text = desc.isEmpty ? (details == nil ? "Lädt …" : "Keine Beschreibung.") : desc

        commentsCard.isHidden = !hasComments && commentPreview == nil
        commentsTitle.text = "Kommentare"
        if let c = commentPreview {
            commentAvatar.isHidden = false
            commentAvatar.setURL(J.url(c.avatar))
            commentText.text = c.text
        } else {
            commentAvatar.isHidden = true
            commentText.text = "Kommentare ansehen"
        }
    }

    @objc private func channelTapped() { onChannel?() }
    @objc private func subscribeTapped() { onSubscribe?() }
    @objc private func likeTapped() { onLike?() }
    @objc private func shareTapped() { onShare?(shareButton) }
    @objc private func saveTapped() { onSave?() }
    @objc private func qualityTapped() { onQuality?() }
    @objc private func downloadTapped() { onDownload?() }

    @objc private func updateDownload() {
        guard let id = downloadId else { return }
        let text = Downloads.shared.buttonText(id)
        if downloadButton.title(for: .normal) == text.replacingOccurrences(of: "⬇ ", with: "") { return }
        let plain = text.replacingOccurrences(of: "⬇ ", with: "")
        Theme.chip(downloadButton, plain, light: Downloads.shared.item(id) != nil,
                   icon: plain.hasPrefix("✓") ? nil : Icons.vec(18, { Icons.download.draw(in: CGRect(x: 0, y: 0, width: 24, height: 24)) }))
    }
    @objc private func descTapped() { onDescription?() }
    @objc private func commentsTapped() { onComments?() }
}
