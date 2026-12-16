import Foundation

/// A normalized source description shared by Jellyfin and standalone playback.
public enum PlaybackSource: Equatable, Sendable {
    case jellyfin(itemID: String)
    case torrent(magnetURI: String)
}

/// The normalized result handed to the app's player layer.
public struct ResolvedPlayback: Equatable, Sendable {
    public let source: PlaybackSource
    public let streamURL: URL

    public init(source: PlaybackSource, streamURL: URL) {
        self.source = source
        self.streamURL = streamURL
    }
}
