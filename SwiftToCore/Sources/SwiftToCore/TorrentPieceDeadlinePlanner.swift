import Foundation

/// Maps an AVPlayer byte request to libtorrent-style time-critical piece deadlines.
/// Offsets are absolute within the torrent, not relative to the selected file.
public struct TorrentPieceDeadline: Equatable, Sendable {
    public let pieceIndex: Int
    public let deadlineMilliseconds: Int
    public let priority: Int

    public init(pieceIndex: Int, deadlineMilliseconds: Int, priority: Int = 7) {
        self.pieceIndex = pieceIndex
        self.deadlineMilliseconds = deadlineMilliseconds
        self.priority = priority
    }
}

public enum TorrentPieceDeadlinePlanner {
    public enum PlanningError: Error, Equatable {
        case invalidFileLayout
        case invalidPieceLength
        case invalidByteRange
    }

    /// - Parameters:
    ///   - fileOffsetInTorrent: Absolute byte offset where this file begins in the torrent.
    ///   - fileSize: Selected file length in bytes.
    ///   - requestedRange: Byte range relative to the selected file, inclusive.
    ///   - pieceLength: Torrent piece length in bytes.
    ///   - lookAheadBytes: Additional bytes to schedule after the current AVPlayer request.
    ///   - initialDeadlineMilliseconds: Deadline for the first piece in the window.
    ///   - deadlineStepMilliseconds: Added deadline per subsequent piece.
    ///   - maximumPieces: Hard cap to keep scheduling work bounded on low-memory devices.
    public static func plan(
        fileOffsetInTorrent: Int64,
        fileSize: Int64,
        requestedRange: ClosedRange<Int64>,
        pieceLength: Int64,
        lookAheadBytes: Int64 = 2 * 1_024 * 1_024,
        initialDeadlineMilliseconds: Int = 1_000,
        deadlineStepMilliseconds: Int = 750,
        maximumPieces: Int = 64
    ) throws -> [TorrentPieceDeadline] {
        guard fileOffsetInTorrent >= 0, fileSize > 0 else {
            throw PlanningError.invalidFileLayout
        }
        guard pieceLength > 0 else {
            throw PlanningError.invalidPieceLength
        }
        guard requestedRange.lowerBound >= 0,
              requestedRange.upperBound >= requestedRange.lowerBound,
              requestedRange.upperBound < fileSize,
              lookAheadBytes >= 0,
              maximumPieces > 0,
              initialDeadlineMilliseconds >= 0,
              deadlineStepMilliseconds >= 0 else {
            throw PlanningError.invalidByteRange
        }

        let (absoluteStart, startOverflow) = fileOffsetInTorrent.addingReportingOverflow(requestedRange.lowerBound)
        let (absoluteEndBase, endOverflow) = fileOffsetInTorrent.addingReportingOverflow(requestedRange.upperBound)
        guard !startOverflow, !endOverflow else { throw PlanningError.invalidFileLayout }

        let (fileEnd, fileEndOverflow) = fileOffsetInTorrent.addingReportingOverflow(fileSize - 1)
        guard !fileEndOverflow else { throw PlanningError.invalidFileLayout }

        let (lookAheadEnd, lookAheadOverflow) = absoluteEndBase.addingReportingOverflow(lookAheadBytes)
        let absoluteEnd = lookAheadOverflow ? fileEnd : min(lookAheadEnd, fileEnd)

        let firstPiece = absoluteStart / pieceLength
        let lastPiece = absoluteEnd / pieceLength
        let totalPieces = lastPiece - firstPiece + 1
        let count = min(totalPieces, Int64(maximumPieces))

        return (0..<Int(count)).map { offset in
            let (step, stepOverflow) = offset.multipliedReportingOverflow(by: deadlineStepMilliseconds)
            let (deadline, deadlineOverflow) = initialDeadlineMilliseconds.addingReportingOverflow(step)
            let safeDeadline = (stepOverflow || deadlineOverflow) ? Int.max : deadline
            return TorrentPieceDeadline(
                pieceIndex: Int(firstPiece) + offset,
                deadlineMilliseconds: safeDeadline
            )
        }
    }
}
