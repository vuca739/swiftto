import XCTest
@testable import SwiftToCore

final class HTTPByteRangeTests: XCTestCase {
    func testOpenEndedRange() throws {
        XCTAssertEqual(try HTTPByteRange.resolve("bytes=100-", fileSize: 1000), 100...999)
    }

    func testClosedRangeClampsToFileEnd() throws {
        XCTAssertEqual(try HTTPByteRange.resolve("bytes=900-1200", fileSize: 1000), 900...999)
    }

    func testSuffixRange() throws {
        XCTAssertEqual(try HTTPByteRange.resolve("bytes=-100", fileSize: 1000), 900...999)
    }

    func testSuffixLargerThanFileReturnsWholeFile() throws {
        XCTAssertEqual(try HTTPByteRange.resolve("bytes=-2000", fileSize: 1000), 0...999)
    }

    func testRejectsMultipleRanges() {
        XCTAssertThrowsError(try HTTPByteRange.resolve("bytes=0-10,20-30", fileSize: 1000))
    }

    func testRejectsStartBeyondFile() {
        XCTAssertThrowsError(try HTTPByteRange.resolve("bytes=1000-", fileSize: 1000)) { error in
            XCTAssertEqual(error as? HTTPByteRange.RangeError, .unsatisfiable)
        }
    }

    func testBuildsPartialContentHeaders() throws {
        let response = try HTTPByteRangeResponse(range: 100...199, fileSize: 1000)
        XCTAssertEqual(response.statusCode, 206)
        XCTAssertEqual(response.headers["Accept-Ranges"], "bytes")
        XCTAssertEqual(response.headers["Content-Range"], "bytes 100-199/1000")
        XCTAssertEqual(response.headers["Content-Length"], "100")
        XCTAssertEqual(response.headers["Content-Type"], "video/mp4")
        XCTAssertEqual(response.byteRange, 100...199)
    }

    func testRejectsOutOfBoundsResponseRange() {
        XCTAssertThrowsError(try HTTPByteRangeResponse(range: 900...1000, fileSize: 1000))
    }
}
