import Foundation

/// A normalized source description shared by Jellyfin and standalone playback.
public enum PlaybackSource: Equatable, Sendable {
    case jellyfin(itemID: String)
    case directStream(url: URL, provider: String)
    case torrent(TorrentInput)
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
