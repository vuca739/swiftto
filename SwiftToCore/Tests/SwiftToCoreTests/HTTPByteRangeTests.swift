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
}
