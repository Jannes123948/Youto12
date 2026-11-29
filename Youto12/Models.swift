import Foundation

struct Video: Codable {
    var videoId: String
    var title: String
    var author: String?
    var authorId: String?
    var lengthSeconds: Int?
    var viewText: String?
    var publishedText: String?
    /// Unix-Zeit, wenn genau bekannt (RSS-Feed)
    var published: Int?
    var liveNow: Bool?
    var isShort: Bool?

    init(videoId: String, title: String) {
        self.videoId = videoId
        self.title = title
    }

    var thumbnailURL: URL? {
        return URL(string: "https://i.ytimg.com/vi/\(videoId)/mqdefault.jpg")
    }

    var largeThumbnailURL: URL? {
        return URL(string: "https://i.ytimg.com/vi/\(videoId)/hqdefault.jpg")
    }

    /// Hochkant-Vorschaubild für Shorts (Originalformat ohne Balken).
    var portraitThumbnailURL: URL? {
        return URL(string: "https://i.ytimg.com/vi/\(videoId)/oar2.jpg")
    }

    var shareURL: URL? {
        if isShort == true { return URL(string: "https://www.youtube.com/shorts/\(videoId)") }
        return URL(string: "https://www.youtube.com/watch?v=\(videoId)")
    }
}

struct ChannelInfo {
    var authorId: String
    var author: String
    var thumbnail: String?
    var subText: String?
    var description: String?

    init(authorId: String, author: String) {
        self.authorId = authorId
        self.author = author
    }
}

struct VideoPage {
    var videos: [Video]
    var continuation: String?
}

struct SearchPage {
    var videos: [Video]
    var channels: [ChannelInfo]
    var continuation: String?
}

struct VideoDetails {
    var video: Video
    var description = ""
    var authorThumb: String?
    var subText: String?
    var dateText: String?
    var hlsURL: URL?
    var master: HLSMaster?
    var muxedURL: URL?
    var audioURL: URL?
    var dash: [DashFormat] = []
    var recommended: [Video] = []

    init(video: Video) {
        self.video = video
    }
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
