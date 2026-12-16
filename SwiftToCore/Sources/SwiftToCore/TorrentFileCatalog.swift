import Foundation

/// A video file exposed by the native torrent engine after torrent metadata is available.
public struct TorrentFileDescriptor: Equatable, Sendable, Identifiable {
    public let id: Int
    public let path: String
    public let size: Int64

    public init?(index: Int, path: String, size: Int64) {
        let normalizedPath = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard index >= 0, !normalizedPath.isEmpty, size >= 0 else {
            return nil
        }
        self.id = index
        self.path = normalizedPath
        self.size = size
    }

    public var fileExtension: String {
        URL(fileURLWithPath: path).pathExtension.lowercased()
    }
}

/// Conservative file selection for multi-file torrents.
/// Never silently picks one of several playable videos.
public struct TorrentFileCatalog: Equatable, Sendable {
    public enum Selection: Equatable, Sendable {
        case noPlayableFiles
        case automatic(TorrentFileDescriptor)
        case requiresUserChoice([TorrentFileDescriptor])
    }

    public static let playableExtensions: Set<String> = [
        "mp4", "m4v", "mov", "mkv", "avi", "ts", "webm", "mpg", "mpeg"
    ]

    public let files: [TorrentFileDescriptor]

    public init(files: [TorrentFileDescriptor]) {
        self.files = files
    }

    public var playableFiles: [TorrentFileDescriptor] {
        files
            .filter { Self.playableExtensions.contains($0.fileExtension) && $0.size > 0 }
            .sorted { $0.id < $1.id }
    }

    public var selection: Selection {
        switch playableFiles.count {
        case 0:
            return .noPlayableFiles
        case 1:
            return .automatic(playableFiles[0])
        default:
            return .requiresUserChoice(playableFiles)
        }
    }

    public func file(at index: Int) -> TorrentFileDescriptor? {
        files.first { $0.id == index }
    }
}
