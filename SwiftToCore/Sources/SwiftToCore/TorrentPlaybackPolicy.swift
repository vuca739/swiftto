import Foundation

/// Resource limits tuned for older iPads with 2 GB RAM.
/// Cache limits are caps, not targets; the engine should evict data as playback advances.
public struct TorrentPlaybackPolicy: Equatable, Sendable {
    public let maximumMemoryBufferBytes: Int
    public let maximumDiskCacheBytes: Int
    public let maximumPeerConnections: Int
    public let prioritizesSequentialPieces: Bool
    public let allowsBackgroundDownload: Bool

    public init(
        maximumMemoryBufferBytes: Int = 32 * 1_024 * 1_024,
        maximumDiskCacheBytes: Int = 512 * 1_024 * 1_024,
        maximumPeerConnections: Int = 16,
        prioritizesSequentialPieces: Bool = true,
        allowsBackgroundDownload: Bool = false
    ) {
        self.maximumMemoryBufferBytes = max(8 * 1_024 * 1_024, maximumMemoryBufferBytes)
        self.maximumDiskCacheBytes = max(64 * 1_024 * 1_024, maximumDiskCacheBytes)
        self.maximumPeerConnections = min(32, max(4, maximumPeerConnections))
        self.prioritizesSequentialPieces = prioritizesSequentialPieces
        self.allowsBackgroundDownload = allowsBackgroundDownload
    }

    public static let constrainedDevice = TorrentPlaybackPolicy()
}
