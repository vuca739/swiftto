import XCTest
@testable import SwiftToCore

final class TorrentInputTests: XCTestCase {
    func testParsesValidMagnetURI() throws {
        let input = try TorrentInput.parseMagnet(
            "magnet:?xt=urn:btih:0123456789012345678901234567890123456789&dn=Sample"
        )
        XCTAssertEqual(
            input,
            .magnet("magnet:?xt=urn:btih:0123456789012345678901234567890123456789&dn=Sample")
        )
    }

    func testRejectsMagnetWithoutInfoHash() {
        XCTAssertThrowsError(try TorrentInput.parseMagnet("magnet:?dn=missing-hash")) { error in
            XCTAssertEqual(error as? TorrentEngineError, .invalidMagnetURI)
        }
    }

    func testAcceptsTorrentFileURL() throws {
        let url = URL(fileURLWithPath: "/tmp/sample.torrent")
        XCTAssertEqual(try TorrentInput.fromTorrentFile(url), .torrentFile(url))
    }

    func testRejectsNonTorrentFileURL() {
        XCTAssertThrowsError(
            try TorrentInput.fromTorrentFile(URL(fileURLWithPath: "/tmp/sample.mp4"))
        ) { error in
            XCTAssertEqual(error as? TorrentEngineError, .invalidTorrentFile)
        }
    }

    func testConstrainedPolicyHasBoundedResources() {
        let policy = TorrentPlaybackPolicy.constrainedDevice
        XCTAssertEqual(policy.maximumMemoryBufferBytes, 32 * 1_024 * 1_024)
        XCTAssertEqual(policy.maximumDiskCacheBytes, 512 * 1_024 * 1_024)
        XCTAssertEqual(policy.maximumPeerConnections, 16)
        XCTAssertTrue(policy.prioritizesSequentialPieces)
        XCTAssertFalse(policy.allowsBackgroundDownload)
    }
}
