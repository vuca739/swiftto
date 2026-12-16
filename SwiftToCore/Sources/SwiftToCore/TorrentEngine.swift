import Foundation

/// Adapter boundary for a future iOS-compatible torrent engine.
/// Implementations must support foreground sequential playback and bounded storage.
public protocol TorrentEngine: Sendable {
    func startSequentialPlayback(magnetURI: String) async throws -> URL
    func stop() async
}

public enum TorrentEngineError: Error, Equatable {
    case invalidMagnetURI
    case engineUnavailable
}
