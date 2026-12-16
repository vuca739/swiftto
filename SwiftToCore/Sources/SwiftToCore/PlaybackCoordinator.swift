import Foundation

/// Owns at most one torrent playback session at a time.
/// The actual player remains in the iOS app target; this type coordinates source resolution.
public actor PlaybackCoordinator {
    private let torrentEngine: any TorrentEngine
    private var activeSource: PlaybackSource?

    public init(torrentEngine: any TorrentEngine) {
        self.torrentEngine = torrentEngine
    }

    public func startTorrent(magnetURI: String) async throws -> ResolvedPlayback {
        guard magnetURI.lowercased().hasPrefix("magnet:") else {
            throw TorrentEngineError.invalidMagnetURI
        }

        await torrentEngine.stop()
        activeSource = nil

        let streamURL = try await torrentEngine.startSequentialPlayback(magnetURI: magnetURI)
        let source = PlaybackSource.torrent(magnetURI: magnetURI)
        activeSource = source
        return ResolvedPlayback(source: source, streamURL: streamURL)
    }

    public func stop() async {
        await torrentEngine.stop()
        activeSource = nil
    }

    public func currentSource() -> PlaybackSource? {
        activeSource
    }
}
