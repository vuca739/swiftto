import XCTest
@testable import SwiftToCore

final class TorrentFileCatalogTests: XCTestCase {
    func testSinglePlayableFileIsSelectedAutomatically() throws {
        let video = try XCTUnwrap(TorrentFileDescriptor(
            index: 2, path: "Season 1/Episode 01.MKV", size: 900_000_000
        ))
        let subtitle = try XCTUnwrap(TorrentFileDescriptor(
            index: 3, path: "Season 1/Episode 01.srt", size: 80_000
        ))

        let catalog = TorrentFileCatalog(files: [subtitle, video])
        XCTAssertEqual(catalog.selection, .automatic(video))
    }

    func testMultiplePlayableFilesRequireExplicitChoice() throws {
        let first = try XCTUnwrap(TorrentFileDescriptor(index: 0, path: "movie.mp4", size: 10))
        let second = try XCTUnwrap(TorrentFileDescriptor(index: 1, path: "extras/trailer.mkv", size: 5))

        let catalog = TorrentFileCatalog(files: [second, first])
        XCTAssertEqual(catalog.selection, .requiresUserChoice([first, second]))
    }

    func testNoPlayableFilesReturnsEmptySelection() throws {
        let archive = try XCTUnwrap(TorrentFileDescriptor(index: 0, path: "movie.zip", size: 100))
        let empty = try XCTUnwrap(TorrentFileDescriptor(index: 1, path: "empty.mp4", size: 0))

        XCTAssertEqual(
            TorrentFileCatalog(files: [archive, empty]).selection,
            .noPlayableFiles
        )
    }

    func testRejectsInvalidDescriptors() {
        XCTAssertNil(TorrentFileDescriptor(index: -1, path: "movie.mp4", size: 1))
        XCTAssertNil(TorrentFileDescriptor(index: 0, path: "  ", size: 1))
        XCTAssertNil(TorrentFileDescriptor(index: 0, path: "movie.mp4", size: -1))
    }

    func testLookupUsesNativeFileIndex() throws {
        let first = try XCTUnwrap(TorrentFileDescriptor(index: 4, path: "a.mp4", size: 10))
        let second = try XCTUnwrap(TorrentFileDescriptor(index: 9, path: "b.mkv", size: 20))
        let catalog = TorrentFileCatalog(files: [first, second])

        XCTAssertEqual(catalog.file(at: 9), second)
        XCTAssertNil(catalog.file(at: 0))
    }
}
