import Foundation

/// Supplies bounded byte ranges to the localhost HTTP server.
/// Implementations must not buffer the complete media file in memory.
public protocol TorrentByteSource: Sendable {
    var fileSize: Int64 { get }
    func read(offset: Int64, length: Int) async throws -> Data
}

public enum TorrentByteSourceError: Error, Equatable {
    case invalidRange
    case shortRead
    case unavailable
}
