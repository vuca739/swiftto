import Foundation

/// Parses the Stremio-compatible `{ "streams": [...] }` response used by
/// addons and aggregators such as Comet and AIOStreams.
public enum StremioStreamParser {
    public static func parse(
        data: Data,
        providerFallback: String,
        idPrefix: String = "stream"
    ) throws -> [PlaybackSourceCandidate] {
        let object = try JSONSerialization.jsonObject(with: data)
        guard
            let root = object as? [String: Any],
            let streams = root["streams"] as? [[String: Any]]
        else {
            throw StremioStreamParserError.invalidResponse
        }

        let fallback = providerFallback.trimmingCharacters(in: .whitespacesAndNewlines)
        var results: [PlaybackSourceCandidate] = []

        for (index, stream) in streams.enumerated() {
            let name = (stream["name"] as? String)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let title = (stream["title"] as? String)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let provider = name?.components(separatedBy: .newlines).first?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let providerName = (provider?.isEmpty == false ? provider : nil) ?? fallback
            let displayTitle = (title?.isEmpty == false ? title : nil)
                ?? (name?.isEmpty == false ? name : nil)
                ?? "Stream \(index + 1)"

            guard !providerName.isEmpty else { continue }

            if let rawURL = stream["url"] as? String,
               let url = URL(string: rawURL.trimmingCharacters(in: .whitespacesAndNewlines)) {
                let kind: PlaybackSourceCandidate.Kind?
                switch url.scheme?.lowercased() {
                case "http", "https":
                    kind = .directStream
                case "magnet":
                    kind = .torrentMagnet
                default:
                    kind = nil
                }

                if let kind,
                   let candidate = try? PlaybackSourceCandidate(
                    id: "\(idPrefix)-\(index)",
                    title: displayTitle,
                    provider: providerName,
                    url: url,
                    kind: kind,
                    quality: qualityHint(from: title ?? "")
                   ) {
                    results.append(candidate)
                    continue
                }
            }

            // Stremio torrent results often carry infoHash/fileIdx instead of a URL.
            if let infoHash = stream["infoHash"] as? String,
               isBTIH(infoHash),
               let magnet = URL(string: "magnet:?xt=urn:btih:\(infoHash.lowercased())"),
               let candidate = try? PlaybackSourceCandidate(
                id: "\(idPrefix)-\(index)",
                title: displayTitle,
                provider: providerName,
                url: magnet,
                kind: .torrentMagnet,
                quality: qualityHint(from: title ?? "")
               ) {
                results.append(candidate)
            }
        }

        return results
    }

    private static func isBTIH(_ value: String) -> Bool {
        let hash = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return hash.count == 40 && hash.unicodeScalars.allSatisfy {
            CharacterSet(charactersIn: "0123456789abcdefABCDEF").contains($0)
        }
    }

    private static func qualityHint(from title: String) -> String? {
        let upper = title.uppercased()
        for marker in ["2160P", "4K", "1080P", "720P", "480P", "HDR", "DV"] {
            if upper.contains(marker) { return marker }
        }
        return nil
    }
}

public enum StremioStreamParserError: Error, Equatable {
    case invalidResponse
}
