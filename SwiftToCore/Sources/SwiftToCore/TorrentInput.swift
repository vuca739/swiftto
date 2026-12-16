import Foundation

/// A user-selected torrent source. File URLs are expected to come from the document picker.
public enum TorrentInput: Equatable, Sendable {
    case magnet(String)
    case torrentFile(URL)

    public static func parseMagnet(_ value: String) throws -> TorrentInput {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard
            let components = URLComponents(string: trimmed),
            components.scheme?.lowercased() == "magnet",
            components.queryItems?.contains(where: {
                $0.name.lowercased() == "xt" &&
                ($0.value?.lowercased().hasPrefix("urn:btih:") == true ||
                 $0.value?.lowercased().hasPrefix("urn:btmh:") == true)
            }) == true
        else {
            throw TorrentEngineError.invalidMagnetURI
        }
        return .magnet(trimmed)
    }

    public static func fromTorrentFile(_ url: URL) throws -> TorrentInput {
        guard url.isFileURL, url.pathExtension.lowercased() == "torrent" else {
            throw TorrentEngineError.invalidTorrentFile
        }
        return .torrentFile(url)
    }
}
