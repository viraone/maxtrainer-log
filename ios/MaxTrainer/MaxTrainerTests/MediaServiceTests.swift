import XCTest
@testable import MaxTrainer

final class MediaServiceTests: XCTestCase {
    private var snapshot: SettingsSnapshot!
    private var server: FakeGitHubServer?

    override func setUp() {
        super.setUp()
        snapshot = SettingsSnapshot()
        let s = AppSettings.shared
        s.repoOwner = "test-owner"
        s.mediaRepoName = "test-media"
        s.githubToken = ""
        UserDefaults.standard.removeObject(forKey: "githubAPIBase")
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

    private func clipFile(_ bytes: [UInt8]) throws -> URL {
        let url = TestSupport.temporaryDirectory().appendingPathComponent("clip.mp4")
        try Data(bytes).write(to: url)
        return url
    }

    private func set(timestamp: String = "2026-10-24T19:57:30Z",
                     exercise: String = "Planks",
                     setNumber: Int? = 1,
                     id: String = "ABCDEF12-3456-7890-ABCD-EF1234567890") -> WorkoutSet {
        WorkoutSet(id: id, exercise: exercise, reps: nil, durationSeconds: 30,
                   setNumber: setNumber, timestamp: timestamp)
    }

    func testPathLayout() {
        XCTAssertEqual(MediaService.path(for: set()),
                       "videos/2026/10/24/20261024T195730Z-planks-set1-abcdef.mp4")
    }

    func testPathSlugAndDefaults() {
        XCTAssertEqual(MediaService.path(for: set(exercise: "Barbell Bench Press!")),
                       "videos/2026/10/24/20261024T195730Z-barbell-bench-press-set1-abcdef.mp4")
        XCTAssertEqual(MediaService.path(for: set(exercise: "!!!")),
                       "videos/2026/10/24/20261024T195730Z-set-set1-abcdef.mp4")
        XCTAssertEqual(MediaService.path(for: set(setNumber: nil)),
                       "videos/2026/10/24/20261024T195730Z-planks-set1-abcdef.mp4")
        XCTAssertEqual(MediaService.path(for: set(exercise: "Pull-Ups  ")),
                       "videos/2026/10/24/20261024T195730Z-pull-ups-set1-abcdef.mp4")
    }

    func testRepoFullNameComesFromSettings() {
        XCTAssertEqual(MediaService(settings: AppSettings.shared).repoFullName, "test-owner/test-media")
    }

    func testUploadWithoutTokenFailsBeforeReadingTheFile() async {
        let url = TestSupport.temporaryDirectory().appendingPathComponent("missing.mp4")
        do {
            _ = try await MediaService(settings: AppSettings.shared).upload(fileURL: url, path: "videos/x.mp4")
            XCTFail("expected noToken")
        } catch {
            XCTAssertEqual(error.localizedDescription, "No GitHub token set")
        }
    }

    func testUploadWithMissingFileReportsIt() async {
        AppSettings.shared.githubToken = "test-token"
        let url = TestSupport.temporaryDirectory().appendingPathComponent("missing.mp4")
        do {
            _ = try await MediaService(settings: AppSettings.shared).upload(fileURL: url, path: "videos/x.mp4")
            XCTFail("expected fileMissing")
        } catch {
            XCTAssertEqual(error.localizedDescription, "The clip file is gone from this phone")
        }
    }

    func testMediaErrorMessagesAreActionable() {
        XCTAssertTrue(MediaError.notAllowed(403, "owner/private").errorDescription?
            .contains("Contents: read and write") == true)
        XCTAssertEqual(MediaError.http(500, "boom").errorDescription, "GitHub HTTP 500: boom")
    }

    func testUploadRetriesAfterAConflict() async throws {
        AppSettings.shared.githubToken = "test-token"
        final class Counter: @unchecked Sendable {
            private let lock = NSLock()
            private var value = 0
            func next() -> Int { lock.lock(); defer { lock.unlock() }; value += 1; return value }
        }
        let counter = Counter()
        try start { request in
            guard request.method == "PUT" else { return .json([:]) }
            return counter.next() == 1
                ? .json(["message": "another commit landed"], status: 409)
                : .json([:])
        }
        let data: [UInt8] = [1, 2, 3, 4]
        let url = try clipFile(data)

        let info = try await MediaService(settings: AppSettings.shared)
            .upload(fileURL: url, path: "videos/x.mp4")

        XCTAssertEqual(info.path, "videos/x.mp4")
        XCTAssertEqual(info.bytes, data.count)
        XCTAssertEqual(info.repo, "test-owner/test-media")
        XCTAssertEqual(server?.requests.filter { $0.method == "PUT" }.count, 2)
    }

    func testUploadAcceptsAFileThatIsAlreadyThere() async throws {
        AppSettings.shared.githubToken = "test-token"
        let data: [UInt8] = [9, 8, 7, 6, 5]
        try start { request in
            if request.method == "PUT" {
                return .json(["message": "already exists"], status: 422)
            }
            return .json(["size": data.count])
        }
        let url = try clipFile(data)

        let info = try await MediaService(settings: AppSettings.shared)
            .upload(fileURL: url, path: "videos/x.mp4")

        XCTAssertEqual(info.bytes, data.count)
        XCTAssertEqual(server?.requests.map(\.method), ["PUT", "GET"])
    }

    func testUploadAppendsTheClipMessageAndBytes() async throws {
        AppSettings.shared.githubToken = "test-token"
        let data: [UInt8] = [4, 4, 4]
        try start { _ in .json([:]) }
        let url = try clipFile(data)

        _ = try await MediaService(settings: AppSettings.shared)
            .upload(fileURL: url, path: "videos/x.mp4")

        let put = try XCTUnwrap(server?.requests.first { $0.method == "PUT" })
        let body = try XCTUnwrap(try JSONSerialization.jsonObject(with: put.body) as? [String: Any])
        XCTAssertEqual(body["message"] as? String, "Add clip x.mp4")
        XCTAssertEqual(Data(base64Encoded: try XCTUnwrap(body["content"] as? String)), Data(data))
        XCTAssertEqual(put.headers["authorization"], "Bearer test-token")
    }
}
