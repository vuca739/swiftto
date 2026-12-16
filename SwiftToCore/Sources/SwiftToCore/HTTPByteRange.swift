import Foundation

/// Parses the single byte-range form used by AVPlayer's HTTP range requests.
public enum HTTPByteRange {
    public enum RangeError: Error, Equatable {
        case invalidHeader
        case unsatisfiable
    }

    public static func resolve(_ header: String, fileSize: Int64) throws -> ClosedRange<Int64> {
        guard fileSize > 0, header.lowercased().hasPrefix("bytes=") else {
            throw RangeError.invalidHeader
        }

        let value = header.dropFirst(6)
        guard !value.contains(","), let dash = value.firstIndex(of: "-") else {
            throw RangeError.invalidHeader
        }

        let lower = value[..<dash].trimmingCharacters(in: .whitespaces)
        let upper = value[value.index(after: dash)...].trimmingCharacters(in: .whitespaces)

        if lower.isEmpty {
            guard let suffix = Int64(upper), suffix > 0 else { throw RangeError.invalidHeader }
            let length = min(suffix, fileSize)
            return (fileSize - length)...(fileSize - 1)
        }

        guard let start = Int64(lower), start >= 0, start < fileSize else {
            throw RangeError.unsatisfiable
        }

        let end: Int64
        if upper.isEmpty {
            end = fileSize - 1
        } else {
            guard let requestedEnd = Int64(upper), requestedEnd >= start else {
                throw RangeError.invalidHeader
            }
            end = min(requestedEnd, fileSize - 1)
        }
        return start...end
    }
}

/// HTTP metadata for a successful single-range response (RFC 9110).
/// The caller remains responsible for writing exactly the requested bytes.
public struct HTTPByteRangeResponse: Equatable, Sendable {
    public let statusCode: Int
    public let headers: [String: String]
    public let byteRange: ClosedRange<Int64>

    public init(range: ClosedRange<Int64>, fileSize: Int64, contentType: String = "video/mp4") throws {
        guard fileSize > 0,
              range.lowerBound >= 0,
              range.upperBound >= range.lowerBound,
              range.upperBound < fileSize else {
            throw HTTPByteRange.RangeError.unsatisfiable
        }

        let length = range.upperBound - range.lowerBound + 1
        self.statusCode = 206
        self.byteRange = range
        self.headers = [
            "Accept-Ranges": "bytes",
            "Content-Range": "bytes \(range.lowerBound)-\(range.upperBound)/\(fileSize)",
            "Content-Length": String(length),
            "Content-Type": contentType
        ]
    }
}
