import XCTest
@testable import SwiftToCore

final class PlaybackSourceCandidateTests: XCTestCase {
    private func direct(
        id: String,
        provider: String = "Comet",
        quality: String? = "1080p"
    ) throws -> PlaybackSourceCandidate {
        try PlaybackSourceCandidate(
            id: id,
            title: "Example stream",
            provider: provider,
            url: URL(string: "https://cdn.example/video.m3u8")!,
            kind: .directStream,
            quality: quality
        )
    }

    func testMultipleLinksRequireExplicitSelection() throws {
        let first = try direct(id: "comet-1080")
        let second = try direct(id: "aio-4k", provider: "AIOStreams", quality: "4K")
        let catalog = try PlaybackSourceCatalog(candidates: [first, second])

        guard case let .chooseSource(results) = catalog.availability else {
            return XCTFail("Multiple results must be presented for user choice")
        }
        XCTAssertEqual(results, [first, second])
        XCTAssertEqual(try catalog.select(candidateID: "aio-4k"), second)
    }

    func testSingleLinkIsReportedWithoutInventingAlternatives() throws {
        let candidate = try direct(id: "only-one")
        let catalog = try PlaybackSourceCatalog(candidates: [candidate])
        XCTAssertEqual(catalog.availability, .oneSource(candidate))
    }

    func testEmptyCatalogHasNoSources() throws {
        XCTAssertEqual(try PlaybackSourceCatalog(candidates: []).availability, .noSources)
    }

    func testDuplicateIDsAreRejected() throws {
        let first = try direct(id: "same")
        let second = try direct(id: "same", provider: "AIOStreams")
        XCTAssertThrowsError(try PlaybackSourceCatalog(candidates: [first, second])) {
            XCTAssertEqual($0 as? PlaybackSourceSelectionError, .duplicateCandidateID)
        }
    }

    func testUnsafeDirectURLIsRejected() {
        XCTAssertThrowsError(try PlaybackSourceCandidate(
            id: "bad", title: "Bad", provider: "Test",
            url: URL(string: "file:///etc/passwd")!,
            kind: .directStream
        ))
        XCTAssertThrowsError(try PlaybackSourceCandidate(
            id: "credentials", title: "Bad", provider: "Test",
            url: URL(string: "https://user:pass@example.com/video")!,
            kind: .directStream
        ))
    }

    func testMagnetCandidateUsesTorrentPlaybackSource() throws {
        let magnet = URL(string: "magnet:?xt=urn:btih:0123456789012345678901234567890123456789&dn=Film")!
        let candidate = try PlaybackSourceCandidate(
            id: "torrent-1", title: "Film torrent", provider: "Comet",
            url: magnet, kind: .torrentMagnet, quality: "1080p"
        )
        guard case .torrent(.magnet(_)) = candidate.playbackSource else {
            return XCTFail("Magnet candidates must resolve to torrent playback")
        }
    }

    func testUnknownSelectionDoesNotFallbackToFirstLink() throws {
        let catalog = try PlaybackSourceCatalog(candidates: [direct(id: "known")])
        XCTAssertThrowsError(try catalog.select(candidateID: "missing")) {
            XCTAssertEqual($0 as? PlaybackSourceSelectionError, .candidateNotFound)
        }
    }
}
