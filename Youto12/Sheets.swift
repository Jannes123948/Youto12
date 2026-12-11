import UIKit

// MARK: - Panel from the bottom (container)

/// Shows any content in a card that slides up from the bottom (dimmed background, grabber, title).
final class BottomSheetController: UIViewController {
    private let content: UIViewController
    private let titleText: String?
    private let tall: Bool
    private let dim = UIView()
    private let card = UIView()
    private let titleLabel = UILabel()
    private var heightConstraint: NSLayoutConstraint!
    private var shown = false

    init(title: String?, content: UIViewController, tall: Bool) {
        self.content = content
        self.titleText = title
        self.tall = tall
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .overFullScreen
        modalPresentationCapturesStatusBarAppearance = true
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var preferredStatusBarStyle: UIStatusBarStyle { return Theme.statusBar }

    private var headerHeight: CGFloat { return titleText == nil ? 22 : 56 }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        dim.backgroundColor = UIColor(white: 0, alpha: 0.55)
        dim.alpha = 0
        dim.frame = view.bounds
        dim.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        dim.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(closeTapped)))
        view.addSubview(dim)

        card.backgroundColor = Theme.sheet
        card.layer.cornerRadius = 14
        card.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        card.clipsToBounds = true
        card.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(card)

        let grabber = UIView()
        grabber.backgroundColor = UIColor(white: 0.45, alpha: 1)
        grabber.layer.cornerRadius = 2.5
        grabber.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(grabber)

        titleLabel.text = titleText
        titleLabel.font = UIFont.systemFont(ofSize: 18, weight: .bold)
        titleLabel.textColor = Theme.text
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(titleLabel)

        let close = UIButton(type: .system)
        Icons.set(close, Icons.close, tint: Theme.text)
        close.imageEdgeInsets = UIEdgeInsets(top: 3, left: 3, bottom: 3, right: 3)
        close.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)
        close.translatesAutoresizingMaskIntoConstraints = false
        close.isHidden = titleText == nil
        card.addSubview(close)

        addChild(content)
        content.view.translatesAutoresizingMaskIntoConstraints = false
        content.view.backgroundColor = .clear
        card.addSubview(content.view)
        content.didMove(toParent: self)

        heightConstraint = card.heightAnchor.constraint(equalToConstant: targetHeight())
        NSLayoutConstraint.activate([
            card.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            card.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            card.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            heightConstraint,
            grabber.topAnchor.constraint(equalTo: card.topAnchor, constant: 8),
            grabber.centerXAnchor.constraint(equalTo: card.centerXAnchor),
            grabber.widthAnchor.constraint(equalToConstant: 36),
            grabber.heightAnchor.constraint(equalToConstant: 5),
            titleLabel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
            titleLabel.topAnchor.constraint(equalTo: card.topAnchor, constant: 22),
            close.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -8),
            close.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
            close.widthAnchor.constraint(equalToConstant: 44),
            close.heightAnchor.constraint(equalToConstant: 44),
            content.view.topAnchor.constraint(equalTo: card.topAnchor, constant: headerHeight),
            content.view.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            content.view.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            content.view.bottomAnchor.constraint(equalTo: card.bottomAnchor)
        ])

        let pan = UIPanGestureRecognizer(target: self, action: #selector(panned(_:)))
        card.addGestureRecognizer(pan)
        pan.cancelsTouchesInView = false
        pan.delegate = nil
    }

    private func targetHeight() -> CGFloat {
        let maxH = view.bounds.height * (tall ? 0.78 : 0.7)
        if tall { return maxH }
        let bottom = UIApplication.shared.keyWindow?.safeAreaInsets.bottom ?? 0
        let h = content.preferredContentSize.height + headerHeight + bottom + 8
        return min(max(h, 120), maxH)
    }

    override func preferredContentSizeDidChange(forChildContentContainer container: UIContentContainer) {
        super.preferredContentSizeDidChange(forChildContentContainer: container)
        guard heightConstraint != nil else { return }
        heightConstraint.constant = targetHeight()
        UIView.animate(withDuration: 0.25) { self.view.layoutIfNeeded() }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        guard !shown else { return }
        heightConstraint.constant = targetHeight()
        view.layoutIfNeeded()
        card.transform = CGAffineTransform(translationX: 0, y: heightConstraint.constant)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !shown else { return }
        shown = true
        UIView.animate(withDuration: 0.3, delay: 0, usingSpringWithDamping: 0.9, initialSpringVelocity: 0.5,
                       options: [], animations: {
            self.card.transform = .identity
            self.dim.alpha = 1
        }, completion: nil)
    }

    @objc private func closeTapped() { close(nil) }

    @objc private func panned(_ g: UIPanGestureRecognizer) {
        let y = max(0, g.translation(in: view).y)
        switch g.state {
        case .changed:
            card.transform = CGAffineTransform(translationX: 0, y: y)
        case .ended, .cancelled:
            if y > 100 || g.velocity(in: view).y > 800 {
                close(nil)
            } else {
                UIView.animate(withDuration: 0.2) { self.card.transform = .identity }
            }
        default:
            break
        }
    }

    func close(_ then: (() -> Void)?) {
        UIView.animate(withDuration: 0.22, animations: {
            self.card.transform = CGAffineTransform(translationX: 0, y: self.card.bounds.height)
            self.dim.alpha = 0
        }, completion: { _ in
            self.dismiss(animated: false, completion: then)
        })
    }
}

// MARK: - Menu with submenus

struct MenuEntry {
    var icon: String?
    var title: String
    var detail: String?
    var checked = false
    var destructive = false
    var action: (() -> Void)?
    var submenu: (() -> (String, [MenuEntry]))?

    init(_ title: String, icon: String? = nil, detail: String? = nil, checked: Bool = false,
         action: (() -> Void)? = nil) {
        self.title = title
        self.icon = icon
        self.detail = detail
        self.checked = checked
        self.action = action
    }

    static func sub(_ title: String, icon: String?, detail: String?, _ make: @escaping () -> (String, [MenuEntry])) -> MenuEntry {
        var e = MenuEntry(title, icon: icon, detail: detail)
        e.submenu = make
        return e
    }
}

final class MenuViewController: UITableViewController {
    private var pages: [(title: String?, entries: [MenuEntry])]
    private let rowHeight: CGFloat = 52

    init(entries: [MenuEntry]) {
        pages = [(title: nil, entries: entries)]
        super.init(style: .plain)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private var page: (title: String?, entries: [MenuEntry]) { return pages[pages.count - 1] }
    private var hasBack: Bool { return pages.count > 1 }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = rowHeight
        tableView.indicatorStyle = Theme.indicator
        updateSize()
    }

    private func updateSize() {
        let rows = CGFloat(page.entries.count + (hasBack ? 1 : 0))
        preferredContentSize = CGSize(width: 320, height: rows * rowHeight + 8)
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return page.entries.count + (hasBack ? 1 : 0)
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .value1, reuseIdentifier: nil)
        cell.backgroundColor = .clear
        cell.selectedBackgroundView = Theme.selectionView()
        cell.textLabel?.textColor = Theme.text
        cell.textLabel?.font = UIFont.systemFont(ofSize: 16)
        cell.detailTextLabel?.textColor = Theme.secondary
        cell.detailTextLabel?.font = UIFont.systemFont(ofSize: 14)
        cell.tintColor = Theme.text
        if hasBack && indexPath.row == 0 {
            cell.textLabel?.text = "‹   " + (page.title ?? "Zurück")
            cell.textLabel?.font = UIFont.systemFont(ofSize: 16, weight: .semibold)
            return cell
        }
        let e = page.entries[indexPath.row - (hasBack ? 1 : 0)]
        if let code = e.icon, let img = Icons.menu(code) {
            cell.imageView?.image = img
            cell.imageView?.tintColor = Theme.text
            cell.textLabel?.text = e.title
        } else {
            cell.textLabel?.text = (e.icon.map { $0 + "   " } ?? "") + e.title
        }
        if e.destructive { cell.textLabel?.textColor = Theme.accent }
        cell.detailTextLabel?.text = e.detail.map { e.submenu != nil ? $0 + "  ›" : $0 } ?? (e.submenu != nil ? "›" : nil)
        cell.accessoryType = e.checked ? .checkmark : .none
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        if hasBack && indexPath.row == 0 {
            pages.removeLast()
            reloadPage()
            return
        }
        let e = page.entries[indexPath.row - (hasBack ? 1 : 0)]
        if let make = e.submenu {
            let (title, entries) = make()
            pages.append((title: title, entries: entries))
            reloadPage()
            return
        }
        let sheet = parent as? BottomSheetController
        if let sheet = sheet {
            sheet.close { e.action?() }
        } else {
            e.action?()
        }
    }

    private func reloadPage() {
        UIView.transition(with: tableView, duration: 0.18, options: .transitionCrossDissolve,
                          animations: { self.tableView.reloadData() }, completion: nil)
        updateSize()
    }
}

extension UIViewController {
    func presentMenu(_ entries: [MenuEntry], title: String? = nil) {
        let sheet = BottomSheetController(title: title, content: MenuViewController(entries: entries), tall: false)
        present(sheet, animated: false, completion: nil)
    }

    func presentSheet(title: String, content: UIViewController) {
        present(BottomSheetController(title: title, content: content, tall: true), animated: false, completion: nil)
    }
}

// MARK: - Description

final class DescriptionViewController: UIViewController {
    private let video: Video
    private let details: VideoDetails?

    init(video: Video, details: VideoDetails?) {
        self.video = video
        self.details = details
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        let text = UITextView()
        text.backgroundColor = .clear
        text.isEditable = false
        text.dataDetectorTypes = [.link]
        text.indicatorStyle = Theme.indicator
        text.textContainerInset = UIEdgeInsets(top: 4, left: 12, bottom: 30, right: 12)
        text.linkTextAttributes = [NSAttributedString.Key.foregroundColor: UIColor(red: 0.45, green: 0.7, blue: 1, alpha: 1)]
        text.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(text)
        NSLayoutConstraint.activate([
            text.topAnchor.constraint(equalTo: view.topAnchor),
            text.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            text.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            text.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])

        let out = NSMutableAttributedString()
        out.append(NSAttributedString(string: video.title + "\n\n", attributes: [
            .font: UIFont.systemFont(ofSize: 18, weight: .bold), .foregroundColor: Theme.text]))
        var stats: [String] = []
        if let l = details?.likeText { stats.append("👍 " + l) }
        if let v = video.viewText { stats.append(v) }
        if let d = details?.dateText ?? video.publishedText { stats.append(d) }
        if !stats.isEmpty {
            out.append(NSAttributedString(string: stats.joined(separator: "   ·   ") + "\n\n", attributes: [
                .font: UIFont.systemFont(ofSize: 14, weight: .semibold), .foregroundColor: Theme.text]))
        }
        let desc = details?.description ?? ""
        out.append(NSAttributedString(string: desc.isEmpty ? "Keine Beschreibung." : desc, attributes: [
            .font: UIFont.systemFont(ofSize: 15), .foregroundColor: Theme.text.withAlphaComponent(0.88)]))
        text.attributedText = out
    }
}

// MARK: - Comments

final class CommentCell: UITableViewCell {
    static let reuse = "CommentCell"
    private let avatar = RemoteImageView()
    private let header = UILabel()
    private let body = UILabel()
    private let footer = UILabel()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none
        avatar.layer.cornerRadius = 16
        avatar.clipsToBounds = true
        avatar.backgroundColor = Theme.card
        avatar.contentMode = .scaleAspectFill
        header.font = UIFont.systemFont(ofSize: 12)
        header.textColor = Theme.secondary
        body.font = UIFont.systemFont(ofSize: 14)
        body.textColor = Theme.text
        body.numberOfLines = 0
        footer.font = UIFont.systemFont(ofSize: 12)
        footer.textColor = Theme.secondary
        for v in [avatar, header, body, footer] as [UIView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            contentView.addSubview(v)
        }
        NSLayoutConstraint.activate([
            avatar.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 14),
            avatar.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 12),
            avatar.widthAnchor.constraint(equalToConstant: 32),
            avatar.heightAnchor.constraint(equalToConstant: 32),
            header.leadingAnchor.constraint(equalTo: avatar.trailingAnchor, constant: 12),
            header.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -14),
            header.topAnchor.constraint(equalTo: avatar.topAnchor),
            body.leadingAnchor.constraint(equalTo: header.leadingAnchor),
            body.trailingAnchor.constraint(equalTo: header.trailingAnchor),
            body.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 3),
            footer.leadingAnchor.constraint(equalTo: header.leadingAnchor),
            footer.trailingAnchor.constraint(equalTo: header.trailingAnchor),
            footer.topAnchor.constraint(equalTo: body.bottomAnchor, constant: 6),
            footer.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -12)
        ])
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(_ c: Comment) {
        avatar.setURL(J.url(c.avatar))
        header.text = [c.author, c.published ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
        body.text = c.text
        var f: [String] = []
        if let l = c.likes, !l.isEmpty, l != "0" { f.append("👍 " + l) }
        if let r = c.replies, !r.isEmpty, r != "0" { f.append(r + " Antworten") }
        footer.text = f.isEmpty ? " " : f.joined(separator: "     ")
    }
}

final class CommentsViewController: UITableViewController {
    private var comments: [Comment]
    private var token: String?
    private var loading = false
    private let videoId: String?

    init(initial: [Comment], token: String?, videoId: String? = nil) {
        comments = initial
        self.token = token
        self.videoId = videoId
        super.init(style: .plain)
    }

    /// "Kommentar hinzufügen …" above the list
    private func makeWriteHeader() -> UIView {
        let box = UIView(frame: CGRect(x: 0, y: 0, width: 320, height: 56))
        let b = UIButton(type: .system)
        b.setTitle("Kommentar hinzufügen …", for: .normal)
        b.setTitleColor(Theme.secondary, for: .normal)
        b.titleLabel?.font = UIFont.systemFont(ofSize: 15)
        b.contentHorizontalAlignment = .left
        b.contentEdgeInsets = UIEdgeInsets(top: 0, left: 14, bottom: 0, right: 14)
        b.backgroundColor = Theme.card
        b.layer.cornerRadius = 18
        b.frame = CGRect(x: 12, y: 10, width: 296, height: 36)
        b.autoresizingMask = [.flexibleWidth]
        b.addTarget(self, action: #selector(writeTapped), for: .touchUpInside)
        box.addSubview(b)
        return box
    }

    @objc private func writeTapped() {
        guard let id = videoId else { return }
        guard Account.isLoggedIn else {
            return showAlert("Anmelden", "Zum Kommentieren melde dich mit Google an: Mediathek → ⚙ → „Mit Google anmelden“.")
        }
        let a = UIAlertController(title: "Kommentar", message: "Öffentlich als \(Account.name ?? "dein Konto")", preferredStyle: .alert)
        a.addTextField { tf in
            tf.placeholder = "Kommentar schreiben …"
            tf.autocapitalizationType = .sentences
            tf.keyboardAppearance = Theme.keyboard
        }
        a.addAction(UIAlertAction(title: "Abbrechen", style: .cancel, handler: nil))
        a.addAction(UIAlertAction(title: "Senden", style: .default) { [weak self, weak a] _ in
            let text = (a?.textFields?.first?.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return }
            InnerTube.shared.createComment(id, text: text) { r in
                guard let self = self else { return }
                switch r {
                case .success:
                    self.comments.insert(Comment(author: Account.name ?? "Du", avatar: nil, text: text,
                                                 published: "gerade eben", likes: nil, replies: nil), at: 0)
                    self.tableView.backgroundView = nil
                    self.tableView.reloadData()
                case .failure(let e):
                    self.showAlert("Kommentar nicht gesendet", e.localizedDescription)
                }
            }
        })
        present(a, animated: true, completion: nil)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.backgroundColor = .clear
        tableView.separatorColor = Theme.separator
        tableView.indicatorStyle = Theme.indicator
        tableView.estimatedRowHeight = 90
        tableView.rowHeight = UITableView.automaticDimension
        tableView.register(CommentCell.self, forCellReuseIdentifier: CommentCell.reuse)
        tableView.tableFooterView = UIView()
        if videoId != nil { tableView.tableHeaderView = makeWriteHeader() }
        if comments.isEmpty { loadMore() }
    }

    private func loadMore() {
        guard let t = token, !loading else {
            if comments.isEmpty && token == nil {
                tableView.backgroundView = MessageView(message: "Keine Kommentare (oder deaktiviert).", loading: false)
            }
            return
        }
        loading = true
        if comments.isEmpty { tableView.backgroundView = MessageView(message: nil, loading: true) }
        InnerTube.shared.comments(t) { [weak self] r in
            guard let self = self else { return }
            self.loading = false
            switch r {
            case .success(let (list, next)):
                self.comments += list
                self.token = next
                self.tableView.backgroundView = self.comments.isEmpty
                    ? MessageView(message: "Keine Kommentare.", loading: false) : nil
            case .failure(let e):
                self.token = nil
                if self.comments.isEmpty {
                    self.tableView.backgroundView = MessageView(message: "Fehler: \(e.localizedDescription)", loading: false)
                }
            }
            self.tableView.reloadData()
        }
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return comments.count
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: CommentCell.reuse, for: indexPath) as! CommentCell
        cell.configure(comments[indexPath.row])
        return cell
    }

    override func tableView(_ tableView: UITableView, willDisplay cell: UITableViewCell, forRowAt indexPath: IndexPath) {
        if indexPath.row >= comments.count - 4 { loadMore() }
    }
}
