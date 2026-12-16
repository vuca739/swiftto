import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public enum StremioContentType: String, Sendable {
    case movie
    case series
}

/// A configured Stremio-compatible addon endpoint. Both manifest URLs and addon
/// base URLs are accepted; credentials embedded in the URL are rejected.
public struct StremioAddonConfiguration: Equatable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let baseURLString: String

    public init(id: String, name: String, baseURL: String) throws {
        let cleanID = id.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard
            !cleanID.isEmpty,
            cleanID.unicodeScalars.allSatisfy({
                CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_")).contains($0)
            }),
            !cleanName.isEmpty,
            let components = URLComponents(string: baseURL),
            let scheme = components.scheme?.lowercased(),
            scheme == "https" || scheme == "http",
            components.host != nil,
            components.user == nil,
            components.password == nil
        else {
            throw StremioAddonClientError.invalidAddonConfiguration
        }

        self.id = cleanID
        self.name = cleanName
        self.baseURLString = baseURL
    }
}

public struct StremioAddonSearchResult: Equatable, Sendable, Identifiable {
    public let id: String
    public let addonName: String
    public let candidates: [PlaybackSourceCandidate]
    public let errorDescription: String?

    public init(
        id: String,
        addonName: String,
        candidates: [PlaybackSourceCandidate],
        errorDescription: String? = nil
    ) {
        self.id = id
        self.addonName = addonName
        self.candidates = candidates
        self.errorDescription = errorDescription
    }
}

public enum StremioAddonClientError: Error, Equatable {
    case invalidAddonConfiguration
    case invalidContentID
    case invalidResponse
    case httpStatus(Int)
    case responseTooLarge
}

/// Fetches Stremio-compatible stream lists from configured addons.
/// Requests are bounded to four concurrent addons to avoid excessive memory
/// and connection pressure on older devices.
public actor StremioAddonClient {
    private let session: URLSession
    private let maximumResponseBytes = 4 * 1024 * 1024

    public init(session: URLSession? = nil) {
        if let session {
            self.session = session
        } else {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.urlCache = nil
            configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
            configuration.timeoutIntervalForRequest = 20
            configuration.timeoutIntervalForResource = 25
            configuration.httpMaximumConnectionsPerHost = 2
            self.session = URLSession(configuration: configuration)
        }
    }

    public func search(
        addons: [StremioAddonConfiguration],
        contentType: StremioContentType,
        contentID: String
    ) async -> [StremioAddonSearchResult] {
        guard Self.isValidContentID(contentID) else {
            return addons.map {
                StremioAddonSearchResult(
                    id: $0.id,
                    addonName: $0.name,
                    candidates: [],
                    errorDescription: "Invalid content ID"
                )
            }
        }

        var orderedResults: [StremioAddonSearchResult?] = Array(
            repeating: nil,
            count: addons.count
        )

        for start in stride(from: 0, to: addons.count, by: 4) {
            let end = min(start + 4, addons.count)
            let batch = Array(addons[start..<end])
            let batchResults = await withTaskGroup(
                of: (Int, StremioAddonSearchResult).self,
                returning: [(Int, StremioAddonSearchResult)].self
            ) { group in
                for (offset, addon) in batch.enumerated() {
                    let index = start + offset
                    let session = self.session
                    let limit = self.maximumResponseBytes
                    group.addTask {
                        (index, await Self.fetch(
                            addon: addon,
                            contentType: contentType,
                            contentID: contentID,
                            session: session,
                            maximumResponseBytes: limit
                        ))
                    }
                }

                var values: [(Int, StremioAddonSearchResult)] = []
                for await value in group {
                    values.append(value)
                }
                return values
            }

            for (index, result) in batchResults {
                orderedResults[index] = result
            }
        }

        return orderedResults.compactMap { $0 }
    }

    /// Flattens successful addon responses into the list shown in the source picker.
    /// Candidate IDs are addon-prefixed, so the same stream index from two addons
    /// remains independently selectable.
    public func searchCandidates(
        addons: [StremioAddonConfiguration],
        contentType: StremioContentType,
        contentID: String
    ) async -> [PlaybackSourceCandidate] {
        let results = await search(
            addons: addons,
            contentType: contentType,
            contentID: contentID
        )
        return results.flatMap(\.candidates)
    }

    public static func streamURL(
        baseURL: String,
        contentType: StremioContentType,
        contentID: String
    ) throws -> URL {
        guard isValidContentID(contentID) else {
            throw StremioAddonClientError.invalidContentID
        }
        guard
            var components = URLComponents(string: baseURL),
            let scheme = components.scheme?.lowercased(),
            scheme == "https" || scheme == "http",
            components.host != nil,
            components.user == nil,
            components.password == nil
        else {
            throw StremioAddonClientError.invalidAddonConfiguration
        }

        var path = components.percentEncodedPath
        if path.hasSuffix("/manifest.json") {
            path.removeLast("/manifest.json".count)
        } else if path == "manifest.json" {
            path = ""
        }
        while path.hasSuffix("/") {
            path.removeLast()
        }

        let allowed = CharacterSet.alphanumerics.union(
            CharacterSet(charactersIn: "-_.:~")
        )
        guard let encodedID = contentID.addingPercentEncoding(withAllowedCharacters: allowed) else {
            throw StremioAddonClientError.invalidContentID
        }

        components.percentEncodedPath = path
            + "/stream/\(contentType.rawValue)/\(encodedID).json"
        guard let url = components.url else {
            throw StremioAddonClientError.invalidAddonConfiguration
        }
        return url
    }

    private static func isValidContentID(_ value: String) -> Bool {
        guard !value.isEmpty, value.count <= 256 else { return false }
        return value.unicodeScalars.allSatisfy {
            CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_.:~")).contains($0)
        }
    }

    private static func fetch(
        addon: StremioAddonConfiguration,
        contentType: StremioContentType,
        contentID: String,
        session: URLSession,
        maximumResponseBytes: Int
    ) async -> StremioAddonSearchResult {
        do {
            let url = try streamURL(
                baseURL: addon.baseURLString,
                contentType: contentType,
                contentID: contentID
            )
            var request = URLRequest(url: url)
            request.httpMethod = "GET"
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            request.setValue("SwiftTo/1.0", forHTTPHeaderField: "User-Agent")

            let (data, response): (Data, URLResponse) = try await withCheckedThrowingContinuation { continuation in
                let task = session.dataTask(with: request) { data, response, error in
                    if let error {
                        continuation.resume(throwing: error)
                        return
                    }
                    guard let data, let response else {
                        continuation.resume(throwing: StremioAddonClientError.invalidResponse)
                        return
                    }
                    continuation.resume(returning: (data, response))
                }
                task.resume()
            }
            guard let http = response as? HTTPURLResponse else {
                throw StremioAddonClientError.invalidResponse
            }
            guard (200..<300).contains(http.statusCode) else {
                throw StremioAddonClientError.httpStatus(http.statusCode)
            }
            guard data.count <= maximumResponseBytes else {
                throw StremioAddonClientError.responseTooLarge
            }

            let candidates = try StremioStreamParser.parse(
                data: data,
                providerFallback: addon.name,
                idPrefix: addon.id
            )
            return StremioAddonSearchResult(
                id: addon.id,
                addonName: addon.name,
                candidates: candidates
            )
        } catch {
            return StremioAddonSearchResult(
                id: addon.id,
                addonName: addon.name,
                candidates: [],
                errorDescription: String(describing: error)
            )
        }
    }
}
