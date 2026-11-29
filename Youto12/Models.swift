import Foundation

// MARK: - Tolerantes Decoding (Instanzen liefern Zahlen mal als Int, mal als String)

struct Lossy<T: Decodable>: Decodable {
    let value: T?
    init(from decoder: Decoder) throws {
        value = try? T(from: decoder)
    }
}

extension KeyedDecodingContainer {
    func str(_ k: Key) -> String? {
        return try? decode(String.self, forKey: k)
    }

    func flexString(_ k: Key) -> String? {
        if let s = try? decode(String.self, forKey: k) { return s }
        if let i = try? decode(Int.self, forKey: k) { return String(i) }
        return nil
    }

    func flexInt(_ k: Key) -> Int? {
        if let i = try? decode(Int.self, forKey: k) { return i }
        if let d = try? decode(Double.self, forKey: k), d.isFinite { return Int(d) }
        if let s = try? decode(String.self, forKey: k) { return Int(s) }
        return nil
    }

    func bool(_ k: Key) -> Bool? {
        return try? decode(Bool.self, forKey: k)
    }

    func lossyArray<T: Decodable>(_ type: T.Type, _ k: Key) -> [T] {
        let list = (try? decode([Lossy<T>].self, forKey: k)) ?? []
        return list.compactMap { $0.value }
    }
}

// MARK: - Modelle

struct Thumbnail: Decodable {
    let url: String
    let width: Int?

    enum K: String, CodingKey { case url, width }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        url = try c.decode(String.self, forKey: .url)
        width = c.flexInt(.width)
    }
}

func bestThumbnail(_ list: [Thumbnail], near target: Int) -> String? {
    guard !list.isEmpty else { return nil }
    return list.min(by: { abs(($0.width ?? 0) - target) < abs(($1.width ?? 0) - target) })?.url
}

struct Video: Codable {
    var videoId: String
    var title: String
    var author: String?
    var authorId: String?
    var lengthSeconds: Int?
    var viewCount: Int?
    var published: Int?
    var publishedText: String?
    var liveNow: Bool?

    enum CodingKeys: String, CodingKey {
        case videoId, title, author, authorId, lengthSeconds, viewCount, published, publishedText, liveNow
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        videoId = try c.decode(String.self, forKey: .videoId)
        title = c.str(.title) ?? ""
        author = c.str(.author)
        authorId = c.str(.authorId)
        lengthSeconds = c.flexInt(.lengthSeconds)
        viewCount = c.flexInt(.viewCount)
        published = c.flexInt(.published)
        publishedText = c.str(.publishedText)
        liveNow = c.bool(.liveNow)
    }

    var thumbnailURL: URL? {
        return URL(string: "https://i.ytimg.com/vi/\(videoId)/mqdefault.jpg")
    }

    var shareURL: URL? {
        return URL(string: "https://www.youtube.com/watch?v=\(videoId)")
    }
}

struct VideoList: Decodable {
    let items: [Video]
    init(from decoder: Decoder) throws {
        items = try Array<Lossy<Video>>(from: decoder).compactMap { $0.value }
    }
}

struct VideoPage: Decodable {
    let videos: [Video]
    let continuation: String?

    enum K: String, CodingKey { case videos, continuation }

    init(from decoder: Decoder) throws {
        if let c = try? decoder.container(keyedBy: K.self) {
            videos = c.lossyArray(Video.self, .videos)
            continuation = c.str(.continuation)
        } else {
            // Ältere Invidious-Versionen liefern direkt ein Array
            videos = try Array<Lossy<Video>>(from: decoder).compactMap { $0.value }
            continuation = nil
        }
    }
}

struct ChannelInfo: Decodable {
    let author: String
    let authorId: String
    let thumbnail: String?
    let subCount: Int?
    let description: String?

    enum K: String, CodingKey { case author, authorId, authorThumbnails, subCount, description }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        author = c.str(.author) ?? ""
        authorId = try c.decode(String.self, forKey: .authorId)
        thumbnail = bestThumbnail(c.lossyArray(Thumbnail.self, .authorThumbnails), near: 176)
        subCount = c.flexInt(.subCount)
        description = c.str(.description)
    }
}

enum SearchItem: Decodable {
    case video(Video)
    case channel(ChannelInfo)
    case other

    enum K: String, CodingKey { case type }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        let type = c.str(.type) ?? "video"
        switch type {
        case "video":
            if let v = try? Video(from: decoder) { self = .video(v) } else { self = .other }
        case "channel":
            if let ch = try? ChannelInfo(from: decoder) { self = .channel(ch) } else { self = .other }
        default:
            self = .other
        }
    }
}

struct SearchList: Decodable {
    let items: [SearchItem]
    init(from decoder: Decoder) throws {
        items = try Array<Lossy<SearchItem>>(from: decoder).compactMap { $0.value }
    }
}

struct Format: Decodable {
    let url: String?
    let type: String
    let label: String?
    let bitrate: Int
    let itag: String?

    enum K: String, CodingKey { case url, type, qualityLabel, resolution, quality, bitrate, itag }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        url = c.str(.url)
        type = c.str(.type) ?? ""
        label = c.str(.qualityLabel) ?? c.str(.resolution) ?? c.str(.quality)
        bitrate = c.flexInt(.bitrate) ?? 0
        itag = c.flexString(.itag)
    }
}

struct VideoDetails: Decodable {
    let video: Video
    let description: String
    let authorThumb: String?
    let likeCount: Int?
    let subCountText: String?
    let formatStreams: [Format]
    let adaptiveFormats: [Format]
    let hlsUrl: String?
    let recommended: [Video]

    enum K: String, CodingKey {
        case description, authorThumbnails, likeCount, subCountText, formatStreams, adaptiveFormats, hlsUrl, recommendedVideos
    }

    init(from decoder: Decoder) throws {
        video = try Video(from: decoder)
        let c = try decoder.container(keyedBy: K.self)
        description = c.str(.description) ?? ""
        authorThumb = bestThumbnail(c.lossyArray(Thumbnail.self, .authorThumbnails), near: 100)
        likeCount = c.flexInt(.likeCount)
        subCountText = c.str(.subCountText)
        formatStreams = c.lossyArray(Format.self, .formatStreams)
        adaptiveFormats = c.lossyArray(Format.self, .adaptiveFormats)
        hlsUrl = c.str(.hlsUrl)
        recommended = c.lossyArray(Video.self, .recommendedVideos)
    }
}

struct InstanceStats: Decodable {
    struct Software: Decodable {
        let name: String?
        let version: String?
    }
    let software: Software?
}

// MARK: - Lokal gespeichert

struct ChannelRef: Codable {
    let authorId: String
    var author: String
    var thumbnail: String?
}

struct HistoryEntry: Codable {
    var video: Video
    var date: Double
    var position: Double
}
