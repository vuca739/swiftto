import Foundation

#if canImport(SwiftToTorrent)
import SwiftToTorrent

/// Owns the single native libtorrent session used by SwiftTo playback.
public actor NativeTorrentEngine: TorrentEngine {
    private var native: NativeTorrentHandle?
    private var server: TorrentHTTPRangeServer?
    private var selectedFile: TorrentFileDescriptor?

    public init() {}

    /// Starts metadata discovery and returns every playable file.
    /// Multiple video files are deliberately returned for explicit user selection.
    public func prepare(
        input: TorrentInput,
        policy: TorrentPlaybackPolicy = .constrainedDevice
    ) async throws -> [TorrentFileDescriptor] {
        await stop()
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("SwiftToTorrent", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        guard let handle = NativeTorrentHandle(saveDirectory: directory) else {
            throw TorrentEngineError.engineUnavailable
        }
        try handle.start(input)
        native = handle

        let deadline = Date().addingTimeInterval(120)
        while Date() < deadline {
            let status = try handle.status()
            if status.hasMetadata != 0 {
                let files = try handle.files()
                let playable = TorrentFileCatalog(files: files).playableFiles
                guard !playable.isEmpty else { throw TorrentEngineError.invalidTorrentFile }
                return playable
            }
            try await Task.sleep(nanoseconds: 250_000_000)
        }
        throw TorrentEngineError.engineUnavailable
    }

    /// Selects exactly one file, then exposes it through the bounded localhost Range server.
    public func play(file: TorrentFileDescriptor) async throws -> URL {
        guard let native,
              let actual = try native.files().first(where: { $0.id == file.id }),
              actual.size == file.size else {
            throw TorrentEngineError.invalidTorrentFile
        }
        try native.selectFile(index: file.id)
        let layout = try native.layout(fileIndex: file.id)
        let source = NativeTorrentByteSource(
            native: native,
            fileIndex: file.id,
            fileSize: actual.size,
            fileOffset: layout.fileOffset,
            pieceLength: layout.pieceLength
        )
        let contentType = Self.mimeType(for: file.fileExtension)
        let rangeServer = try TorrentHTTPRangeServer(source: source, contentType: contentType)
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

/// Serializes C ABI calls and keeps the opaque native pointer alive across async reads.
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

    func status() throws -> STTorrentStatus {
        lock.lock()
        defer { lock.unlock() }
        guard let pointer else { throw TorrentEngineError.engineUnavailable }
        var value = STTorrentStatus()
        guard STTorrentGetStatus(pointer, &value) == 0 else {
            throw TorrentEngineError.engineUnavailable
        }
        return value
    }

    func files() throws -> [TorrentFileDescriptor] {
        lock.lock()
        defer { lock.unlock() }
        guard let pointer else { throw TorrentEngineError.engineUnavailable }
        let count = Int(STTorrentGetFileCount(pointer))
        guard count >= 0 else { throw TorrentEngineError.engineUnavailable }
        return (0..<count).compactMap { index in
            let size = STTorrentGetFileSize(pointer, Int32(index))
            guard size >= 0 else { return nil }
            var pathBuffer = [CChar](repeating: 0, count: 16_384)
            let result = pathBuffer.withUnsafeMutableBufferPointer {
                STTorrentGetFilePath(pointer, Int32(index), $0.baseAddress, $0.count)
            }
            guard result == 0 else { return nil }
            return TorrentFileDescriptor(index: index, path: String(cString: pathBuffer), size: size)
        }
    }

    func selectFile(index: Int) throws {
        lock.lock()
        defer { lock.unlock() }
        guard let pointer, STTorrentSelectFile(pointer, Int32(index)) == 0 else {
            throw TorrentEngineError.engineUnavailable
        }
    }

    func layout(fileIndex: Int) throws -> (fileOffset: Int64, pieceLength: Int64) {
        lock.lock()
        defer { lock.unlock() }
        guard let pointer else { throw TorrentEngineError.engineUnavailable }
        var value = STTorrentStatus()
        guard STTorrentGetStatus(pointer, &value) == 0,
              value.pieceLength > 0 else {
            throw TorrentEngineError.engineUnavailable
        }
        let offset = STTorrentGetFileOffset(pointer, Int32(fileIndex))
        guard offset >= 0 else { throw TorrentEngineError.engineUnavailable }
        return (offset, Int64(value.pieceLength))
    }

    func mapRange(fileIndex: Int, offset: Int64, length: Int64) throws -> (Int32, Int32) {
        lock.lock()
        defer { lock.unlock() }
        guard let pointer else { throw TorrentEngineError.engineUnavailable }
        var first: Int32 = 0
        var last: Int32 = 0
        let result = STTorrentMapFileRange(pointer, Int32(fileIndex), offset, length, &first, &last)
        guard result == 0 else { throw TorrentByteSourceError.unavailable }
        return (first, last)
    }

    func prioritize(first: Int32, last: Int32, stepMilliseconds: Int32) throws {
        lock.lock()
        defer { lock.unlock() }
        guard let pointer,
              STTorrentPrioritizePieces(pointer, first, last, stepMilliseconds) == 0 else {
            throw TorrentByteSourceError.unavailable
        }
    }

    func readPiece(_ index: Int32, capacity: Int) throws -> Data {
        lock.lock()
        defer { lock.unlock() }
        guard let pointer, capacity > 0 else { throw TorrentByteSourceError.unavailable }
        var data = Data(count: capacity)
        var bytesRead = 0
        let result = data.withUnsafeMutableBytes { raw in
            STTorrentReadPiece(
                pointer,
                index,
                45_000,
                raw.bindMemory(to: UInt8.self).baseAddress,
                raw.count,
                &bytesRead
            )
        }
        guard result == 0, bytesRead >= 0, bytesRead <= data.count else {
            throw TorrentByteSourceError.unavailable
        }
        data.count = bytesRead
        return data
    }

    func stop() {
        lock.lock()
        defer { lock.unlock() }
        if let pointer { STTorrentStop(pointer) }
    }
}

/// Reads only the pieces intersecting an AVPlayer byte range; never caches the full file.
private final class NativeTorrentByteSource: TorrentByteSource, @unchecked Sendable {
    let fileSize: Int64
    private let native: NativeTorrentHandle
    private let fileIndex: Int
    private let fileOffset: Int64
    private let pieceLength: Int64

    init(native: NativeTorrentHandle, fileIndex: Int, fileSize: Int64, fileOffset: Int64, pieceLength: Int64) {
        self.native = native
        self.fileIndex = fileIndex
        self.fileSize = fileSize
        self.fileOffset = fileOffset
        self.pieceLength = pieceLength
    }

    func read(offset: Int64, length: Int) async throws -> Data {
        try await Task.detached(priority: .userInitiated) {
            try self.readSynchronously(offset: offset, length: length)
        }.value
    }

    private func readSynchronously(offset: Int64, length: Int) throws -> Data {
        guard offset >= 0, length > 0, Int64(length) <= fileSize - offset else {
            throw TorrentByteSourceError.invalidRange
        }
        let end = offset + Int64(length) - 1
        let (first, last) = try native.mapRange(fileIndex: fileIndex, offset: offset, length: Int64(length))
        let absoluteStart = fileOffset + offset
        let absoluteEnd = fileOffset + end
        let lookAhead = try TorrentPieceDeadlinePlanner.plan(
            fileOffsetInTorrent: fileOffset,
            fileSize: fileSize,
            requestedRange: offset...end,
            pieceLength: pieceLength
        )
        if let firstDeadline = lookAhead.first, let lastDeadline = lookAhead.last {
            guard let firstPiece = Int32(exactly: firstDeadline.pieceIndex),
                  let lastPiece = Int32(exactly: lastDeadline.pieceIndex) else {
                throw TorrentByteSourceError.invalidRange
            }
            try native.prioritize(first: firstPiece, last: lastPiece, stepMilliseconds: 750)
        }
        var output = Data()
        output.reserveCapacity(length)
        for piece in first...last {
            let pieceData = try native.readPiece(piece, capacity: Int(pieceLength))
            let pieceStart = Int64(piece) * pieceLength
            let pieceEnd = pieceStart + Int64(pieceData.count) - 1
            let copyStart = max(absoluteStart, pieceStart)
            let copyEnd = min(absoluteEnd, pieceEnd)
            guard copyEnd >= copyStart else { continue }
            let lower = Int(copyStart - pieceStart)
            let upper = Int(copyEnd - pieceStart)
            output.append(pieceData[lower...upper])
        }
        guard output.count == length else { throw TorrentByteSourceError.shortRead }
        return output
    }
}
#else
/// The native XCFramework is supplied by the libtorrent iOS build workflow.
public actor NativeTorrentEngine: TorrentEngine {
    public init() {}

    public func startSequentialPlayback(
        input: TorrentInput,
        policy: TorrentPlaybackPolicy
    ) async throws -> URL {
        throw TorrentEngineError.engineUnavailable
    }

    public func stop() async {}
}
#endif
