import Foundation

#if canImport(SwiftToRustTorrent)
import SwiftToRustTorrent

/// Owns the embedded Rust/librqbit session used by SwiftTo playback.
public actor NativeTorrentEngine: TorrentEngine {
    private var native: NativeTorrentHandle?
    private var server: TorrentHTTPRangeServer?
    private var selectedFile: TorrentFileDescriptor?

    public init() {}

    public func prepare(
        input: TorrentInput,
        policy: TorrentPlaybackPolicy = .constrainedDevice
    ) async throws -> [TorrentFileDescriptor] {
        await stop()
        let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("SwiftToTorrent", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        guard let handle = NativeTorrentHandle(saveDirectory: directory) else {
            throw TorrentEngineError.engineUnavailable
        }
        try handle.start(input)
        native = handle

        let deadline = Date().addingTimeInterval(120)
        while Date() < deadline {
            let files = try handle.files()
            let playable = TorrentFileCatalog(files: files).playableFiles
            if !playable.isEmpty { return playable }
            try await Task.sleep(nanoseconds: 500_000_000)
        }
        throw TorrentEngineError.engineUnavailable
    }

    /// The user must choose a file when the torrent contains multiple videos.
    public func play(file: TorrentFileDescriptor) async throws -> URL {
        guard let native,
              let actual = try native.files().first(where: { $0.id == file.id }),
              actual.size == file.size else {
            throw TorrentEngineError.invalidTorrentFile
        }
        let source = NativeTorrentByteSource(native: native, fileIndex: file.id, fileSize: actual.size)
        let rangeServer = try TorrentHTTPRangeServer(
            source: source,
            contentType: Self.mimeType(for: file.fileExtension)
        )
        let url = try await rangeServer.start()
        server?.stop()
        server = rangeServer
        selectedFile = actual
        return url
    }

    public func startSequentialPlayback(
        input: TorrentInput,
        policy: TorrentPlaybackPolicy
    ) async throws -> URL {
        let files = try await prepare(input: input, policy: policy)
        guard files.count == 1, let file = files.first else {
            throw TorrentEngineError.fileSelectionRequired
        }
        return try await play(file: file)
    }

    public func stop() async {
        server?.stop()
        server = nil
        selectedFile = nil
        native?.stop()
        native = nil
    }

    private static func mimeType(for ext: String) -> String {
        switch ext.lowercased() {
        case "mkv": return "video/x-matroska"
        case "mov": return "video/quicktime"
        case "webm": return "video/webm"
        case "avi": return "video/x-msvideo"
        case "ts": return "video/mp2t"
        default: return "video/mp4"
        }
    }
}

private final class NativeTorrentHandle: @unchecked Sendable {
    private let lock = NSLock()
    private var pointer: OpaquePointer?

    init?(saveDirectory: URL) {
        var created: OpaquePointer?
        created = saveDirectory.path.withCString { STTorrentCreate($0) }
        guard let created else { return nil }
        pointer = created
    }

    deinit {
        lock.lock()
        let current = pointer
        pointer = nil
        lock.unlock()
        if let current { STTorrentDestroy(current) }
    }

    func start(_ input: TorrentInput) throws {
        lock.lock()
        defer { lock.unlock() }
        guard let pointer else { throw TorrentEngineError.engineUnavailable }
        let result: Int32
        switch input {
        case let .magnet(uri):
            result = uri.withCString { STTorrentStartMagnet(pointer, $0) }
        case let .torrentFile(url):
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }
            result = url.path.withCString { STTorrentStartTorrentFile(pointer, $0) }
        }
        guard result == 0 else { throw TorrentEngineError.engineUnavailable }
    }

    func files() throws -> [TorrentFileDescriptor] {
        lock.lock()
        defer { lock.unlock() }
        guard let pointer else { throw TorrentEngineError.engineUnavailable }
        let count = Int(STTorrentGetFileCount(pointer))
        guard count >= 0 else { throw TorrentEngineError.engineUnavailable }
        return (0..<count).compactMap { index in
            var pathBuffer = [CChar](repeating: 0, count: 16_384)
            var size: UInt64 = 0
            let result = pathBuffer.withUnsafeMutableBufferPointer {
                STTorrentGetFileInfo(pointer, Int32(index), $0.baseAddress, $0.count, &size)
            }
            guard result == 0, let fileSize = Int64(exactly: size) else { return nil }
            return TorrentFileDescriptor(index: index, path: String(cString: pathBuffer), size: fileSize)
        }
    }

    func readAt(fileIndex: Int, offset: Int64, length: Int) throws -> Data {
        guard offset >= 0, length > 0 else { throw TorrentByteSourceError.invalidRange }
        lock.lock()
        defer { lock.unlock() }
        guard let pointer else { throw TorrentByteSourceError.unavailable }
        var data = Data(count: length)
        let result = data.withUnsafeMutableBytes { raw in
            STTorrentReadAt(
                pointer,
                Int32(fileIndex),
                UInt64(offset),
                raw.bindMemory(to: UInt8.self).baseAddress,
                raw.count
            )
        }
        guard result == length else { throw TorrentByteSourceError.unavailable }
        return data
    }

    func stop() {
        lock.lock()
        defer { lock.unlock() }
        if let pointer { STTorrentStop(pointer) }
    }
}

private final class NativeTorrentByteSource: TorrentByteSource, @unchecked Sendable {
    let fileSize: Int64
    private let native: NativeTorrentHandle
    private let fileIndex: Int

    init(native: NativeTorrentHandle, fileIndex: Int, fileSize: Int64) {
        self.native = native
        self.fileIndex = fileIndex
        self.fileSize = fileSize
    }

    func read(offset: Int64, length: Int) async throws -> Data {
        guard offset >= 0, length > 0, offset <= fileSize,
              Int64(length) <= fileSize - offset else {
            throw TorrentByteSourceError.invalidRange
        }
        return try await Task.detached(priority: .userInitiated) {
            try self.native.readAt(fileIndex: self.fileIndex, offset: offset, length: length)
        }.value
    }
}
#else
public actor NativeTorrentEngine: TorrentEngine {
    public init() {}
    public func startSequentialPlayback(input: TorrentInput, policy: TorrentPlaybackPolicy) async throws -> URL {
        throw TorrentEngineError.engineUnavailable
    }
    public func stop() async {}
}
#endif
