import XCTest
@testable import SwiftToCore

final class StremioStreamParserTests: XCTestCase {
    func testParsesDirectLinksAndKeepsProviderLabels() throws {
        let data = Data(#"""
        {
          "streams": [
            {"name":"Comet","title":"1080p • WEB-DL","url":"https://cdn.example/movie.m3u8"},
            {"name":"AIOStreams","title":"4K HDR","url":"https://cdn.example/movie-4k.mp4"}
          ]
        }
        """#.utf8)

        let results = try StremioStreamParser.parse(data: data, providerFallback: "Addon")
        XCTAssertEqual(results.count, 2)
        XCTAssertEqual(results[0].provider, "Comet")
        XCTAssertEqual(results[0].quality, "1080P")
        XCTAssertEqual(results[1].provider, "AIOStreams")
        XCTAssertEqual(results[1].quality, "4K")
        XCTAssertEqual(results[1].kind, .directStream)
    }

    func testParsesTorrentInfoHashIntoSelectableMagnetLink() throws {
        let hash = "0123456789012345678901234567890123456789"
        let data = Data("""
        {"streams":[{"name":"Comet","title":"1080p","infoHash":"\(hash)","fileIdx":0}]}
        """.utf8)

        let results = try StremioStreamParser.parse(data: data, providerFallback: "Addon")
        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(results[0].kind, .torrentMagnet)
        XCTAssertTrue(results[0].url.absoluteString.contains(hash))
    }

    func testInvalidStreamsAreSkippedWithoutLosingValidChoices() throws {
        let data = Data(#"""
        {
          "streams": [
            {"name":"Bad","title":"Unsupported","url":"file:///etc/passwd"},
            {"name":"Good","title":"720p","url":"https://cdn.example/good.mp4"},
            {"name":"Bad hash","infoHash":"not-a-hash"}
          ]
        }
        """#.utf8)

        let results = try StremioStreamParser.parse(data: data, providerFallback: "Addon")
        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(results[0].provider, "Good")
    }

    func testMalformedResponseFailsClearly() {
        XCTAssertThrowsError(
            try StremioStreamParser.parse(data: Data(#"{"streams":"wrong"}"#.utf8), providerFallback: "Addon")
        ) {
            XCTAssertEqual($0 as? StremioStreamParserError, .invalidResponse)
        }
    }
}
