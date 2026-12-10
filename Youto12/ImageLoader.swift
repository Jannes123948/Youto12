import UIKit

final class ImageLoader {
    static let shared = ImageLoader()

    private let cache = NSCache<NSURL, UIImage>()
    private let session: URLSession

    private init() {
        cache.totalCostLimit = 40 * 1024 * 1024
        let c = URLSessionConfiguration.default
        c.urlCache = URLCache(memoryCapacity: 8 * 1024 * 1024, diskCapacity: 80 * 1024 * 1024, diskPath: "images")
        session = URLSession(configuration: c)
        NotificationCenter.default.addObserver(self, selector: #selector(memoryWarning),
                                               name: UIApplication.didReceiveMemoryWarningNotification, object: nil)
    }

    @objc private func memoryWarning() {
        cache.removeAllObjects()
    }

    @discardableResult
    func load(_ url: URL, done: @escaping (UIImage?) -> Void) -> URLSessionDataTask? {
        if let img = cache.object(forKey: url as NSURL) {
            done(img)
            return nil
        }
        // downloaded video: its stored picture (also without internet)
        if let f = Downloads.thumbFile(for: url), let data = try? Data(contentsOf: f), let img = UIImage(data: data) {
            cache.setObject(img, forKey: url as NSURL, cost: data.count)
            done(img)
            return nil
        }
        let task = session.dataTask(with: url) { [weak self] data, _, _ in
            var image: UIImage?
            if let data = data, let img = UIImage(data: data) {
                image = img
                self?.cache.setObject(img, forKey: url as NSURL, cost: data.count)
            }
            DispatchQueue.main.async { done(image) }
        }
        task.resume()
        return task
    }
}

final class RemoteImageView: UIImageView {
    private var task: URLSessionDataTask?
    private var currentURL: URL?

    func setURL(_ url: URL?) {
        if url == currentURL && image != nil { return }
        task?.cancel()
        task = nil
        currentURL = url
        image = nil
        guard let url = url else { return }
        task = ImageLoader.shared.load(url) { [weak self] img in
            guard let self = self, self.currentURL == url, let img = img else { return }
            self.image = img
        }
    }
}
