import Foundation
import AVFoundation

/// HLS master manifest from YouTube. iOS 12 cannot play VP9, so only H.264 variants (avc1) are kept.
/// Choosing a quality means serving a master playlist that contains only that resolution.
final class HLSMaster {
    struct Variant {
        let info: String
        let uri: String
        let height: Int
        let bandwidth: Int
    }

    let header: [String]
    let variants: [Variant]

    init?(text: String) {
        guard text.hasPrefix("#EXTM3U") else { return nil }
        var header: [String] = []
        var variants: [Variant] = []
        let lines = text.components(separatedBy: .newlines)
        var i = 0
        while i < lines.count {
            let line = lines[i]
            if line.hasPrefix("#EXT-X-STREAM-INF") {
                var j = i + 1
                while j < lines.count && (lines[j].isEmpty || lines[j].hasPrefix("#")) { j += 1 }
                if j < lines.count {
                    let codecs = HLSMaster.attribute(line, "CODECS") ?? ""
                    if codecs.isEmpty || codecs.contains("avc1") {
                        variants.append(Variant(info: line, uri: lines[j], height: HLSMaster.height(line),
                                                bandwidth: Int(HLSMaster.attribute(line, "BANDWIDTH") ?? "") ?? 0))
                    }
                }
                i = j + 1
                continue
            }
            if !line.isEmpty { header.append(line) }
            i += 1
        }
        guard !variants.isEmpty else { return nil }
        self.header = header
        self.variants = variants
    }

    /// Available heights (for portrait shorts, the shorter side), highest first.
    var heights: [Int] {
        return Array(Set(variants.map { $0.height }.filter { $0 > 0 })).sorted(by: >)
    }

    func playlist(maxHeight: Int?) -> String {
        var chosen = variants
        if let maxH = maxHeight {
            let fitting = variants.filter { $0.height <= maxH }
            if let best = fitting.map({ $0.height }).max() {
                chosen = fitting.filter { $0.height == best }
            }
        }
        var out = header
        for v in chosen {
            out.append(v.info)
            out.append(v.uri)
        }
        return out.joined(separator: "\n") + "\n"
    }

    private static func attribute(_ line: String, _ name: String) -> String? {
        guard let r = line.range(of: name + "=") else { return nil }
        let rest = line[r.upperBound...]
        if rest.hasPrefix("\"") {
            let body = rest.dropFirst()
            guard let end = body.firstIndex(of: "\"") else { return nil }
            return String(body[..<end])
        }
        return String(rest.prefix(while: { $0 != "," }))
    }

    private static func height(_ line: String) -> Int {
        guard let res = attribute(line, "RESOLUTION") else { return 0 }
        let parts = res.split(separator: "x").compactMap { Int($0) }
        guard parts.count == 2 else { return 0 }
        return min(parts[0], parts[1])
    }
}

/// Serves the customized master playlist to AVPlayer via its own URL scheme.
final class HLSLoader: NSObject, AVAssetResourceLoaderDelegate {
    static let scheme = "youto12hls"
    static let queue = DispatchQueue(label: "youto12.hls")

    private let data: Data

    init(playlist: String) {
        data = Data(playlist.utf8)
    }

    func resourceLoader(_ resourceLoader: AVAssetResourceLoader,
                        shouldWaitForLoadingOfRequestedResource loadingRequest: AVAssetResourceLoadingRequest) -> Bool {
        guard loadingRequest.request.url?.scheme == HLSLoader.scheme else { return false }
        loadingRequest.dataRequest?.respond(with: data)
        loadingRequest.finishLoading()
        return true
    }
}
