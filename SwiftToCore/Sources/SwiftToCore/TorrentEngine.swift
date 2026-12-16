import Foundation

/// Adapter boundary for an iOS-compatible torrent engine.
/// Implementations must expose a local playable URL and enforce the supplied resource policy.
public protocol TorrentEngine: Sendable {
    func startSequentialPlayback(
        input: TorrentInput,
        policy: TorrentPlaybackPolicy
    ) async throws -> URL
    func stop() async
}

public enum TorrentEngineError: Error, Equatable {
    case invalidMagnetURI
    case invalidTorrentFile
    case engineUnavailable
    case playbackTransitionInProgress
    case fileSelectionRequired
}
