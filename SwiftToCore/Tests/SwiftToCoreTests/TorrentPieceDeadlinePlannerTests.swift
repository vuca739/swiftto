import XCTest
@testable import SwiftToCore

final class TorrentPieceDeadlinePlannerTests: XCTestCase {
    func testMapsByteRangeToTorrentPieceIndexes() throws {
        let plan = try TorrentPieceDeadlinePlanner.plan(
            fileOffsetInTorrent: 10_000,
            fileSize: 100_000,
            requestedRange: 5_000...9_999,
            pieceLength: 16_384,
            lookAheadBytes: 0
        )
        XCTAssertEqual(plan.map(\.pieceIndex), [0, 1])
        XCTAssertEqual(plan.map(\.deadlineMilliseconds), [1_000, 1_750])
    }

    func testMapsFileOffsetAcrossTorrentPieceBoundary() throws {
        let plan = try TorrentPieceDeadlinePlanner.plan(
            fileOffsetInTorrent: 15_000,
            fileSize: 80_000,
            requestedRange: 0...20_000,
            pieceLength: 16_384,
            lookAheadBytes: 0
        )
        XCTAssertEqual(plan.map(\.pieceIndex), [0, 1, 2])
        XCTAssertEqual(plan.map(\.deadlineMilliseconds), [1_000, 1_750, 2_500])
    }

    func testLookAheadSchedulesUpcomingPieces() throws {
        let plan = try TorrentPieceDeadlinePlanner.plan(
            fileOffsetInTorrent: 0,
            fileSize: 1_000_000,
            requestedRange: 0...9_999,
            pieceLength: 16_384,
            lookAheadBytes: 32_768
        )
        XCTAssertEqual(plan.map(\.pieceIndex), [0, 1, 2])
    }

    func testCapsScheduledPieces() throws {
        let plan = try TorrentPieceDeadlinePlanner.plan(
            fileOffsetInTorrent: 0,
            fileSize: 10_000_000,
            requestedRange: 0...9_000_000,
            pieceLength: 16_384,
            lookAheadBytes: 0,
            maximumPieces: 12
        )
        XCTAssertEqual(plan.count, 12)
    }

    func testRejectsRangeOutsideSelectedFile() {
        XCTAssertThrowsError(
            try TorrentPieceDeadlinePlanner.plan(
                fileOffsetInTorrent: 0,
                fileSize: 1_000,
                requestedRange: 0...1_000,
                pieceLength: 16_384
            )
        ) { error in
            XCTAssertEqual(error as? TorrentPieceDeadlinePlanner.PlanningError, .invalidByteRange)
        }
    }

    func testRejectsZeroPieceLength() {
        XCTAssertThrowsError(
            try TorrentPieceDeadlinePlanner.plan(
                fileOffsetInTorrent: 0,
                fileSize: 1_000,
                requestedRange: 0...100,
                pieceLength: 0
            )
        ) { error in
            XCTAssertEqual(error as? TorrentPieceDeadlinePlanner.PlanningError, .invalidPieceLength)
        }
    }
}
