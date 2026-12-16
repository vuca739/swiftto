#if canImport(Network)
import Foundation
import Network

/// Serves one selected torrent file to AVPlayer over loopback HTTP.
/// Each response is streamed in bounded chunks; the complete file is never buffered.
@available(iOS 16.0, *)
public final class TorrentHTTPRangeServer: @unchecked Sendable {
    private let source: TorrentByteSource
    private let queue = DispatchQueue(label: "SwiftTo.TorrentHTTPRangeServer")
    private let token: String
    private let contentType: String
    private let listener: NWListener
    private let chunkSize = 256 * 1_024

    public init(source: TorrentByteSource, contentType: String = "video/mp4") throws {
        self.source = source
        self.contentType = contentType
        self.token = UUID().uuidString.lowercased()
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        self.listener = try NWListener(using: parameters)
    }

    public func start() async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            var resumed = false
            listener.stateUpdateHandler = { [weak self] state in
                guard !resumed else { return }
                switch state {
                case .ready:
                    guard let self, let port = self.listener.port else {
                        resumed = true
                        continuation.resume(throwing: TorrentByteSourceError.unavailable)
                        return
                    }
                    resumed = true
                    continuation.resume(returning: URL(string: "http://127.0.0.1:\(port.rawValue)/\(self.token)/video")!)
                case let .failed(error):
                    resumed = true
                    continuation.resume(throwing: error)
                case .cancelled:
                    resumed = true
                    continuation.resume(throwing: TorrentByteSourceError.unavailable)
                default:
                    break
                }
            }
            listener.newConnectionHandler = { [weak self] connection in
                guard let self else { connection.cancel(); return }
                connection.start(queue: self.queue)
                self.receiveRequest(connection, buffer: Data())
            }
            listener.start(queue: queue)
        }
    }

    public func stop() {
        listener.cancel()
    }

    private func receiveRequest(_ connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16 * 1_024) { [weak self] data, _, complete, error in
            guard let self, error == nil else { connection.cancel(); return }
            var requestData = buffer
            if let data { requestData.append(data) }
            guard requestData.count <= 16 * 1_024 else { self.sendError(connection, status: 400); return }
            if let marker = requestData.range(of: Data("\r\n\r\n".utf8)) {
                let headerData = requestData[..<marker.lowerBound]
                guard let header = String(data: headerData, encoding: .utf8) else {
                    self.sendError(connection, status: 400)
                    return
                }
                self.handleRequest(connection, header: header)
            } else if complete {
                self.sendError(connection, status: 400)
            } else {
                self.receiveRequest(connection, buffer: requestData)
            }
        }
    }

    private func handleRequest(_ connection: NWConnection, header: String) {
        let lines = header.components(separatedBy: "\r\n")
        guard let requestLine = lines.first else { sendError(connection, status: 400); return }
        let parts = requestLine.split(separator: " ")
        guard parts.count == 3, parts[2].hasPrefix("HTTP/1.") else {
            sendError(connection, status: 400)
            return
        }
        let method = String(parts[0])
        let path = String(parts[1])
        guard (method == "GET" || method == "HEAD"), path == "/\(token)/video" else {
            sendError(connection, status: 404)
            return
        }
        guard source.fileSize > 0 else { sendError(connection, status: 416); return }

        var rangeHeader: String?
        for line in lines.dropFirst() {
            guard let separator = line.firstIndex(of: ":") else { continue }
            let name = line[..<separator].trimmingCharacters(in: .whitespaces).lowercased()
            if name == "range" {
                rangeHeader = line[line.index(after: separator)...].trimmingCharacters(in: .whitespaces)
            }
        }

        let range: ClosedRange<Int64>
        let status: Int
        if let rangeHeader {
            do {
                range = try HTTPByteRange.resolve(rangeHeader, fileSize: source.fileSize)
                status = 206
            } catch {
                sendUnsatisfiable(connection)
                return
            }
        } else {
            range = 0...(source.fileSize - 1)
            status = 200
        }

        let length = range.upperBound - range.lowerBound + 1
        var fields = [
            "Accept-Ranges: bytes",
            "Content-Length: \(length)",
            "Content-Type: \(contentType)",
            "Connection: close"
        ]
        if status == 206 {
            fields.append("Content-Range: bytes \(range.lowerBound)-\(range.upperBound)/\(source.fileSize)")
        }
        let reason = status == 206 ? "Partial Content" : "OK"
        let response = "HTTP/1.1 \(status) \(reason)\r\n\(fields.joined(separator: "\r\n"))\r\n\r\n"
        connection.send(content: Data(response.utf8), completion: .contentProcessed { [weak self] error in
            guard let self, error == nil else { connection.cancel(); return }
            if method == "HEAD" {
                connection.cancel()
            } else {
                self.sendBody(connection, offset: range.lowerBound, remaining: length)
            }
        })
    }

    private func sendBody(_ connection: NWConnection, offset: Int64, remaining: Int64) {
        guard remaining > 0 else { connection.cancel(); return }
        let length = Int(min(Int64(chunkSize), remaining))
        Task {
            do {
                let data = try await source.read(offset: offset, length: length)
                guard data.count == length else {
                    connection.cancel()
                    return
                }
                connection.send(content: data, completion: .contentProcessed { [weak self] error in
                    guard let self, error == nil else { connection.cancel(); return }
                    self.sendBody(connection, offset: offset + Int64(length), remaining: remaining - Int64(length))
                })
            } catch {
                connection.cancel()
            }
        }
    }

    private func sendUnsatisfiable(_ connection: NWConnection) {
        let response = "HTTP/1.1 416 Range Not Satisfiable\r\nContent-Range: bytes */\(source.fileSize)\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
        connection.send(content: Data(response.utf8), completion: .contentProcessed { _ in connection.cancel() })
    }

    private func sendError(_ connection: NWConnection, status: Int) {
        let reason = status == 404 ? "Not Found" : (status == 416 ? "Range Not Satisfiable" : "Bad Request")
        let response = "HTTP/1.1 \(status) \(reason)\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
        connection.send(content: Data(response.utf8), completion: .contentProcessed { _ in connection.cancel() })
    }

    private static func contentType(for path: String) -> String {
        switch URL(fileURLWithPath: path).pathExtension.lowercased() {
        case "mp4", "m4v": return "video/mp4"
        case "mov": return "video/quicktime"
        case "mkv": return "video/x-matroska"
        case "webm": return "video/webm"
        case "ts": return "video/mp2t"
        default: return "application/octet-stream"
        }
    }
}
#endif
