import Foundation

/// A playable result returned by Jellyfin or a stream provider such as AIOStreams/Comet.
/// The app presents these candidates and lets the user choose which one to play.
public struct PlaybackSourceCandidate: Equatable, Sendable, Identifiable {
    public enum Kind: String, Equatable, Sendable {
        case directStream
        case torrentMagnet
    }

    public let id: String
    public let title: String
    public let provider: String
    public let url: URL
    public let kind: Kind
    public let quality: String?
    public let detail: String?

    public init(
        id: String,
        title: String,
        provider: String,
        url: URL,
        kind: Kind,
        quality: String? = nil,
        detail: String? = nil
    ) throws {
        let cleanID = id.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanProvider = provider.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanID.isEmpty, !cleanTitle.isEmpty, !cleanProvider.isEmpty else {
            throw PlaybackSourceSelectionError.invalidCandidate
        }

        switch kind {
        case .directStream:
            guard
                let scheme = url.scheme?.lowercased(),
                scheme == "http" || scheme == "https",
                url.host != nil,
                url.user == nil,
                url.password == nil
            else {
                throw PlaybackSourceSelectionError.invalidStreamURL
            }
        case .torrentMagnet:
            guard url.absoluteString.lowercased().hasPrefix("magnet:?") else {
                throw PlaybackSourceSelectionError.invalidMagnetURL
            }
            _ = try TorrentInput.parseMagnet(url.absoluteString)
        }

        self.id = cleanID
        self.title = cleanTitle
        self.provider = cleanProvider
        self.url = url
        self.kind = kind
        self.quality = quality?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.detail = detail?.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public var playbackSource: PlaybackSource {
        switch kind {
        case .directStream:
            return .directStream(url: url, provider: provider)
        case .torrentMagnet:
            // Validation already happened at construction.
            return .torrent(.magnet(url.absoluteString))
        }
    }
}

public enum PlaybackSourceSelectionError: Error, Equatable {
    case invalidCandidate
    case invalidStreamURL
    case invalidMagnetURL
    case duplicateCandidateID
    case candidateNotFound
}

/// An immutable set of results. Multiple results are never silently auto-selected.
public struct PlaybackSourceCatalog: Equatable, Sendable {
    public enum Availability: Equatable, Sendable {
        case noSources
        case oneSource(PlaybackSourceCandidate)
        case chooseSource([PlaybackSourceCandidate])
    }

    public let candidates: [PlaybackSourceCandidate]

    public init(candidates: [PlaybackSourceCandidate]) throws {
        var seen = Set<String>()
        for candidate in candidates {
            guard seen.insert(candidate.id).inserted else {
                throw PlaybackSourceSelectionError.duplicateCandidateID
            }
        }
        self.candidates = candidates
    }

    public var availability: Availability {
        switch candidates.count {
        case 0:
            return .noSources
        case 1:
            return .oneSource(candidates[0])
        default:
            return .chooseSource(candidates)
        }
    }

    /// Returns only the exact result the user selected. No "first result" fallback.
    public func select(candidateID: String) throws -> PlaybackSourceCandidate {
        guard let candidate = candidates.first(where: { $0.id == candidateID }) else {
            throw PlaybackSourceSelectionError.candidateNotFound
        }
        return candidate
    }
}
