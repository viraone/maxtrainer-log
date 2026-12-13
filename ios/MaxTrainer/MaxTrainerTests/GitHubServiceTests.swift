import XCTest
@testable import MaxTrainer

final class GitHubServiceTests: XCTestCase {
    private var snapshot: SettingsSnapshot!
    private var server: FakeGitHubServer?

    override func setUp() {
        super.setUp()
        snapshot = SettingsSnapshot()
        let s = AppSettings.shared
        s.repoOwner = "test-owner"
        s.repoName = "test-repo"
        s.repoPath = "data/workouts.json"
        s.repoBranch = "main"
        s.githubToken = "test-token"
        s.anthropicKey = ""
    }

    override func tearDown() {
        server?.stop()
        server = nil
        snapshot.restore()
        snapshot = nil
        super.tearDown()
    }

    private func start(_ handler: @escaping (FakeGitHubServer.Request) -> FakeGitHubServer.Response) throws {
        let server = try FakeGitHubServer(handler: handler)
        try server.start()
        UserDefaults.standard.set(server.baseURL, forKey: "githubAPIBase")
        self.server = server
    }

    private func wrappedBase64(_ object: [String: Any]) throws -> String {
        let data = try JSONSerialization.data(withJSONObject: object)
        let raw = data.base64EncodedString()
        var out = ""
        var i = raw.startIndex
        while i < raw.endIndex {
            let end = raw.index(i, offsetBy: 60, limitedBy: raw.endIndex) ?? raw.endIndex
            out += raw[i..<end] + "\n"
            i = end
        }
        return out
    }

    func testFetchNeedsAToken() async {
        AppSettings.shared.githubToken = ""
        do {
            _ = try await GitHubService(settings: AppSettings.shared).fetch()
            XCTFail("expected noToken")
        } catch {
            XCTAssertEqual(error.localizedDescription, "No GitHub token set")
        }
    }

    func testPutNeedsAToken() async {
        AppSettings.shared.githubToken = ""
        do {
            try await GitHubService(settings: AppSettings.shared).put(.init(sha: nil, json: ["workouts": []]), message: "x")
            XCTFail("expected noToken")
        } catch {
            XCTAssertEqual(error.localizedDescription, "No GitHub token set")
        }
    }

    func testFetchReadsAndDecodesTheFile() async throws {
        let remote: [String: Any] = ["workouts": [["exercise": "Planks", "timestamp": "2026-10-24T19:57:30Z"]]]
        try start { request in
            XCTAssertEqual(request.method, "GET")
            XCTAssertTrue(request.path.hasPrefix("/repos/test-owner/test-repo/contents/data/workouts.json"))
            XCTAssertTrue(request.path.contains("ref=main"))
            XCTAssertEqual(request.headers["authorization"], "Bearer test-token")
            return .json(["sha": "sha-1", "content": (try? self.wrappedBase64(remote)) ?? "", "encoding": "base64"])
        }
        let file = try await GitHubService(settings: AppSettings.shared).fetch()
        XCTAssertEqual(file.sha, "sha-1")
        let list = file.json["workouts"] as? [[String: Any]]
        XCTAssertEqual(list?.first?["exercise"] as? String, "Planks")
    }

    func testTokenIsTrimmedInTheAuthorizationHeader() async throws {
        AppSettings.shared.githubToken = "  test-token\n"
        try start { request in
            XCTAssertEqual(request.headers["authorization"], "Bearer test-token")
            return .json(["workouts": []], status: 404)
        }
        _ = try await GitHubService(settings: AppSettings.shared).fetch()
    }

    func testFetchTreatsAMissingFileAsEmpty() async throws {
        try start { _ in FakeGitHubServer.Response(status: 404, body: Data("{}".utf8)) }
        let file = try await GitHubService(settings: AppSettings.shared).fetch()
        XCTAssertNil(file.sha)
        let list = file.json["workouts"] as? [[String: Any]]
        XCTAssertEqual(list?.count, 0)
    }

    func testFetchSurfacesGitHubErrors() async throws {
        try start { _ in .json(["message": "boom"], status: 500) }
        do {
            _ = try await GitHubService(settings: AppSettings.shared).fetch()
            XCTFail("expected http error")
        } catch {
            XCTAssertEqual(error.localizedDescription, "GitHub HTTP 500: boom")
        }
    }

    func testFetchRejectsAnUnexpectedBody() async throws {
        try start { _ in .json(["not": "github"], status: 200) }
        do {
            _ = try await GitHubService(settings: AppSettings.shared).fetch()
            XCTFail("expected badResponse")
        } catch {
            XCTAssertEqual(error.localizedDescription, "Unexpected response from GitHub")
        }
    }

    func testPutSendsTheCommitBody() async throws {
        var captured: [String: Any]?
        try start { request in
            XCTAssertEqual(request.method, "PUT")
            captured = (try? JSONSerialization.jsonObject(with: request.body)) as? [String: Any]
            return .json(["content": ["sha": "new"]])
        }
        let remote: [String: Any] = ["workouts": [["exercise": "Planks"]]]
        try await GitHubService(settings: AppSettings.shared)
            .put(.init(sha: "sha-1", json: remote), message: "Log set: Planks — 30 seconds")

        let body = try XCTUnwrap(captured)
        XCTAssertEqual(body["message"] as? String, "Log set: Planks — 30 seconds")
        XCTAssertEqual(body["branch"] as? String, "main")
        XCTAssertEqual(body["sha"] as? String, "sha-1")
        let content = try XCTUnwrap(body["content"] as? String)
        let data = try XCTUnwrap(Data(base64Encoded: content))
        let written = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual((written["workouts"] as? [[String: Any]])?.first?["exercise"] as? String, "Planks")
    }

    func testPutOmitsShaForANewFile() async throws {
        var captured: [String: Any]?
        try start { request in
            captured = (try? JSONSerialization.jsonObject(with: request.body)) as? [String: Any]
            return .json([:])
        }
        try await GitHubService(settings: AppSettings.shared)
            .put(.init(sha: nil, json: ["workouts": []]), message: "Log 1 sets: Planks")
        XCTAssertNil(try XCTUnwrap(captured)["sha"])
    }

    func testPutSurfacesGitHubErrors() async throws {
        try start { _ in .json(["message": "conflict"], status: 409) }
        do {
            try await GitHubService(settings: AppSettings.shared)
                .put(.init(sha: nil, json: ["workouts": []]), message: "x")
            XCTFail("expected http error")
        } catch {
            XCTAssertEqual(error.localizedDescription, "GitHub HTTP 409: conflict")
        }
    }
}
