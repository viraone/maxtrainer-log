import Foundation
import Network

/// A tiny HTTP/1.1 server for tests. The app's services are pointed at it through the hidden
/// `githubAPIBase` defaults key, so no request ever reaches the real GitHub.
final class FakeGitHubServer {
    struct Request {
        let method: String
        let path: String
        let headers: [String: String]
        let body: Data
    }

    struct Response {
        var status: Int
        var body: Data
        var contentType: String

        init(status: Int = 200, body: Data = Data(), contentType: String = "application/json") {
            self.status = status
            self.body = body
            self.contentType = contentType
        }

        static func json(_ object: [String: Any], status: Int = 200) -> Response {
            Response(status: status,
                     body: (try? JSONSerialization.data(withJSONObject: object)) ?? Data())
        }
    }

    private let listener: NWListener
    private let queue = DispatchQueue(label: "FakeGitHubServer")
    private let lock = NSLock()
    private var storedRequests: [Request] = []
    private var handler: ((Request) -> Response)?
    private(set) var port: UInt16 = 0

    init(handler: @escaping (Request) -> Response) throws {
        self.handler = handler
        listener = try NWListener(using: .tcp, on: .any)
    }

    var baseURL: String { "http://127.0.0.1:\(port)" }

    var requests: [Request] {
        lock.lock(); defer { lock.unlock() }
        return storedRequests
    }

    func start() throws {
        let ready = DispatchSemaphore(value: 0)
        listener.stateUpdateHandler = { [weak self] state in
            switch state {
            case .ready:
                if let p = self?.listener.port?.rawValue { self?.port = p }
                ready.signal()
            case .failed, .cancelled:
                ready.signal()
            default:
                break
            }
        }
        listener.newConnectionHandler = { [weak self] connection in
            self?.accept(connection)
        }
        listener.start(queue: queue)
        guard ready.wait(timeout: .now() + 5) == .success, port != 0 else {
            throw NSError(domain: "FakeGitHubServer", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "server did not start"])
        }
    }

    func stop() {
        listener.cancel()
    }

    private func accept(_ connection: NWConnection) {
        connection.start(queue: queue)
        receive(connection, buffer: Data(), deadline: Date().addingTimeInterval(10))
    }

    private func receive(_ connection: NWConnection, buffer: Data, deadline: Date) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 256 * 1024) { [weak self] data, _, isComplete, error in
            guard let self else { connection.cancel(); return }
            var accumulated = buffer
            if let data { accumulated.append(data) }
            if let parsed = Self.parse(accumulated), parsed.complete {
                self.lock.lock()
                self.storedRequests.append(parsed.request)
                let handler = self.handler
                self.lock.unlock()
                self.send(handler?(parsed.request) ?? Response(status: 404), on: connection)
                return
            }
            if isComplete || error != nil || Date() > deadline {
                connection.cancel()
                return
            }
            self.receive(connection, buffer: accumulated, deadline: deadline)
        }
    }

    private func send(_ response: Response, on connection: NWConnection) {
        let head = "HTTP/1.1 \(response.status) \(Self.reason(response.status))\r\n"
            + "Content-Type: \(response.contentType)\r\n"
            + "Content-Length: \(response.body.count)\r\n"
            + "Connection: close\r\n\r\n"
        var data = Data(head.utf8)
        data.append(response.body)
        connection.send(content: data, completion: .contentProcessed { _ in connection.cancel() })
    }

    private struct Parsed {
        let request: Request
        let complete: Bool
    }

    private static func parse(_ data: Data) -> Parsed? {
        guard let headerEnd = data.range(of: Data("\r\n\r\n".utf8)) else { return nil }
        guard let head = String(data: data.subdata(in: data.startIndex..<headerEnd.lowerBound),
                               encoding: .utf8) else { return nil }
        let lines = head.components(separatedBy: "\r\n")
        guard let requestLine = lines.first else { return nil }
        let parts = requestLine.split(separator: " ")
        guard parts.count >= 2 else { return nil }
        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let name = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            headers[name] = value
        }
        let length = Int(headers["content-length"] ?? "0") ?? 0
        let body = data.subdata(in: headerEnd.upperBound..<data.endIndex)
        return Parsed(request: Request(method: String(parts[0]),
                                       path: String(parts[1]),
                                       headers: headers,
                                       body: Data(body.prefix(length))),
                      complete: body.count >= length)
    }

    private static func reason(_ status: Int) -> String {
        switch status {
        case 200: return "OK"
        case 201: return "Created"
        case 401: return "Unauthorized"
        case 403: return "Forbidden"
        case 404: return "Not Found"
        case 409: return "Conflict"
        case 422: return "Unprocessable Entity"
        case 500: return "Internal Server Error"
        default: return "Status"
        }
    }
}
