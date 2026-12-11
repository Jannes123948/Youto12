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
    var authorThumb: String?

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
    var likeText: String?
    /// YouTube's count when the user has liked it (toggled button), e.g. "72" for "71"
    var likeTextLiked: String?
    /// "LIKE", "DISLIKE", "INDIFFERENT" (signed in)
    var likeStatus: String?
    /// e.g. "2,4 Mio." from the comments panel
    var commentCount: String?
    /// e.g. "@iClassic"
    var channelHandle: String?
    var commentsToken: String?
    var captions: [CaptionTrack] = []
    /// Which stream path is used (for the stream info)
    var sourceName = ""
    /// Played from a download (file in `muxedURL`): its quality, e.g. "720p"
    var offlineLabel: String?
    /// the downloaded file (or offline package of ③)
    var offlineURL: URL?

    init(video: Video) {
        self.video = video
    }
}

struct CaptionTrack {
    let name: String
    let languageCode: String
    let url: String
    let isAuto: Bool
}

struct Cue {
    let start: Double
    let end: Double
    let text: String
}

struct Comment {
    var author: String
    var avatar: String?
    var text: String
    var published: String?
    var likes: String?
    var replies: String?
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
