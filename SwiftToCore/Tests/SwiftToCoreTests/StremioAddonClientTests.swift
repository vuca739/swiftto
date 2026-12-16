import XCTest
@testable import SwiftToCore

final class StremioAddonClientTests: XCTestCase {
    func testBuildsMovieStreamURLFromManifestURLAndPreservesToken() throws {
        let url = try StremioAddonClient.streamURL(
            baseURL: "https://addon.example/manifest.json?token=abc",
            contentType: .movie,
            contentID: "tt1234567"
        )
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        XCTAssertEqual(components?.path, "/stream/movie/tt1234567.json")
        XCTAssertEqual(components?.queryItems?.first(where: { $0.name == "token" })?.value, "abc")
    }

    func testBuildsSeriesURLWithSeasonAndEpisodeID() throws {
        let url = try StremioAddonClient.streamURL(
            baseURL: "https://addon.example",
            contentType: .series,
            contentID: "tt1234567:2:4"
        )
        XCTAssertEqual(url.path, "/stream/series/tt1234567:2:4.json")
    }

    func testRejectsPathTraversalInContentID() {
        XCTAssertThrowsError(
            try StremioAddonClient.streamURL(
                baseURL: "https://addon.example",
                contentType: .movie,
                contentID: "../secret"
            )
        ) {
            XCTAssertEqual($0 as? StremioAddonClientError, .invalidContentID)
        }
    }

    func testRejectsAddonCredentialsInURL() {
        XCTAssertThrowsError(
            try StremioAddonConfiguration(
                id: "comet",
                name: "Comet",
                baseURL: "https://user:password@addon.example"
            )
        ) {
            XCTAssertEqual($0 as? StremioAddonClientError, .invalidAddonConfiguration)
        }
    }

    func testConfigurationAcceptsManifestAndBaseURL() throws {
        let manifest = try StremioAddonConfiguration(
            id: "aio-streams",
            name: "AIOStreams",
            baseURL: "https://addon.example/manifest.json"
        )
        let base = try StremioAddonConfiguration(
            id: "comet",
            name: "Comet",
            baseURL: "https://comet.example"
        )
        XCTAssertEqual(manifest.name, "AIOStreams")
        XCTAssertEqual(base.name, "Comet")
    }
}
