import Foundation

/// Owns at most one torrent playback session at a time.
public actor PlaybackCoordinator {
    private let torrentEngine: any TorrentEngine
    private let policy: TorrentPlaybackPolicy
    private var activeSource: PlaybackSource?
    private var isTransitioning = false

    public init(
        torrentEngine: any TorrentEngine,
        policy: TorrentPlaybackPolicy = .constrainedDevice
    ) {
        self.torrentEngine = torrentEngine
        self.policy = policy
    }

    public func startTorrent(magnetURI: String) async throws -> ResolvedPlayback {
        try await startTorrent(input: TorrentInput.parseMagnet(magnetURI))
    }

    public func startTorrentFile(_ fileURL: URL) async throws -> ResolvedPlayback {
        try await startTorrent(input: TorrentInput.fromTorrentFile(fileURL))
    }

    public func startTorrent(input: TorrentInput) async throws -> ResolvedPlayback {
        guard !isTransitioning else {
            throw TorrentEngineError.playbackTransitionInProgress
        }

        isTransitioning = true
        defer { isTransitioning = false }

        // Stop and release the previous session before opening another source.
        await torrentEngine.stop()
        activeSource = nil

        let streamURL = try await torrentEngine.startSequentialPlayback(
            input: input,
            policy: policy
        )
        let source = PlaybackSource.torrent(input)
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

    public func currentPolicy() -> TorrentPlaybackPolicy {
        policy
    }
}
